#module_parameters(BUTTON_STATE: Type);

#load "gamepads.jai";
#load "gestures.jai";

Window_State :: struct {
    handle: *SDL_Window;
    id: SDL_WindowID;
    close_requested: bool;
    reader: Event_Reader;
    stop_renderer: #type () -> string;
    clock: timing.Frame_Clock;
}

window: Window_State;

Input_State :: struct {
    keys: [SDL_SCANCODE_COUNT] BUTTON_STATE;
    buttons: [SDL_BUTTON_X2 + 1] BUTTON_STATE;
    x, y: float32;

    key_repeats: [SDL_SCANCODE_COUNT] u32;
    pressed_keys: Code_Queue;
    characters: Code_Queue;
    text_enabled: bool;
    exit_key: u32;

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

    gamepads_started: bool;
    gamepads: [MAX_GAMEPADS] Gamepad;
    pressed_gamepad_buttons: Code_Queue;

    contacts: [..] Touch_Contact;
    fingers: [..] Finger;
    last_contact_id: u32;
    gestures: Gesture_Tracker;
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

set_held :: (state: *BUTTON_STATE, down: bool) {
    if state.held == down return;
    state.held = down;
    if down {
        state.pressed = true;
        state.press_count += 1;
    } else {
        state.released = true;
    }
}

Event_Reader :: enum {
    LIBRARY;
    HOST_IDLE;
    HOST_POLL;
    HOST_READY;
}

clear_poll_state :: () {
    clear_edges(input.keys);
    clear_edges(input.buttons);
    for *gamepad: input.gamepads clear_edges(gamepad.buttons);
    for *count: input.key_repeats count.* = 0;
    empty_queue(*input.pressed_keys);
    empty_queue(*input.characters);
    empty_queue(*input.pressed_gamepad_buttons);
    input.motion_x, input.motion_y = 0;
    input.wheel_x, input.wheel_y = 0;
    release_dropped_files();
    begin_gesture_poll();
}

release_input :: () {
    if input.text_enabled SDL_StopTextInput(window.handle);
    if input.cursor_locked SDL_SetWindowRelativeMouseMode(window.handle, false);
    if input.cursor_hidden SDL_ShowCursor();
    for cursor: input.cursors if cursor SDL_DestroyCursor(cursor);

    stop_gamepads();
    release_dropped_files();
    array_free(input.dropped_files);
    array_free(input.pressed_keys.codes);
    array_free(input.characters.codes);
    array_free(input.pressed_gamepad_buttons.codes);
    array_free(input.contacts);
    array_free(input.fingers);
    input = .{};
}

apply_event :: (event: *SDL_Event) {
    if event.type == SDL_EVENT_QUIT ||
        (event.type == SDL_EVENT_WINDOW_CLOSE_REQUESTED && event.window.windowID == window.id) {
        window.close_requested = true;
    } else {
        record_input_event(event, window.id);
    }
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
#import "Unicode";
timing :: #import "mrknlib/timing";

clear_edges :: (states: [] BUTTON_STATE) {
    for *state: states {
        state.pressed = false;
        state.released = false;
        state.press_count = 0;
    }
}

record_input_event :: (event: *SDL_Event, id: SDL_WindowID) {
    if event.type == {
        case SDL_EVENT_KEY_DOWN; #through;
        case SDL_EVENT_KEY_UP;
            if event.key.windowID == id record_key(*event.key, event.type == SDL_EVENT_KEY_DOWN);

        case SDL_EVENT_TEXT_INPUT;
            if belongs_to_window(event.text.windowID, id) record_text(event.text.text);

        case SDL_EVENT_MOUSE_BUTTON_DOWN; #through;
        case SDL_EVENT_MOUSE_BUTTON_UP;
            if event.button.windowID != id return;
            code := event.button.button;
            if code < input.buttons.count set_held(*input.buttons[code], event.type == SDL_EVENT_MOUSE_BUTTON_DOWN);
            input.x = event.button.x;
            input.y = event.button.y;
            record_mouse_press(*event.button);

        case SDL_EVENT_MOUSE_MOTION;
            if event.motion.windowID != id return;
            input.x = event.motion.x;
            input.y = event.motion.y;
            input.motion_x += event.motion.xrel;
            input.motion_y += event.motion.yrel;
            record_mouse_drag(*event.motion);

        case SDL_EVENT_MOUSE_WHEEL;
            if belongs_to_window(event.wheel.windowID, id) record_wheel(*event.wheel);

        case SDL_EVENT_WINDOW_MOUSE_ENTER; #through;
        case SDL_EVENT_WINDOW_MOUSE_LEAVE;
            if event.window.windowID == id input.pointer_inside = event.type == SDL_EVENT_WINDOW_MOUSE_ENTER;

        case SDL_EVENT_WINDOW_FOCUS_LOST;
            if event.window.windowID != id return;
            for *state: input.keys set_held(state, false);
            for *state: input.buttons set_held(state, false);
            for 0..MAX_GAMEPADS - 1 release_gamepad_buttons(it);
            release_contacts();

        case SDL_EVENT_DROP_FILE;
            if belongs_to_window(event.drop.windowID, id) record_dropped_file(event.drop.data);

        case SDL_EVENT_GAMEPAD_ADDED;    connect_gamepad(event.gdevice.which);
        case SDL_EVENT_GAMEPAD_REMOVED;  disconnect_gamepad(event.gdevice.which);
        case SDL_EVENT_GAMEPAD_REMAPPED; remap_gamepad(event.gdevice.which);

        case SDL_EVENT_GAMEPAD_BUTTON_DOWN; #through;
        case SDL_EVENT_GAMEPAD_BUTTON_UP;
            record_gamepad_button(*event.gbutton);

        case SDL_EVENT_GAMEPAD_AXIS_MOTION;
            record_gamepad_axis(*event.gaxis);

        case SDL_EVENT_FINGER_DOWN;     begin_contact(*event.tfinger);
        case SDL_EVENT_FINGER_MOTION;   move_contact(*event.tfinger);
        case SDL_EVENT_FINGER_UP;       lift_contact(*event.tfinger);
        case SDL_EVENT_FINGER_CANCELED; cancel_contact(*event.tfinger);
    }
}

belongs_to_window :: (event_window: SDL_WindowID, id: SDL_WindowID) -> bool {
    return event_window == id || event_window == 0;
}

record_key :: (event: *SDL_KeyboardEvent, down: bool) {
    code := cast(u32) event.scancode;
    if code == 0 || code >= input.keys.count return;

    state := *input.keys[code];
    if event.repeat {
        if state.held input.key_repeats[code] += 1;
        return;
    }
    already_held := state.held;
    set_held(state, down);
    if down && !already_held {
        add_code(*input.pressed_keys, code);
        if code == input.exit_key window.close_requested = true;
    }
}

record_text :: (utf8: *u8) {
    if !input.text_enabled || utf8 == null return;

    remaining := to_string(utf8);
    while remaining add_code(*input.characters, utf8_next_character(*remaining));
}

record_wheel :: (event: *SDL_MouseWheelEvent) {
    direction: float32 = ifx event.direction == .FLIPPED then -1 else 1;
    input.wheel_x += event.x * direction;
    input.wheel_y += event.y * direction;
}

record_dropped_file :: (path: *u8) {
    if path == null return;

    if !input.dropped_files.data input.dropped_files.allocator = context.default_allocator;
    push_allocator(input.dropped_files.allocator);
    array_add(*input.dropped_files, copy_string(to_string(path)));
}

release_dropped_files :: () {
    for path: input.dropped_files free(path.data, input.dropped_files.allocator);
    array_reset_keeping_memory(*input.dropped_files);
}

empty_queue :: (queue: *Code_Queue) {
    array_reset_keeping_memory(*queue.codes);
    queue.next = 0;
}
