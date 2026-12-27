#import "Math";
#load "dummy_input.jai";
#load "key_usages.jai";
#load "timed_input.jai";
#load "virtual_gamepads.jai";

A :: 0;
B :: 1;
STICK_Y :: 1;
UNNAMED_KEY :: 100;
LONG_PAUSE_MS :: 310;

Press :: struct {
    slot: s64;
    button: m.GamepadButton;
}

Snapshot :: struct {
    width, height: s32;
    keys: [512] m.KeyState;
    repeats: [512] bool;
    pressed_keys: [16] m.KeyboardKey;
    pressed_key_count: s64;
    characters: [16] u32;
    character_count: s64;

    mouse: [7] m.KeyState;
    x, y, motion_x, motion_y, wheel_x, wheel_y, dominant_wheel: float32;
    inside: bool;
    closing: bool;

    connected: [m.MAX_GAMEPADS] bool;
    pad_buttons: [m.MAX_GAMEPADS] [18] m.KeyState;
    axes: [m.MAX_GAMEPADS] [6] float32;
    pad_press: Press;

    contacts: [8] Contact;
    contact_count: s64;
    gesture: Seen_Gesture;
}

Step :: struct {
    label: string;
    push: () -> ();
    expect: () -> ();
}

seen: Snapshot;
label: string;

look :: () {
    seen = .{width = m.get_screen_width(), height = m.get_screen_height()};
    for *seen.keys it.* = m.key_state(cast(m.KeyboardKey) it_index);
    for *seen.repeats it.* = m.is_key_pressed_repeat(cast(m.KeyboardKey) it_index);
    while true {
        key := m.get_key_pressed();
        ok := key != .NULL;
        if !ok break;
        seen.pressed_keys[seen.pressed_key_count] = key;
        seen.pressed_key_count += 1;
    }
    while true {
        character := m.get_char_pressed();
        ok := character != 0;
        if !ok break;
        seen.characters[seen.character_count] = character;
        seen.character_count += 1;
    }

    for *seen.mouse it.* = m.mouse_button_state(cast(m.MouseButton) it_index);
    position := m.get_mouse_position();
    seen.x, seen.y = position.x, position.y;
    delta := m.get_mouse_delta();
    seen.motion_x, seen.motion_y = delta.x, delta.y;
    wheel_move := m.get_mouse_wheel_move_v();
    seen.wheel_x, seen.wheel_y = wheel_move.x, wheel_move.y;
    seen.dominant_wheel = m.get_mouse_wheel_move();
    seen.inside = m.is_cursor_on_screen();
    seen.closing = m.window_should_close();

    for *connected, slot: seen.connected {
        connected.* = m.is_gamepad_available(slot);
        for *seen.pad_buttons[slot] it.* = m.gamepad_button_state(slot, cast(m.GamepadButton) it_index);
        for *seen.axes[slot] it.* = m.get_gamepad_axis_movement(slot, cast(m.GamepadAxis) it_index);
    }
    seen.pad_press.button, seen.pad_press.slot = m.get_gamepad_button_pressed();

    seen.contact_count = m.get_touch_point_count();
    for contacts() seen.contacts[it_index] = it;
    seen.gesture = seen_gesture();
}

same_state :: (a: m.KeyState, b: m.KeyState) -> bool {
    return a.pressed == b.pressed && a.held == b.held && a.released == b.released && a.press_count == b.press_count;
}

expect_same :: (what: string, a: Snapshot, b: Snapshot) {
    check(a.width == b.width && a.height == b.height, "% %: window % x %, noted % x %", label, what, a.width, a.height, b.width, b.height);
    for a.keys check(same_state(it, b.keys[it_index]), "% %: key % is %, noted %", label, what, it_index, it, b.keys[it_index]);
    for a.repeats check(it == b.repeats[it_index], "% %: key % repeats", label, what, it_index);
    check(a.pressed_key_count == b.pressed_key_count, "% %: pressed key count", label, what);
    for a.pressed_keys check(it == b.pressed_keys[it_index], "% %: pressed key %", label, what, it_index);
    check(a.character_count == b.character_count, "% %: character count", label, what);
    for a.characters check(it == b.characters[it_index], "% %: character %", label, what, it_index);

    for a.mouse check(same_state(it, b.mouse[it_index]), "% %: mouse button %", label, what, it_index);
    check(a.x == b.x && a.y == b.y, "% %: pointer (%, %), noted (%, %)", label, what, a.x, a.y, b.x, b.y);
    check(a.motion_x == b.motion_x && a.motion_y == b.motion_y, "% %: pointer motion", label, what);
    check(a.wheel_x == b.wheel_x && a.wheel_y == b.wheel_y && a.dominant_wheel == b.dominant_wheel, "% %: wheel", label, what);
    check(a.inside == b.inside, "% %: pointer inside", label, what);
    check(a.closing == b.closing, "% %: close request", label, what);

    for connected, slot: a.connected {
        check(connected == b.connected[slot], "% %: slot % connected %", label, what, slot, connected);
        for a.pad_buttons[slot] check(same_state(it, b.pad_buttons[slot][it_index]), "% %: slot % button %", label, what, slot, it_index);
        for a.axes[slot] check(it == b.axes[slot][it_index], "% %: slot % axis %", label, what, slot, it_index);
    }
    check(a.pad_press.slot == b.pad_press.slot && a.pad_press.button == b.pad_press.button, "% %: gamepad press", label, what);

    check(a.contact_count == b.contact_count, "% %: % contacts, noted %", label, what, a.contact_count, b.contact_count);
    for a.contacts {
        other := b.contacts[it_index];
        check(it.id == other.id && it.x == other.x && it.y == other.y, "% %: contact % is %, noted %", label, what, it_index, it, other);
    }
    expect_same_gesture(what, a.gesture, b.gesture);
}

expect_same_gesture :: (what: string, a: Seen_Gesture, b: Seen_Gesture) {
    check(a.kind == b.kind, "% %: gesture %, noted %", label, what, a.kind, b.kind);
    check(a.drag.x == b.drag.x && a.drag.y == b.drag.y && a.drag_angle == b.drag_angle, "% %: drag", label, what);
    check(a.pinch.x == b.pinch.x && a.pinch.y == b.pinch.y && a.pinch_angle == b.pinch_angle, "% %: pinch", label, what);
}

expect_state :: (what: string, state: m.KeyState, presses: u32, held: bool, released: bool) {
    check(state.press_count == presses && state.pressed == (presses > 0), "%: % has % presses", label, what, state.press_count);
    check(state.held == held && state.released == released, "%: % held % released %", label, what, state.held, state.released);
}

expect_key :: (key: m.KeyboardKey, presses: u32, held: bool, released: bool) {
    expect_state(tprint("key %", key), seen.keys[cast(u32) key], presses, held, released);
}

expect_mouse :: (button: m.MouseButton, presses: u32, held: bool, released: bool) {
    expect_state(tprint("mouse button %", button), seen.mouse[cast(u32) button], presses, held, released);
}

expect_pad_button :: (slot: s64, button: m.GamepadButton, presses: u32, held: bool, released: bool) {
    expect_state(tprint("% in slot %", button, slot), seen.pad_buttons[slot][cast(u32) button], presses, held, released);
}

expect_key_presses :: (expected: .. m.KeyboardKey) {
    check(seen.pressed_key_count == expected.count, "%: % key presses, expected %", label, seen.pressed_key_count, expected.count);
    for expected check(seen.pressed_keys[it_index] == it, "%: key press % is %, expected %", label, it_index, seen.pressed_keys[it_index], it);
}

expect_characters :: (expected: .. u32) {
    check(seen.character_count == expected.count, "%: % characters, expected %", label, seen.character_count, expected.count);
    for expected check(seen.characters[it_index] == it, "%: character % is %, expected %", label, it_index, seen.characters[it_index], it);
}

expect_pad_press :: (slot: s64, button: m.GamepadButton) {
    press := seen.pad_press;
    check(press.slot == slot && press.button == button, "%: gamepad press %, expected % in slot %", label, press, button, slot);
}

expect_pointer :: (x: float32, y: float32, motion_x: float32, motion_y: float32) {
    check(seen.x == x && seen.y == y, "%: pointer at (%, %), expected (%, %)", label, seen.x, seen.y, x, y);
    check(seen.motion_x == motion_x && seen.motion_y == motion_y, "%: motion (%, %)", label, seen.motion_x, seen.motion_y);
}

expect_wheel :: (x: float32, y: float32, dominant: float32) {
    check(seen.wheel_x == x && seen.wheel_y == y && seen.dominant_wheel == dominant, "%: wheel (%, %)", label, seen.wheel_x, seen.wheel_y);
}

expect_axis :: (slot: s64, axis: m.GamepadAxis, expected: float32, tolerance: float32 = 0) {
    actual := seen.axes[slot][cast(u32) axis];
    check(abs(actual - expected) <= tolerance, "%: % in slot % is %, expected %", label, axis, slot, actual, expected);
}

expect_contacts :: (expected: .. Contact) {
    check(seen.contact_count == expected.count, "%: % contacts, expected %", label, seen.contact_count, expected.count);
    for expected {
        contact := seen.contacts[it_index];
        same_place := abs(contact.x - it.x) < 0.001 && abs(contact.y - it.y) < 0.001;
        check(contact.id == it.id && same_place, "%: contact % is %, expected %", label, it_index, contact, it);
    }
}

expect_gesture :: (kind: m.Gesture) {
    check(seen.gesture.kind == kind, "%: gesture %, expected %", label, seen.gesture.kind, kind);
}

expect_drag :: (kind: m.Gesture, x: float32, y: float32, angle: float32) {
    expect_gesture(kind);
    drag := seen.gesture.drag;
    check(abs(drag.x - x) < 0.00001 && abs(drag.y - y) < 0.00001, "%: drag %, expected (%, %)", label, drag, x, y);
    check(abs(seen.gesture.drag_angle - angle) < 0.005, "%: drag angle %, expected %", label, seen.gesture.drag_angle, angle);
}

expect_pinch :: (kind: m.Gesture, x: float32) {
    expect_gesture(kind);
    pinch := seen.gesture.pinch;
    check(abs(pinch.x - x) < 0.00001 && abs(pinch.y) < 0.00001 && seen.gesture.pinch_angle == 0, "%: pinch %, expected (%, 0)", label, pinch, x);
}

queue_text :: (text: *u8) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_TEXT_INPUT;
    event.text.windowID = fixture_id;
    event.text.text = text;
    queue_event(event);
}

queue_wheel :: (x: float32, y: float32, flipped := false) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_WHEEL;
    event.wheel.windowID = fixture_id;
    event.wheel.x = x;
    event.wheel.y = y;
    if flipped event.wheel.direction = .FLIPPED;
    queue_event(event);
}

tap_key :: (key: m.KeyboardKey) {
    queue_key(usage_of(key), true);
    queue_key(usage_of(key), false);
}

open_window_without_pointer :: () {
    open_fixture_window();
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_LEAVE, fixture_id);
    poll_snapshot();
}

first_pad, second_pad: Virtual_Pad;

EVERYTHING :: Step.[
    .{"empty frame", () {}, () {
        expect_key_presses();
        expect_characters();
        expect_pad_press(0, .UNKNOWN);
        expect_contacts();
        expect_pointer(0, 0, 0, 0);
        check(!seen.inside && !seen.closing, "%: pointer inside % closing %", label, seen.inside, seen.closing);
    }},
    .{"typing and pointer", () {
        ok, error := m.set_text_input(true);
        check(ok, "turn on text input: %", error);
        queue_key(usage_of(.A), true);
        queue_text("\xC3\xA9\xF0\x9F\x98\x80".data);
        queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_ENTER, fixture_id);
        queue_mouse_motion(10, 10.25, 20.5, motion_x = 3, motion_y = -2);
        queue_mouse_motion(11, 17.125, 23, motion_x = 4.5, motion_y = 5);
    }, () {
        expect_key(.A, 1, true, false);
        expect_key_presses(.A);
        expect_characters(0xe9, 0x1f600);
        expect_pointer(17.125, 23, 7.5, 3);
        check(seen.inside, "%: the pointer is not inside", label);
    }},
    .{"several events for one key", () {
        queue_key(usage_of(.A), false);
        tap_key(.A);
        queue_key(usage_of(.B), true);
        for 1..2 queue_key(usage_of(.B), true, repeat = true);
        tap_key(.A);
        queue_key(UNNAMED_KEY, true);
    }, () {
        expect_key(.A, 2, false, true);
        expect_key(.B, 1, true, false);
        expect_key(.NULL, 0, false, false);
        check(seen.repeats[cast(u32) m.KeyboardKey.B], "%: B repeats", label);
        expect_key_presses(.A, .B, .A);
        expect_characters();
        expect_pointer(17.125, 23, 0, 0);
    }},
    .{"wheel and mouse buttons", () {
        queue_wheel(2, 1);
        queue_wheel(0.5, -0.25, flipped = true);
        queue_mouse_button(true, 20, 30, 40, button = 4);
        queue_mouse_button(false, 21, 30, 40, button = 4);
        queue_mouse_button(true, 22, 31.5, 41.25, button = 3);
        queue_mouse_button(true, 23, 32.5, 41.25, button = 9);
    }, () {
        expect_wheel(1.5, 1.25, 1.5);
        expect_mouse(.SIDE, 1, false, true);
        expect_mouse(.RIGHT, 1, true, false);
        expect_mouse(.LEFT, 0, false, false);
        expect_pointer(32.5, 41.25, 0, 0);
        expect_gesture(.NONE);
        expect_key(.B, 0, true, false);
        check(!seen.repeats[cast(u32) m.KeyboardKey.B], "%: old repeats", label);
    }},
    .{"gamepad connects with a pushed stick", () {
        first_pad = plug_in("First pad");
        set_axis(first_pad, STICK_Y, MOST);
    }, () {
        check(seen.connected[0] && !seen.connected[1], "%: slots", label);
        expect_axis(0, .LEFT_Y, 1);
        expect_pad_press(0, .UNKNOWN);
        expect_wheel(0, 0, 0);
    }},
    .{"gamepad buttons and axes", () {
        set_button(first_pad, A, true);
        set_axis(first_pad, LEFT_PULL, MOST);
        set_axis(first_pad, STICK_X, LEAST);
        set_axis(first_pad, STICK_X, 1);
    }, () {
        expect_pad_button(0, .RIGHT_FACE_DOWN, 1, true, false);
        expect_pad_button(0, .LEFT_TRIGGER_2, 1, true, false);
        expect_axis(0, .LEFT_TRIGGER, 1);
        expect_axis(0, .LEFT_Y, 1);
        expect_axis(0, .LEFT_X, 0.0000305185, 0.0000000001);
        expect_pad_press(0, .LEFT_TRIGGER_2);
    }},
    .{"second gamepad", () { second_pad = plug_in("Second pad"); }, () {
        check(seen.connected[0] && seen.connected[1] && !seen.connected[2], "%: slots", label);
        expect_pad_button(0, .RIGHT_FACE_DOWN, 0, true, false);
        expect_axis(0, .LEFT_TRIGGER, 1);
    }},
    .{"presses in order across queues", () {
        set_button(second_pad, B, true);
        queue_key(usage_of(.SPACE), true);
        set_button(first_pad, A, false);
        set_button(first_pad, A, true);
        queue_key(usage_of(.ENTER), true);
        set_axis(first_pad, LEFT_PULL, LEAST);
        set_axis(second_pad, STICK_X, MOST);
    }, () {
        expect_key_presses(.SPACE, .ENTER);
        expect_pad_press(0, .RIGHT_FACE_DOWN);
        expect_pad_button(0, .RIGHT_FACE_DOWN, 1, true, true);
        expect_pad_button(0, .LEFT_TRIGGER_2, 0, false, true);
        expect_axis(0, .LEFT_TRIGGER, -1);
        expect_axis(1, .LEFT_X, 1);
    }},
    .{"gamepad disconnects", () { unplug(*first_pad); }, () {
        check(!seen.connected[0] && seen.connected[1], "%: slots", label);
        expect_pad_button(0, .RIGHT_FACE_DOWN, 0, false, true);
        expect_axis(0, .LEFT_X, 0);
        expect_axis(0, .LEFT_Y, 0);
        expect_pad_button(1, .RIGHT_FACE_RIGHT, 0, true, false);
        expect_axis(1, .LEFT_X, 1);
    }},
    .{"fingers land", () {
        land(7, 2000, 100, 60);
        land(9, 2010, 200, 120);
    }, () {
        expect_contacts(.{1, 100, 60}, .{2, 200, 120});
        expect_gesture(.HOLD);
        expect_pad_button(0, .RIGHT_FACE_DOWN, 0, false, false);
    }},
    .{"fingers move and lift", () {
        slide(9, 2020, 240.5, 120.25);
        lift(7, 2030, 101, 61);
    }, () {
        expect_contacts(.{2, 240.5, 120.25});
        expect_gesture(.NONE);
    }},
    .{"finger canceled and a new one", () {
        cancel(9, 2040, 240.5, 120.25);
        land(7, 2050, 10, 20);
    }, () {
        expect_contacts(.{3, 10, 20});
        expect_gesture(.TAP);
    }},
    .{"focus lost", () {
        queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
        queue_key(usage_of(.B), true, repeat = true);
        queue_key(usage_of(.A), true);
        slide(7, 2060, 50, 50);
    }, () {
        expect_key(.B, 0, false, true);
        expect_key(.A, 1, true, false);
        check(!seen.repeats[cast(u32) m.KeyboardKey.B], "%: a released key repeats", label);
        expect_mouse(.RIGHT, 0, false, true);
        expect_pad_button(1, .RIGHT_FACE_RIGHT, 0, false, true);
        expect_axis(1, .LEFT_X, 1);
        expect_contacts();
        expect_gesture(.NONE);
    }},
    .{"mouse events made from a touch", () {
        queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_LEAVE, fixture_id);
        queue_mouse_motion(2100, 60, 70, mouse = SDL.SDL_TOUCH_MOUSEID, motion_x = 1, motion_y = 2);
        queue_mouse_button(true, 2100, 60, 70, mouse = SDL.SDL_TOUCH_MOUSEID);
    }, () {
        check(!seen.inside, "%: the pointer is still inside", label);
        expect_mouse(.LEFT, 1, true, false);
        expect_pointer(60, 70, 1, 2);
        expect_gesture(.NONE);
        expect_key(.A, 0, true, false);
    }},
    .{"close request", () { queue_window_event(SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED, fixture_id); }, () {
        check(seen.closing, "%: not closing", label);
    }},
    .{"after the close request", () {}, () {
        check(seen.closing, "%: not closing", label);
        expect_mouse(.LEFT, 0, true, false);
    }},
];

GESTURES :: Step.[
    .{"tap", () { land(1, 0, 100, 120); }, () { expect_drag(.TAP, 0, 0, 0); }},
    .{"tap ends", () { lift(1, 50, 100, 120); }, () { expect_gesture(.NONE); }},
    .{"double tap", () { land(1, 299, 100, 120); }, () { expect_gesture(.DOUBLETAP); }},
    .{"hold after a double tap", () {}, () { expect_gesture(.HOLD); }},
    .{"double tap ends", () { lift(1, 350, 100, 120); }, () { expect_gesture(.NONE); }},
    .{"tap again", () { land(1, 1000, 100, 120); }, () { expect_gesture(.TAP); }},
    .{"early movement", () { slide(1, 1299, 140, 120); }, () { expect_drag(.HOLD, 0.1, 0, 0); }},
    .{"drag", () { slide(1, 1301, 200, 96); }, () { expect_drag(.DRAG, 0.25, -0.1, 13.49573); }},
    .{"drag without movement", () {}, () { expect_gesture(.DRAG); }},
    .{"drag ends", () { lift(1, 1400, 300, 96); }, () { expect_gesture(.NONE); }},
    .{"before a swipe right", () { land(1, 2000, 200, 120); }, () { expect_gesture(.TAP); }},
    .{"swipe right", () { lift(1, 2100, 220, 120); }, () { expect_drag(.SWIPE_RIGHT, 0.05, 0, 0); }},
    .{"after a swipe", () {}, () { expect_gesture(.NONE); }},
    .{"before a swipe left", () { land(1, 3000, 200, 120); }, () { expect_gesture(.TAP); }},
    .{"swipe left", () { lift(1, 3100, 180, 120); }, () { expect_drag(.SWIPE_LEFT, -0.05, 0, 180); }},
    .{"before a swipe up", () { land(1, 4000, 200, 120); }, () { expect_gesture(.TAP); }},
    .{"swipe up", () { lift(1, 4100, 200, 108); }, () { expect_drag(.SWIPE_UP, 0, -0.05, 90); }},
    .{"before a swipe down", () { land(1, 5000, 200, 120); }, () { expect_gesture(.TAP); }},
    .{"swipe down", () { lift(1, 5100, 200, 132); }, () { expect_drag(.SWIPE_DOWN, 0, 0.05, 270); }},
    .{"two fingers", () { land(1, 6000, 100, 120); land(2, 6010, 200, 120); }, () { expect_pinch(.HOLD, 0.25); }},
    .{"pinch out", () { slide(2, 6020, 240, 120); }, () { expect_pinch(.PINCH_OUT, 0.35); }},
    .{"pinch in", () { slide(2, 6030, 160, 120); }, () { expect_pinch(.PINCH_IN, 0.15); }},
    .{"back to the start", () { slide(2, 6040, 200, 120); }, () { expect_pinch(.HOLD, 0.25); }},
    .{"two fingers lift", () { lift(2, 6050, 200, 120); lift(1, 6050, 100, 120); }, () { expect_gesture(.NONE); }},
    .{"first of two slow taps", () { land(1, 7000, 100, 120); lift(1, 7010, 100, 120); }, () { expect_gesture(.TAP); }},
    .{"second of two slow taps", () { land(1, 7301, 100, 120); }, () { expect_gesture(.TAP); }},
    .{"slow tap ends", () { lift(1, 7350, 100, 120); }, () { expect_gesture(.NONE); }},
    .{"before a slow lift", () { land(1, 8000, 200, 120); }, () { expect_gesture(.TAP); }},
    .{"too slow for a swipe", () { lift(1, 8260, 220, 120); }, () { expect_gesture(.NONE); }},
    .{"drag in one frame", () { land(1, 9000, 100, 120); slide(1, 9350, 200, 120); }, () { expect_drag(.DRAG, 0.25, 0, 0); }},
    .{"that drag ends", () { lift(1, 9400, 200, 120); }, () { expect_gesture(.NONE); }},
    .{"mouse press", () { queue_mouse_button(true, 10000, 100, 120); }, () { expect_gesture(.TAP); }},
    .{"mouse drag", () { queue_mouse_motion(10301, 140, 80); }, () { expect_drag(.DRAG, 0.1, -0.1666667, 45); }},
    .{"mouse release", () { queue_mouse_button(false, 10400, 140, 80); }, () { expect_gesture(.NONE); }},
    .{"mouse press before a swipe", () { queue_mouse_button(true, 11000, 100, 120); }, () { expect_gesture(.TAP); }},
    .{"mouse swipe", () { queue_mouse_button(false, 11050, 100, 40); }, () { expect_drag(.SWIPE_UP, 0, -0.3333333, 90); }},
];

recorded: m.AutomationEventList;

start_recording :: (first_frame: s64 = 0) {
    time_origin_ns = SDL.SDL_GetTicksNS();
    record_from(first_frame);
}

record_from :: (first_frame: s64) {
    recorded = .{};
    m.set_automation_event_list(*recorded);
    m.set_automation_event_base_frame(first_frame);
    ok, error := m.start_automation_event_recording();
    check(ok && !error, "%: start recording: %", label, error);
}

stop_recording :: () -> [] m.AutomationEvent {
    m.stop_automation_event_recording();
    return recorded.events;
}

record_steps :: (steps: [] Step, first_frame: s64) -> [] m.AutomationEvent, [] Snapshot {
    noted: [..] Snapshot;
    start_recording(first_frame);
    for steps {
        label = it.label;
        it.push();
        poll_snapshot();
        look();
        it.expect();
        array_add(*noted, seen);
    }
    return stop_recording(), noted;
}

play :: (event: m.AutomationEvent) {
    ok, error := m.play_automation_event(event);
    check(ok && !error, "%: play %: %", label, event, error);
}

play_frame :: (events: [] m.AutomationEvent, frame: s64) {
    poll_snapshot();
    for events if it.frame == frame play(it);
    look();
}

play_steps :: (steps: [] Step, events: [] m.AutomationEvent, noted: [] Snapshot, first_frame: s64, pause_ms: u32 = 0) {
    for steps {
        label = tprint("replay of %", it.label);
        if pause_ms SDL.SDL_Delay(pause_ms);
        play_frame(events, first_frame + it_index);
        it.expect();
        expect_same("replayed", seen, noted[it_index]);
    }
    poll_snapshot();
}

saved_text: string;

save_and_load :: (events: [] m.AutomationEvent) -> [] m.AutomationEvent {
    m.set_save_file_text_callback((path: string, text: string, user_data: *void) -> bool {
        saved_text = copy_string(text);
        return true;
    });
    m.set_load_file_text_callback((path: string, user_data: *void) -> text: string, ok: bool {
        return copy_string(saved_text), true;
    });
    saved, save_error := m.export_automation_event_list(.{events = events}, "session");
    check(saved, "save: %", save_error);
    list, load_error := m.load_automation_event_list("session");
    loaded := list.events;
    check(!load_error && loaded.count == events.count, "load % of % events: %", loaded.count, events.count, load_error);
    m.set_save_file_text_callback(null);
    m.set_load_file_text_callback(null);
    free(saved_text);
    return loaded;
}

reopen :: () {
    m.close_window();
    open_window_without_pointer();
}

check_every_kind :: () {
    FIRST :: 40;
    open_window_without_pointer();
    events, noted := record_steps(EVERYTHING, FIRST);
    unplug(*second_pad);
    expect_recorded_key_order(events, FIRST + 2);
    expect_recorded_trigger(events);

    reopen();
    play_steps(EVERYTHING, events, noted, FIRST);
    reopen();
    loaded := save_and_load(events);
    play_steps(EVERYTHING, loaded, noted, FIRST);
    m.close_window();
    array_free(loaded);
    array_free(events);
    array_free(noted);
}

expect_recorded_trigger :: (events: [] m.AutomationEvent) {
    positions: [..] float32;
    defer array_free(positions);
    for events if it.type == .GAMEPAD_AXIS_MOVED && it.code == xx m.GamepadAxis.LEFT_TRIGGER array_add(*positions, it.x);
    check(positions.count == 2 && positions[0] == 1 && positions[1] == -1, "the trigger is recorded as %", positions);
}

expect_recorded_key_order :: (events: [] m.AutomationEvent, frame: s64) {
    kinds := m.AutomationEventType.[.KEY_UP, .KEY_DOWN, .KEY_UP, .KEY_DOWN, .KEY_REPEATED, .KEY_REPEATED, .KEY_DOWN, .KEY_UP];
    codes := m.KeyboardKey.[.A, .A, .A, .B, .B, .B, .A, .A];
    found := 0;
    for events {
        if it.frame != frame continue;
        check(found < kinds.count && it.type == kinds[found] && it.code == cast(u32) codes[found], "recorded event % of the key frame is %", found, it);
        found += 1;
    }
    check(found == kinds.count, "% events in the key frame", found);
    check(events[0].frame == frame - 1, "the empty frame has events");

    previous := events[0].frame;
    for events {
        check(it.frame >= previous, "frame % follows frame %", it.frame, previous);
        previous = it.frame;
        if it.type == .TOUCH_LANDED && it.source == 1 check(it.seconds > 1.5 && it.seconds <= 2, "landing 2 s after the start has time %", it.seconds);
    }
}

check_gestures :: () {
    open_window_without_pointer();
    events, noted := record_steps(GESTURES, 0);
    reopen();
    play_steps(GESTURES, events, noted, 0);
    reopen();
    loaded := save_and_load(events);
    play_steps(GESTURES, loaded, noted, 0, pause_ms = ifx host_events then 0 else LONG_PAUSE_MS);
    m.close_window();
    array_free(loaded);
    array_free(events);
    array_free(noted);
}

check_hold_time :: () {
    label = "hold time of a replay";
    open_window_without_pointer();
    before_landing := SDL.SDL_GetTicksNS();
    poll_snapshot();
    after_landing := SDL.SDL_GetTicksNS();
    play(.{type = .POINTER_MOVED, seconds = 4990});
    play(.{type = .TOUCH_LANDED, seconds = 5000, source = 1, x = 100, y = 120});
    SDL.SDL_Delay(30);
    before := SDL.SDL_GetTicksNS();
    poll_snapshot();
    after := SDL.SDL_GetTicksNS();
    look();
    expect_gesture(.HOLD);
    held := cast(float64) seen.gesture.hold_seconds;
    least := cast(float64) (before - after_landing) / 1000000000;
    most := cast(float64) (after - before_landing) / 1000000000;
    check(held >= least - 0.0001 && held <= most + 0.0001, "%: held for % s, expected % to % s", label, held, least, most);
    m.close_window();
}

Early_Start :: struct {
    label: string;
    before: () -> ();
    during: () -> ();
    expect: () -> ();
}

GESTURES_IN_PROGRESS :: Early_Start.[
    .{"finger that lands before the start", () { land(1, 0, 100, 120); }, () { slide(1, 350, 140, 120); }, () { expect_drag(.DRAG, 0.1, 0, 0); }},
    .{"finger down for 5 s before the start", () { time_origin_ns -= 5000000000; land(1, 0, 100, 120); }, () { lift(1, 5020, 300, 120); }, () { expect_gesture(.NONE); }},
    .{"finger that moves before the start", () { land(1, 0, 100, 120); slide(1, 100, 110, 120); }, () { lift(1, 200, 140, 120); }, () { expect_drag(.SWIPE_RIGHT, 0.1, 0, 0); }},
    .{"finger that drags before the start", () { land(1, 0, 100, 120); slide(1, 310, 140, 120); }, () { lift(1, 320, 300, 120); }, () { expect_gesture(.NONE); }},
    .{"finger that drags and returns before the start", () { land(1, 0, 100, 120); slide(1, 310, 140, 120); slide(1, 311, 100, 120); }, () { lift(1, 320, 300, 120); }, () { expect_gesture(.NONE); }},
    .{"pinch before the start", () { land(1, 0, 100, 120); land(2, 0, 200, 120); slide(2, 10, 240, 120); }, () { slide(2, 20, 210, 120); }, () { expect_pinch(.PINCH_OUT, 0.275); }},
    .{"finger left from a pinch", () { land(1, 0, 100, 120); land(2, 0, 200, 120); lift(2, 10, 200, 120); }, () { slide(1, 500, 200, 120); }, () { expect_gesture(.NONE); expect_contacts(.{1, 200, 120}); }},
    .{"three fingers", () { for 1..3 land(cast(u64) it, 0, 100.0 * it, 120); }, () { slide(3, 10, 350, 120); }, () { expect_gesture(.NONE); expect_contacts(.{1, 100, 120}, .{2, 200, 120}, .{3, 350, 120}); }},
    .{"mouse press before the start", () { queue_mouse_button(true, 0, 100, 120); }, () { queue_mouse_motion(301, 140, 80); }, () { expect_drag(.DRAG, 0.1, -0.1666667, 45); expect_pointer(140, 80, 0, 0); }},
    .{"mouse movement before the start", () { queue_mouse_button(true, 0, 100, 120); queue_mouse_motion(10, 120, 120); }, () { queue_mouse_button(false, 100, 140, 120); }, () { expect_drag(.SWIPE_RIGHT, 0.1, 0, 0); }},
    .{"mouse release that waited since before the start", () { time_origin_ns -= 2600000000; queue_mouse_button(true, 0, 100, 120); }, () { queue_mouse_button(false, 600, 140, 120); }, () { expect_gesture(.NONE); }},
    .{"mouse press ended by a finger", () { queue_mouse_button(true, 0, 100, 120); land(1, 10, 200, 120); lift(1, 400, 200, 120); }, () { queue_mouse_motion(700, 200, 120); }, () { expect_gesture(.NONE); }},
];

check_gestures_in_progress :: () {
    for GESTURES_IN_PROGRESS {
        label = it.label;
        open_window_without_pointer();
        time_origin_ns = SDL.SDL_GetTicksNS();
        it.before();
        poll_snapshot();
        poll_snapshot();
        record_from(0);
        poll_snapshot();
        it.during();
        poll_snapshot();
        look();
        it.expect();
        noted := seen;
        events := stop_recording();

        reopen();
        label = tprint("replay of %", it.label);
        play_frame(events, 0);
        play_frame(events, 1);
        it.expect();
        expect_same_gesture("replayed", seen.gesture, noted.gesture);
        array_free(events);
        m.close_window();
    }
}

check_held_input :: () {
    FIRST :: 100;
    open_window_without_pointer();
    first_pad = plug_in("Held pad");
    poll_snapshot();
    set_axis(first_pad, RIGHT_PULL, MOST);
    queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
    poll_snapshot();
    time_origin_ns = SDL.SDL_GetTicksNS();
    set_button(first_pad, A, true);
    set_button(first_pad, B, true);
    set_axis(first_pad, STICK_X, LEAST);
    set_axis(first_pad, LEFT_PULL, MOST);
    queue_key(usage_of(.SPACE), true);
    queue_key(usage_of(.W), true);
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_ENTER, fixture_id);
    queue_mouse_button(true, 0, 50.5, 60, button = 3);
    land(1, 0, 100, 120);
    poll_snapshot();
    poll_snapshot();

    start_recording(FIRST);
    queue_key(usage_of(.SPACE), false);
    set_button(first_pad, A, false);
    poll_snapshot();
    poll_snapshot();
    label = "held input while recording";
    look();
    expect_held_input();
    noted := seen;
    events := stop_recording();
    unplug(*first_pad);
    for events check(it.frame == FIRST, "event % of held input has frame %", it_index, it.frame);

    reopen();
    label = "held input in the first replayed frame";
    play_frame(events, FIRST);
    expect_key(.SPACE, 1, false, true);
    expect_key(.W, 1, true, false);
    expect_mouse(.RIGHT, 1, true, false);
    expect_pad_button(0, .RIGHT_FACE_DOWN, 1, false, true);
    expect_pad_button(0, .RIGHT_FACE_RIGHT, 1, true, false);
    expect_pad_button(0, .LEFT_TRIGGER_2, 1, true, false);
    expect_pad_button(0, .RIGHT_TRIGGER_2, 0, false, false);
    expect_gesture(.TAP);

    label = "held input in the second replayed frame";
    play_frame(events, FIRST + 1);
    expect_held_input();
    expect_same("replayed", seen, noted);
    for 1..3 poll_snapshot();
    label = "held input after the replay";
    look();
    expect_held_input();

    play(.{type = .FOCUS_LOST});
    label = "letting go after the replay";
    look();
    expect_key(.W, 0, false, true);
    expect_mouse(.RIGHT, 0, false, true);
    expect_pad_button(0, .RIGHT_FACE_RIGHT, 0, false, true);
    expect_contacts();
    m.close_window();
    array_free(events);
}

expect_held_input :: () {
    expect_key(.SPACE, 0, false, false);
    expect_key(.W, 0, true, false);
    expect_mouse(.RIGHT, 0, true, false);
    expect_mouse(.LEFT, 0, false, false);
    expect_pointer(50.5, 60, 0, 0);
    check(seen.inside && seen.connected[0], "%: pointer inside %, connected %", label, seen.inside, seen.connected[0]);
    expect_pad_button(0, .RIGHT_FACE_DOWN, 0, false, false);
    expect_pad_button(0, .RIGHT_FACE_RIGHT, 0, true, false);
    expect_pad_button(0, .LEFT_TRIGGER_2, 0, true, false);
    expect_axis(0, .LEFT_X, -1);
    expect_axis(0, .LEFT_TRIGGER, 1);
    expect_pad_button(0, .RIGHT_TRIGGER_2, 0, false, false);
    expect_axis(0, .RIGHT_TRIGGER, 1);
    expect_contacts(.{1, 100, 120});
    expect_gesture(.HOLD);
}

expect_refused_start :: (what: string) {
    ok, error := m.start_automation_event_recording();
    check(!ok && error, "% must refuse a start", what);
}

expect_kinds :: (what: string, events: [] m.AutomationEvent, expected: .. m.AutomationEventType) {
    check(events.count == expected.count, "%: % events, expected %", what, events.count, expected.count);
    for expected check(events[it_index].type == it, "%: event % is %, expected %", what, it_index, events[it_index].type, it);
}

check_start_and_stop :: () {
    open_window_without_pointer();
    m.set_automation_event_list(null);
    expect_refused_start("a missing list");
    recorded = .{};
    m.set_automation_event_list(*recorded);
    empty := stop_recording();
    check(empty.count == 0, "stopping without a recording returned % events", empty.count);
    m.unload_automation_event_list(recorded);

    start_recording(7);
    tap_key(.A);
    poll_snapshot();
    expect_refused_start("a running recording");
    tap_key(.B);
    poll_snapshot();
    first := stop_recording();
    tap_key(.C);
    poll_snapshot();

    start_recording(-3);
    tap_key(.D);
    poll_snapshot();
    second := stop_recording();
    expect_kinds("first recording", first, .KEY_DOWN, .KEY_UP, .KEY_DOWN, .KEY_UP);
    check(first[1].code == xx m.KeyboardKey.A && first[1].frame == 7 && first[2].code == xx m.KeyboardKey.B && first[2].frame == 8, "first recording is %", first);
    expect_kinds("second recording", second, .KEY_DOWN, .KEY_UP);
    check(second[0].code == xx m.KeyboardKey.D && second[0].frame == -3, "second recording is %", second);
    array_free(first);
    array_free(second);

    drop: SDL.SDL_Event;
    drop.type = SDL.SDL_EVENT_DROP_FILE;
    drop.drop.windowID = fixture_id;
    drop.drop.data = "C:\\drop\\file.txt".data;
    start_recording();
    queue_event(drop);
    queue_key(usage_of(.A), true, id = fixture_id + 1);
    poll_snapshot();
    check(m.load_dropped_files().count == 1, "the drop arrives during a recording");
    nothing := stop_recording();
    expect_kinds("a drop and another window", nothing);
    array_free(nothing);
    m.close_window();
}

check_continued_list :: () {
    open_window_without_pointer();
    start_recording(5);
    tap_key(.A);
    poll_snapshot();
    m.stop_automation_event_recording();
    tap_key(.C);
    poll_snapshot();
    ok, error := m.start_automation_event_recording();
    check(ok, "continue a recording: %", error);
    tap_key(.D);
    poll_snapshot();
    events := stop_recording();
    expect_kinds("a continued recording", events, .KEY_DOWN, .KEY_UP, .KEY_DOWN, .KEY_UP);
    check(events[1].code == xx m.KeyboardKey.A && events[1].frame == 5 && events[2].code == xx m.KeyboardKey.D && events[2].frame == 7, "a continued recording is %", events);
    m.unload_automation_event_list(recorded);

    start_recording();
    m.unload_automation_event_list(recorded);
    recorded = .{};
    tap_key(.A);
    poll_snapshot();
    check(!recorded.events.count, "unloading the list ends its recording");
    m.close_window();
}

check_unloading_another_list :: () {
    open_window_without_pointer();
    declared: m.AutomationEventList;
    for m.AutomationEventList.[declared, m.load_automation_event_list("")] {
        start_recording();
        m.unload_automation_event_list(it);
        tap_key(.A);
        poll_snapshot();
        events := stop_recording();
        expect_kinds("a recording while another empty list is unloaded", events, .KEY_DOWN, .KEY_UP);
        array_free(events);
    }
    m.close_window();
}

check_unloading_the_chosen_list :: () {
    open_window_without_pointer();
    for has_events: bool.[false, true] {
        if has_events {
            start_recording();
            tap_key(.A);
            poll_snapshot();
            m.stop_automation_event_recording();
        } else {
            recorded = .{};
            m.set_automation_event_list(*recorded);
        }
        m.unload_automation_event_list(recorded);
        recorded = .{};
        expect_refused_start("an unloaded list");
        tap_key(.B);
        poll_snapshot();
        check(!recorded.events.count, "an unloaded list records % events", recorded.events.count);
    }
    m.close_window();
}

check_press_after_the_end :: () {
    open_window_without_pointer();
    start_recording(5);
    queue_key(usage_of(.A), true);
    poll_snapshot();
    queue_key(usage_of(.A), false);
    poll_snapshot();
    events := stop_recording();
    queue_key(usage_of(.A), true);
    poll_snapshot();

    reopen();
    loaded := save_and_load(events);
    label = "replayed press";
    play_frame(loaded, 5);
    expect_key(.A, 1, true, false);
    label = "replayed release";
    play_frame(loaded, 6);
    expect_key(.A, 0, false, true);
    label = "press after the end of the recording";
    play_frame(loaded, 7);
    expect_key(.A, 0, false, false);
    check(loaded.count == 2, "% events for a press and a release", loaded.count);
    m.close_window();
    array_free(loaded);
    array_free(events);
}

check_closing :: () {
    open_window_without_pointer();
    start_recording();
    queue_key(usage_of(.A), true);
    poll_snapshot();
    queue_window_event(SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED, fixture_id);
    poll_snapshot();
    m.close_window();
    expect_refused_start("a closed window");
    open_window_without_pointer();
    queue_key(usage_of(.B), true);
    poll_snapshot();
    label = "a window opened after the recording";
    look();
    expect_key(.A, 0, false, false);
    check(!seen.closing, "the old close request is gone");

    events := stop_recording();
    expect_kinds("recording of a closed window", events, .KEY_DOWN, .CLOSE_REQUESTED);
    check(events[0].frame == 0 && events[1].frame == 1, "frames of a closed window");
    array_free(events);
    start_recording();
    taken := stop_recording();
    expect_kinds("a start while B is held", taken, .KEY_DOWN);
    array_free(taken);
    m.close_window();

    open_window_without_pointer();
    m.set_exit_key(.Q);
    start_recording();
    queue_key(usage_of(.Q), true);
    poll_snapshot();
    exit_events := stop_recording();
    reopen();
    play_frame(exit_events, 0);
    check(!seen.closing, "a played key closes nothing without an exit key");
    reopen();
    m.set_exit_key(.Q);
    play_frame(exit_events, 0);
    check(seen.closing, "a played exit key closes the window");
    array_free(exit_events);
    m.close_window();
}

INFINITY: float32 : 0h7f800000;
NOT_A_NUMBER: float32 : 0h7fc00000;

REFUSED :: m.AutomationEvent.[
    .{},
    .{type = xx 27},
    .{type = xx 0xffffffff},
    .{type = .KEY_DOWN},
    .{type = .KEY_DOWN, code = 512},
    .{type = .KEY_UP, code = 0xffffffff},
    .{type = .KEY_REPEATED, code = 512},
    .{type = .CHARACTER, code = 0x110000},
    .{type = .MOUSE_BUTTON_UP, code = 7},
    .{type = .MOUSE_BUTTON_DOWN, code = 2, x = INFINITY},
    .{type = .POINTER_MOVED, x = NOT_A_NUMBER},
    .{type = .POINTER_MOVED, y = INFINITY},
    .{type = .POINTER_MOVED, x = 1, y = 1, motion_x = NOT_A_NUMBER},
    .{type = .POINTER_MOVED, x = 1, y = 1, motion_y = -INFINITY},
    .{type = .WHEEL_MOVED, x = 1, y = INFINITY},
    .{type = .GAMEPAD_CONNECTED, source = 8},
    .{type = .GAMEPAD_DISCONNECTED, source = 0xffffffff},
    .{type = .GAMEPAD_BUTTON_DOWN, source = 2},
    .{type = .GAMEPAD_BUTTON_DOWN, source = 2, code = 18},
    .{type = .GAMEPAD_BUTTON_UP, source = 8, code = 1},
    .{type = .GAMEPAD_BUTTON_DOWN, source = 3, code = 1},
    .{type = .GAMEPAD_AXIS_MOVED, source = 3, x = 1},
    .{type = .GAMEPAD_AXIS_MOVED, source = 2, code = 6, x = 1},
    .{type = .GAMEPAD_AXIS_MOVED, source = 2, x = 1.5},
    .{type = .GAMEPAD_AXIS_MOVED, source = 2, x = NOT_A_NUMBER},
    .{type = .GAMEPAD_AXIS_MOVED, source = 2, code = 4, x = -1.5},
    .{type = .TOUCH_LANDED, x = 1, y = 1},
    .{type = .TOUCH_LANDED, source = 0x80000000, x = 1, y = 1},
    .{type = .TOUCH_LANDED, source = 2, x = INFINITY, y = 1},
    .{type = .TOUCH_MOVED, source = 1, x = 1, y = NOT_A_NUMBER},
    .{type = .TOUCH_CANCELED},
    .{type = .WINDOW_RESIZE, y = 100},
    .{type = .WINDOW_RESIZE, x = 100},
    .{type = .WINDOW_RESIZE, x = -100, y = 100},
    .{type = .WINDOW_RESIZE, x = 100.5, y = 100},
    .{type = .WINDOW_RESIZE, x = 100, y = 65536},
    .{type = .WINDOW_RESIZE, x = INFINITY, y = 100},
    .{type = .WINDOW_RESIZE, x = 100, y = NOT_A_NUMBER},
    .{type = .FOCUS_LOST, seconds = INFINITY},
    .{type = .CLOSE_REQUESTED, seconds = NOT_A_NUMBER},
    .{type = .KEY_DOWN, code = xx m.KeyboardKey.A, seconds = 1.1e9},
];

expect_no_change :: (what: string, event: m.AutomationEvent, refused: bool) {
    label = what;
    look();
    before := seen;
    ok, error := m.play_automation_event(event);
    check(ok != refused && (error.count > 0) == refused, "%: playing % returned % with '%'", what, event, ok, error);
    look();
    expect_same("unchanged", seen, before);
}

check_refused_events :: () {
    open_window_without_pointer();
    poll_snapshot();
    play(.{type = .KEY_DOWN, code = xx m.KeyboardKey.W});
    play(.{type = .MOUSE_BUTTON_DOWN, code = xx m.MouseButton.RIGHT, x = 5, y = 6});
    play(.{type = .GAMEPAD_CONNECTED, source = 2});
    play(.{type = .GAMEPAD_BUTTON_DOWN, source = 2, code = 1});
    play(.{type = .TOUCH_LANDED, source = 1, x = 7, y = 8});
    look();
    for REFUSED expect_no_change(tprint("refused event %", it_index), it, refused = true);

    for m.AutomationEventType.[.TOUCH_MOVED, .TOUCH_LIFTED, .TOUCH_CANCELED] {
        expect_no_change("a finger that is not down", .{type = it, source = 5, x = 1, y = 1}, refused = false);
    }
    expect_no_change("an empty slot disconnects", .{type = .GAMEPAD_DISCONNECTED, source = 5}, refused = false);
    expect_no_change("a repeat of a key that is up", .{type = .KEY_REPEATED, code = xx m.KeyboardKey.A}, refused = false);

    start_recording();
    expect_no_change("playing during a recording", .{type = .KEY_DOWN, code = xx m.KeyboardKey.A}, refused = true);
    events := stop_recording();
    for events check(it.code != cast(u32) m.KeyboardKey.A || it.type != .KEY_DOWN, "a refused event was recorded");
    array_free(events);

    if host_events {
        check(sdl_events.begin_poll(), "open a host poll");
        expect_no_change("playing during a host poll", .{type = .KEY_DOWN, code = xx m.KeyboardKey.A}, refused = true);
        expect_refused_start("an open host poll");
        check(sdl_events.end_poll(), "end the host poll");
        play(.{type = .KEY_DOWN, code = xx m.KeyboardKey.A});
    }
    m.close_window();
    label = "a closed window";
    ok, error := m.play_automation_event(.{type = .KEY_DOWN, code = xx m.KeyboardKey.A});
    check(!ok && error, "a closed window must refuse events");
}

expect_pad :: (slot: s64, name: string, axes: s64) {
    check(m.is_gamepad_available(slot) == (name != ""), "%: slot % connected", label, slot);
    check(m.get_gamepad_name(slot) == name, "%: slot % holds '%', expected '%'", label, slot, m.get_gamepad_name(slot), name);
    check(m.get_gamepad_axis_count(slot) == axes, "%: slot % has % axes", label, slot, m.get_gamepad_axis_count(slot));
}

check_played_gamepads :: () {
    PLAYED :: "Played gamepad";
    open_window_without_pointer();
    label = "played gamepad";
    poll_snapshot();
    play(.{type = .GAMEPAD_CONNECTED});
    play(.{type = .GAMEPAD_AXIS_MOVED, code = xx m.GamepadAxis.LEFT_TRIGGER, x = 1});
    look();
    expect_pad(0, PLAYED, 6);
    expect_axis(0, .LEFT_TRIGGER, 1);
    expect_pad_button(0, .LEFT_TRIGGER_2, 0, false, false);
    for float32.[-1, -0.5, 0, 1] {
        play(.{type = .GAMEPAD_AXIS_MOVED, code = xx m.GamepadAxis.RIGHT_TRIGGER, x = it});
        look();
        expect_axis(0, .RIGHT_TRIGGER, it);
    }
    ok, error := m.set_gamepad_vibration(0, 1, 1, 1);
    check(!ok && error, "a played gamepad cannot vibrate");
    ok, error = m.set_gamepad_vibration(0, 0, 0, 1);
    check(ok && !error, "stopping a played gamepad: %", error);

    label = "real pad beside a played one";
    vibration: Vibration;
    pad := plug_in("Real pad", *vibration, axes = 2);
    poll_snapshot();
    expect_pad(0, PLAYED, 6);
    expect_pad(1, "Real pad", 2);

    label = "played gamepad over a real pad";
    set_button(pad, A, true);
    set_axis(pad, STICK_X, MOST);
    poll_snapshot();
    play(.{type = .GAMEPAD_CONNECTED, source = 1});
    play(.{type = .GAMEPAD_BUTTON_DOWN, source = 1, code = xx m.GamepadButton.MIDDLE});
    look();
    expect_pad(1, "Real pad", 2);
    expect_pad_button(1, .RIGHT_FACE_DOWN, 1, false, true);
    expect_pad_button(1, .MIDDLE, 1, true, false);
    expect_axis(1, .LEFT_X, 0);
    ok, error = m.set_gamepad_vibration(1, 1, 0, 1);
    check(ok && vibration.low == 65535, "the virtual pad still vibrates: %", error);

    label = "played disconnection over a real pad";
    play(.{type = .GAMEPAD_DISCONNECTED, source = 1});
    look();
    expect_pad(1, "Real pad", 2);
    expect_pad_button(1, .MIDDLE, 1, false, true);

    label = "real pad unplugged under a played one";
    play(.{type = .GAMEPAD_CONNECTED, source = 1});
    start_recording();
    unplug(*pad);
    poll_snapshot();
    events := stop_recording();
    expect_pad(1, PLAYED, 6);
    connected := false;
    for events if it.source == 1 connected = it.type == .GAMEPAD_CONNECTED;
    check(connected, "%: the recording ends without slot 1", label);
    array_free(events);
    play(.{type = .GAMEPAD_DISCONNECTED, source = 1});
    expect_pad(1, "", 0);
    ok, error = m.play_automation_event(.{type = .GAMEPAD_BUTTON_DOWN, source = 1, code = 1});
    check(!ok && error, "%: a button in an empty slot", label);

    label = "played gamepad after reopening";
    reopen();
    expect_pad(0, "", 0);
    m.close_window();
}

tap_events :: (frame: s64, seconds: float64) -> [2] m.AutomationEvent {
    return .[.{type = .TOUCH_LANDED, frame = frame, seconds = seconds, source = 1, x = 100, y = 120},
             .{type = .TOUCH_LIFTED, frame = frame + 1, seconds = seconds + 0.05, source = 1, x = 100, y = 120}];
}

play_tap :: (what: string, frame: s64, seconds: float64, expected: m.Gesture) {
    label = what;
    tap := tap_events(frame, seconds);
    play_frame(tap, frame);
    expect_gesture(expected);
    play_frame(tap, frame + 1);
    expect_gesture(.NONE);
}

check_several_playbacks :: () {
    open_window_without_pointer();
    play_tap("first playback", 0, 0, .TAP);
    play_tap("a quick second tap", 2, 0.1, .DOUBLETAP);
    play_tap("another tap", 4, 5, .TAP);
    play_tap("the same recording again", 0, 0, .TAP);
    play_tap("a recording shorter than a second again", 0, 0, .TAP);
    play_tap("a tap late in a recording", 2, 5, .TAP);
    play_tap("a second recording that goes on with the frame numbers", 4, 0, .TAP);

    label = "a finger after a playback";
    queue_finger(SDL.SDL_EVENT_FINGER_DOWN, 1, SDL.SDL_GetTicksNS() - time_origin_ns, 100, 120, SCREEN, fixture_id);
    poll_snapshot();
    look();
    expect_gesture(.TAP);
    live := seen.contacts[0].id;
    check(live > 1, "%: id %", label, live);

    label = "a played finger beside a live one";
    landing := tap_events(0, 0)[0];
    play(landing);
    look();
    check(seen.contact_count == 2 && seen.contacts[1].id > live, "%: contacts %", label, seen.contacts);
    older := seen.contacts[1].id;
    label = "the same finger lands twice";
    play(landing);
    look();
    check(seen.contact_count == 2 && seen.contacts[0].id == live && seen.contacts[1].id > older, "%: contacts %", label, seen.contacts);
    m.close_window();
}

check_absent_fingers :: () {
    for m.AutomationEventType.[.TOUCH_MOVED, .TOUCH_LIFTED, .TOUCH_CANCELED] {
        label = tprint("% of an absent finger between two taps", it);
        open_window_without_pointer();
        poll_snapshot();
        for tap_events(5, 10) play(it);
        play(.{type = it, source = 99, x = 1, y = 1});
        play(tap_events(7, 10.1)[0]);
        look();
        expect_gesture(.DOUBLETAP);
        m.close_window();
    }
}

check_marked_landings :: () {
    label = "a marked finger beside a pressed mouse button";
    open_window_without_pointer();
    poll_snapshot();
    play(.{type = .MOUSE_BUTTON_DOWN, code = xx m.MouseButton.LEFT, x = 100, y = 120});
    play(.{type = .TOUCH_LANDED, seconds = 0.01, source = 1, x = 250, y = 180, skips_gestures = true});
    start_recording();
    events := stop_recording();
    play(.{type = .TOUCH_MOVED, seconds = 0.4, source = 1, x = 260, y = 180});
    look();
    expect_gesture(.NONE);
    expect_contacts(.{1, 260, 180});

    label = "a recording that starts with a marked finger";
    reopen();
    poll_snapshot();
    for events play(it);
    look();
    expect_gesture(.NONE);
    expect_contacts(.{1, 250, 180});
    array_free(events);

    label = "a marked finger beside a gesture";
    reopen();
    poll_snapshot();
    play(.{type = .TOUCH_LANDED, source = 1, x = 100, y = 120});
    play(.{type = .TOUCH_LANDED, seconds = 0.01, source = 2, x = 250, y = 180, skips_gestures = true});
    play(.{type = .TOUCH_MOVED, seconds = 0.02, source = 2, x = 251, y = 180});
    look();
    expect_gesture(.NONE);
    expect_contacts(.{1, 100, 120}, .{2, 251, 180});
    m.close_window();
}

check_last_finger_id :: () {
    LAST :: 0x7fffffff;
    label = "fingers after the last id";
    open_window_without_pointer();
    poll_snapshot();
    play(.{type = .TOUCH_LANDED, source = 1, x = 10, y = 20});
    play(.{type = .TOUCH_LANDED, source = LAST, x = 30, y = 40});
    start_recording();
    land(1, 0, 50, 60);
    land(2, 0, 70, 80);
    poll_snapshot();
    events := stop_recording();
    look();
    check(seen.contact_count == 4 && seen.contacts[1].id == LAST, "%: contacts %", label, seen.contacts);
    for i: 0..3 {
        id := seen.contacts[i].id;
        check(id >= 1 && id <= LAST, "%: id %", label, id);
        for i+1..3 check(seen.contacts[it].id != id, "%: id % twice", label, id);
    }
    loaded := save_and_load(events);

    reopen();
    poll_snapshot();
    for loaded play(it);
    look();
    check(seen.contact_count == 4, "%: % contacts on playback", label, seen.contact_count);
    array_free(events);
    array_free(loaded);
    m.close_window();
}

check_uneven_clocks :: () {
    label = "events with uneven times";
    open_window_without_pointer();
    press := m.AutomationEvent.{type = .MOUSE_BUTTON_DOWN, frame = 3, seconds = 10, code = xx m.MouseButton.LEFT, x = 100, y = 120};
    motion := m.AutomationEvent.{type = .POINTER_MOVED, frame = 4, seconds = 9.995, x = 110, y = 120};
    poll_snapshot();
    play(press);
    play(.{type = .KEY_DOWN, code = xx m.KeyboardKey.A});
    SDL.SDL_Delay(LONG_PAUSE_MS);
    poll_snapshot();
    play(motion);
    look();
    expect_gesture(.HOLD);
    motion.seconds = 10.299;
    play(motion);
    play(.{type = .KEY_UP, code = xx m.KeyboardKey.A});
    motion.seconds = 10.2995;
    play(motion);
    look();
    expect_gesture(.HOLD);
    motion.seconds = 10.301;
    play(motion);
    look();
    expect_gesture(.DRAG);
    m.close_window();
}

counted_allocations: s64;

count_allocations :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, allocator_data: *void) -> *void {
    heap := context.default_allocator;
    result := heap.proc(mode, size, old_size, old_memory, heap.data);
    if mode == .ALLOCATE && result counted_allocations += 1;
    if mode == .RESIZE && !old_memory && result counted_allocations += 1;
    if mode == .FREE && old_memory counted_allocations -= 1;
    return result;
}

check_allocators :: () {
    open_window_without_pointer();
    {
        push_allocator(.{count_allocations, null});
        start_recording();
    }
    {
        push_allocator(temp);
        for 1..100 {
            tap_key(.A);
            poll_snapshot();
        }
    }
    overwrite_temporary_storage();
    check(counted_allocations == 1, "the recording uses % blocks of its allocator", counted_allocations);
    {
        push_allocator(.{count_allocations, null});
        events := stop_recording();
        check(events.count == 200, "% of 200 events", events.count);
        for events {
            down := it_index % 2 == 0;
            check(it.code == xx m.KeyboardKey.A && it.type == (ifx down then m.AutomationEventType.KEY_DOWN else .KEY_UP), "event % after a temporary reset is %", it_index, it);
            check(it.frame == it_index / 2, "event % has frame %", it_index, it.frame);
        }
        array_free(events);
    }
    check(counted_allocations == 0, "% blocks of the allocator remain", counted_allocations);

    {
        push_allocator(temp);
        poll_snapshot();
        play(.{type = .KEY_DOWN, code = xx m.KeyboardKey.A});
        play(.{type = .CHARACTER, code = 0x41});
        play(.{type = .TOUCH_LANDED, source = 1, x = 100, y = 120});
    }
    overwrite_temporary_storage();
    label = "played input outlives temporary storage";
    look();
    expect_key_presses(.A);
    expect_characters(0x41);
    expect_contacts(.{1, 100, 120});
    m.close_window();
}

session :: () {
    before := live_allocations();
    check_every_kind();
    check_gestures();
    check_hold_time();
    check_gestures_in_progress();
    check_held_input();
    check_start_and_stop();
    check_continued_list();
    check_unloading_another_list();
    check_unloading_the_chosen_list();
    check_press_after_the_end();
    check_closing();
    check_refused_events();
    check_played_gamepads();
    check_several_playbacks();
    check_absent_fingers();
    check_marked_landings();
    check_last_finger_id();
    check_uneven_clocks();
    check_allocators();
    left := live_allocations() - before;
    check(left == 0, "% allocations left", left);
}

main :: () {
    check(SDL.SDL_InitSubSystem(.GAMEPAD), "start gamepads");
    require_only_virtual_controllers();
    SDL.SDL_Quit();
    run_in_both_modes(session);
    print("PASS recording and playback, % and % frames\n", EVERYTHING.count, GESTURES.count);
}
