#load "gamepads.jai";
#load "gestures.jai";
#load "keys.jai";
#load "recording.jai";

ConfigFlags :: enum_flags u32 {
    FULLSCREEN_MODE          :: 0x2;
    WINDOW_RESIZABLE         :: 0x4;
    WINDOW_UNDECORATED       :: 0x8;
    WINDOW_TRANSPARENT       :: 0x10;
    MSAA_4X_HINT             :: 0x20;
    VSYNC_HINT               :: 0x40;
    WINDOW_HIDDEN            :: 0x80;
    WINDOW_ALWAYS_RUN        :: 0x100;
    WINDOW_MINIMIZED         :: 0x200;
    WINDOW_MAXIMIZED         :: 0x400;
    WINDOW_UNFOCUSED         :: 0x800;
    WINDOW_TOPMOST           :: 0x1000;
    WINDOW_HIGHDPI           :: 0x2000;
    WINDOW_MOUSE_PASSTHROUGH :: 0x4000;
    BORDERLESS_WINDOWED_MODE :: 0x8000;
    INTERLACED_HINT          :: 0x1_0000;
}

NO_WINDOW :: "Call init_window() first.";

Window_State :: struct {
    handle: *SDL_Window;
    id: SDL_WindowID;
    flags: ConfigFlags;
    close_requested: bool;
    reader: Event_Reader;
    stop_renderer: #type () -> string;
    clock: timing.Frame_Clock;
    last_size, last_pixels, seen_pixels: Window_Size;
    resized: bool;
    ordinary: Window_Area;
    ordinary_monitor: Win.HMONITOR;
    returns_maximized: bool;
    event_waiting: Event_Waiting;
}

Event_Waiting :: enum {
    OFF;
    AFTER_NEXT_POLL;
    ON;
}

Window_Size :: struct {
    width, height: s32;
}

Window_Area :: struct {
    x, y: s32;
    width, height: s32;
}

window: Window_State;

window_has :: (state: SDL_WindowFlags) -> bool {
    return window.handle != null && cast(bool) (SDL_GetWindowFlags(window.handle) & state);
}

notice_window_size :: () -> changed: bool {
    width, height := window_pixels();
    if width == window.seen_pixels.width && height == window.seen_pixels.height return false;
    window.seen_pixels = .{width, height};
    return true;
}

sdl_failure :: (action: string) -> string {
    return tprint("Could not % (%).", action, to_string(SDL_GetError()));
}

sdl_result :: (ok: bool, action: string) -> bool, string {
    if ok return true, "";
    return false, sdl_failure(action);
}

native_window :: () -> Win.HWND {
    if window.handle == null return null;
    return SDL_GetPointerProperty(SDL_GetWindowProperties(window.handle), SDL_PROP_WINDOW_WIN32_HWND_POINTER, null);
}

window_size :: () -> s32, s32 {
    width, height: s32;
    if window.handle == null || !SDL_GetWindowSize(window.handle, *width, *height) return 0, 0;
    if width <= 0 || height <= 0 return window.last_size.width, window.last_size.height;
    return width, height;
}

window_pixels :: () -> s32, s32 {
    width, height := drawable_size();
    if width <= 0 || height <= 0 return window.last_pixels.width, window.last_pixels.height;
    return width, height;
}

remember_size :: () {
    width, height := window_size();
    window.last_size = .{width, height};
    width, height = window_pixels();
    window.last_pixels = .{width, height};
}

drawable_size :: () -> s32, s32 {
    if window.handle == null || window_has(.MINIMIZED) return 0, 0;

    width, height: s32;
    if !SDL_GetWindowSizeInPixels(window.handle, *width, *height) return 0, 0;
    return width, height;
}

KeyState :: struct {
    pressed: bool;
    held: bool;
    released: bool;
    press_count: u32;
}

Input_State :: struct {
    keys: [KEY_COUNT] KeyState;
    buttons: [MOUSE_BUTTON_COUNT] KeyState;
    x, y: float32;

    key_repeats: [KEY_COUNT] u32;
    pressed_keys: Code_Queue;
    characters: Code_Queue;
    text_enabled: bool;
    exit_key := KeyboardKey.ESCAPE;

    offset_x, offset_y: float32;
    scale_x: float32 = 1;
    scale_y: float32 = 1;
    motion_x, motion_y: float32;
    wheel_x, wheel_y: float32;
    pointer_inside: bool;

    cursor_hidden: bool;
    cursor_locked: bool;
    cursors: [SDL_SystemCursor.COUNT] *SDL_Cursor;

    dropped_files: [..] string;
    new_drop: bool;

    gamepads_started: bool;
    gamepads: [MAX_GAMEPADS] Gamepad;
    pressed_gamepad_button: GamepadButton;
    pressed_gamepad: s64;

    contacts: [..] Touch_Contact;
    fingers: [..] Finger;
    last_contact_id: u32;
    gestures: Gesture_Tracker;
    playback: Playback;
    played_keys: [KEY_COUNT] bool;
    played_buttons: [MOUSE_BUTTON_COUNT] bool;
    pointer_played: bool;
}

input: Input_State;

Code_Queue :: struct {
    codes: [..] u32;
    next: s64;
}

add_code :: (queue: *Code_Queue, code: u32) {
    if !queue.codes.data queue.codes.allocator = context.default_allocator;
    array_add(*queue.codes, code);
}

take_code :: (queue: *Code_Queue) -> u32, bool {
    if queue.next >= queue.codes.count return 0, false;

    code := queue.codes[queue.next];
    queue.next += 1;
    return code, true;
}

set_held :: (state: *KeyState, down: bool) {
    if state.held == down return;
    state.held = down;
    if down {
        state.pressed = true;
        state.press_count += 1;
    } else {
        state.released = true;
    }
}

Moment :: struct {
    event_ns: s64;
    clock_ns: s64;
    playback: u32;
}

is_played :: (at: Moment) -> bool {
    return at.playback != 0;
}

live_moment :: (timestamp_ns: u64) -> Moment {
    ns := cast,trunc(s64) timestamp_ns;
    return .{event_ns = ns, clock_ns = ns};
}

Event_Reader :: enum {
    LIBRARY;
    HOST_IDLE;
    HOST_POLL;
    HOST_READY;
}

read_events :: (rest_while_minimized: bool) {
    clear_poll_state();
    rests := rest_while_minimized && window_has(.MINIMIZED) && !(window.flags & .WINDOW_ALWAYS_RUN);
    waits := (rests || window.event_waiting == .ON) && !window.close_requested;
    if window.event_waiting == .AFTER_NEXT_POLL window.event_waiting = .ON;

    event: SDL_Event;
    if waits && SDL_WaitEvent(*event) {
        apply_event(*event);
        timing.skip_pause(*window.clock);
    }
    while SDL_PollEvent(*event) apply_event(*event);
}

follow_new_size :: (at: Moment) {
    if !notice_window_size() return;
    window.resized = true;
    find_resting_pointer(at);
}

clear_poll_state :: () {
    clear_edges(input.keys);
    clear_edges(input.buttons);
    for *gamepad: input.gamepads clear_edges(gamepad.buttons);
    for *count: input.key_repeats count.* = 0;
    empty_queue(*input.pressed_keys);
    empty_queue(*input.characters);
    input.pressed_gamepad_button = .UNKNOWN;
    input.pressed_gamepad = 0;
    input.motion_x, input.motion_y = 0;
    input.wheel_x, input.wheel_y = 0;
    window.resized = false;
    begin_gesture_poll();
    begin_recorded_frame();
}

release_input :: () {
    end_recording();
    set_recorded_frame(0);
    if input.text_enabled SDL_StopTextInput(window.handle);
    if input.cursor_locked SDL_SetWindowRelativeMouseMode(window.handle, false);
    if input.cursor_hidden SDL_ShowCursor();
    for cursor: input.cursors if cursor SDL_DestroyCursor(cursor);

    stop_gamepads();
    release_dropped_files();
    array_free(input.dropped_files);
    array_free(input.pressed_keys.codes);
    array_free(input.characters.codes);
    array_free(input.contacts);
    array_free(input.fingers);
    input = .{};
}

release_dropped_files :: () {
    for path: input.dropped_files free(path.data, input.dropped_files.allocator);
    array_reset_keeping_memory(*input.dropped_files);
}

apply_event :: (event: *SDL_Event) {
    if event.type == SDL_EVENT_QUIT ||
        (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == window.id) {
        change_input(.{type = .CLOSE_REQUESTED}, live_moment(event.common.timestamp));
    } else {
        translate_event(event, window.id, live_moment(event.common.timestamp));
    }
}

change_input :: (change: AutomationEvent, at: Moment) {
    record_change(change, at);
    if change.type == {
        case .KEY_DOWN;
            press_key(change.code);
            input.played_keys[change.code] = is_played(at);

        case .KEY_UP;       set_held(*input.keys[change.code], false);
        case .KEY_REPEATED; if input.keys[change.code].held input.key_repeats[change.code] += 1;
        case .CHARACTER;    add_code(*input.characters, change.code);

        case .MOUSE_BUTTON_DOWN; #through;
        case .MOUSE_BUTTON_UP;
            set_held(*input.buttons[change.code], change.type == .MOUSE_BUTTON_DOWN);
            input.played_buttons[change.code] = is_played(at);
            place_pointer(change, at);
            change_mouse_gesture(change, at);

        case .POINTER_MOVED;
            place_pointer(change, at);
            input.motion_x += change.motion_x;
            input.motion_y += change.motion_y;
            move_mouse_gesture(change, at);

        case .WHEEL_MOVED;
            input.wheel_x += change.x;
            input.wheel_y += change.y;

        case .POINTER_ENTERED; input.pointer_inside = true;
        case .POINTER_LEFT;    input.pointer_inside = false;

        case .FOCUS_LOST; let_go(keeps_played = !is_played(at) && !recording.running);

        case .GAMEPAD_CONNECTED; #through;
        case .GAMEPAD_DISCONNECTED;
            rest_gamepad(*input.gamepads[change.source]);

        case .GAMEPAD_BUTTON_DOWN; press_gamepad_button(change.source, change.code);
        case .GAMEPAD_BUTTON_UP;   set_held(*input.gamepads[change.source].buttons[change.code], false);
        case .GAMEPAD_AXIS_MOVED;  input.gamepads[change.source].axes[change.code] = change.x;

        case .TOUCH_LANDED;   add_contact(change, at);
        case .TOUCH_MOVED;    move_contact(change, at);
        case .TOUCH_LIFTED;   lift_contact(change, at);
        case .TOUCH_CANCELED; cancel_contact(change);

        case .CLOSE_REQUESTED; window.close_requested = true;
    }
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
#import "Unicode";
Win :: #import "Windows";
timing :: #import "mrknlib/timing";

clear_edges :: (states: [] KeyState) {
    for *state: states {
        state.pressed = false;
        state.released = false;
        state.press_count = 0;
    }
}

translate_event :: (event: *SDL_Event, id: SDL_WindowID, at: Moment) {
    if event.type == {
        case SDL_EVENT_KEY_DOWN; #through;
        case SDL_EVENT_KEY_UP;
            if event.key.windowID == id translate_key(*event.key, at);

        case SDL_EVENT_TEXT_INPUT;
            if belongs_to_window(event.text.windowID, id) translate_text(event.text.text, at);

        case SDL_EVENT_MOUSE_BUTTON_DOWN; #through;
        case SDL_EVENT_MOUSE_BUTTON_UP;
            if event.button.windowID == id translate_mouse_button(*event.button, at);

        case SDL_EVENT_MOUSE_MOTION;
            motion := *event.motion;
            if motion.windowID != id return;
            change_input(.{type = .POINTER_MOVED, x = motion.x, y = motion.y, motion_x = motion.xrel, motion_y = motion.yrel,
                           skips_gestures = motion.which == SDL_TOUCH_MOUSEID}, at);

        case SDL_EVENT_MOUSE_WHEEL;
            if belongs_to_window(event.wheel.windowID, id) translate_wheel(*event.wheel, at);

        case SDL_EVENT_WINDOW_MOUSE_ENTER; if event.window.windowID == id change_input(.{type = .POINTER_ENTERED}, at);
        case SDL_EVENT_WINDOW_MOUSE_LEAVE; if event.window.windowID == id change_input(.{type = .POINTER_LEFT}, at);
        case SDL_EVENT_WINDOW_FOCUS_LOST;  if event.window.windowID == id change_input(.{type = .FOCUS_LOST}, at);

        case SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED;
            if event.window.windowID == id follow_new_size(at);

        case SDL_EVENT_DROP_BEGIN;
            if belongs_to_window(event.drop.windowID, id) input.new_drop = true;

        case SDL_EVENT_DROP_FILE;
            if belongs_to_window(event.drop.windowID, id) record_dropped_file(event.drop.data);

        case SDL_EVENT_GAMEPAD_ADDED;    connect_gamepad(event.gdevice.which, at);
        case SDL_EVENT_GAMEPAD_REMOVED;  disconnect_gamepad(event.gdevice.which, at);
        case SDL_EVENT_GAMEPAD_REMAPPED; remap_gamepad(event.gdevice.which, at);

        case SDL_EVENT_GAMEPAD_BUTTON_DOWN; #through;
        case SDL_EVENT_GAMEPAD_BUTTON_UP;
            translate_gamepad_button(*event.gbutton, at);

        case SDL_EVENT_GAMEPAD_AXIS_MOTION;
            translate_gamepad_axis(*event.gaxis, at);

        case SDL_EVENT_FINGER_DOWN;     translate_landing(*event.tfinger, at);
        case SDL_EVENT_FINGER_MOTION;   translate_finger(*event.tfinger, .TOUCH_MOVED, at);
        case SDL_EVENT_FINGER_UP;       translate_finger(*event.tfinger, .TOUCH_LIFTED, at);
        case SDL_EVENT_FINGER_CANCELED; translate_finger(*event.tfinger, .TOUCH_CANCELED, at);
    }
}

belongs_to_window :: (event_window: SDL_WindowID, id: SDL_WindowID) -> bool {
    return event_window == id || event_window == 0;
}

translate_key :: (event: *SDL_KeyboardEvent, at: Moment) {
    key := key_from_scancode(event.scancode);
    if key == .NULL return;

    type := AutomationEventType.KEY_UP;
    if event.repeat type = .KEY_REPEATED;
    else if event.type == SDL_EVENT_KEY_DOWN type = .KEY_DOWN;
    change_input(.{type = type, code = cast(u32) key}, at);
}

translate_text :: (utf8: *u8, at: Moment) {
    if !input.text_enabled || utf8 == null return;

    remaining := to_string(utf8);
    while remaining change_input(.{type = .CHARACTER, code = utf8_next_character(*remaining)}, at);
}

translate_mouse_button :: (event: *SDL_MouseButtonEvent, at: Moment) {
    button, known := mouse_button(event.button);
    change := AutomationEvent.{type = .POINTER_MOVED, x = event.x, y = event.y, skips_gestures = true};
    if known {
        change.code = cast(u32) button;
        change.skips_gestures = event.which == SDL_TOUCH_MOUSEID;
        change.type = ifx event.type == SDL_EVENT_MOUSE_BUTTON_DOWN then .MOUSE_BUTTON_DOWN else .MOUSE_BUTTON_UP;
    }
    change_input(change, at);
}

translate_wheel :: (event: *SDL_MouseWheelEvent, at: Moment) {
    direction: float32 = ifx event.direction == .FLIPPED then -1 else 1;
    change_input(.{type = .WHEEL_MOVED, x = event.x * direction, y = event.y * direction}, at);
}

find_resting_pointer :: (at: Moment) {
    hwnd := native_window();
    pointer: Win.POINT;
    if input.pointer_played || input.cursor_locked || !hwnd || !Win.GetCursorPos(*pointer) || Win.WindowFromPoint(pointer) != hwnd return;
    if !Win.ScreenToClient(hwnd, *pointer) return;

    client: Win.RECT;
    if Win.GetClientRect(hwnd, *client) && Win.PtInRect(*client, pointer) {
        change_input(.{type = .POINTER_MOVED, x = xx pointer.x, y = xx pointer.y, skips_gestures = true}, at);
    }
}

press_key :: (code: u32) {
    state := *input.keys[code];
    if state.held return;

    set_held(state, true);
    add_code(*input.pressed_keys, code);
    if code == cast(u32) input.exit_key window.close_requested = true;
}

let_go :: (keeps_played: bool) {
    for *state, code: input.keys    if !(keeps_played && input.played_keys[code]) set_held(state, false);
    for *state, code: input.buttons if !(keeps_played && input.played_buttons[code]) set_held(state, false);
    for *gamepad: input.gamepads    if !(keeps_played && gamepad.played) release_gamepad_buttons(gamepad);
    release_contacts(keeps_played);
}

place_pointer :: (change: AutomationEvent, at: Moment) {
    input.x = change.x;
    input.y = change.y;
    input.pointer_played = is_played(at);
}

record_dropped_file :: (path: *u8) {
    if path == null return;

    if input.new_drop release_dropped_files();
    input.new_drop = false;
    if !input.dropped_files.data input.dropped_files.allocator = context.default_allocator;
    push_allocator(input.dropped_files.allocator);
    array_add(*input.dropped_files, copy_string(to_string(path)));
}

empty_queue :: (queue: *Code_Queue) {
    array_reset_keeping_memory(*queue.codes);
    queue.next = 0;
}
