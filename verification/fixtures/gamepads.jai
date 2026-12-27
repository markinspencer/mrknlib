#import "Math";
#load "dummy_input.jai";
#load "virtual_gamepads.jai";

Position :: struct {
    index: s32;
    button: m.GamepadButton;
}

FACE_AND_MIDDLE_BUTTONS :: Position.[
    .{0, .RIGHT_FACE_DOWN}, .{1, .RIGHT_FACE_RIGHT}, .{2, .RIGHT_FACE_LEFT}, .{3, .RIGHT_FACE_UP},
    .{4, .MIDDLE_LEFT}, .{5, .MIDDLE}, .{6, .MIDDLE_RIGHT}, .{7, .LEFT_THUMB}, .{8, .RIGHT_THUMB},
    .{9, .LEFT_TRIGGER_1}, .{10, .RIGHT_TRIGGER_1},
    .{11, .LEFT_FACE_UP}, .{12, .LEFT_FACE_DOWN}, .{13, .LEFT_FACE_LEFT}, .{14, .LEFT_FACE_RIGHT},
];

A :: 0;
B :: 1;
GUIDE :: 5;
DPAD_UP :: 11;

JUST_BELOW_PRESS :: 3276;
JUST_ABOVE_PRESS :: 3277;

PATIENCE_MS :: 20000;

queue_removal :: (pad: Virtual_Pad) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_GAMEPAD_REMOVED;
    event.gdevice.which = pad.id;
    queue_event(event);
}

expect_button :: (label: string, slot: s64, button: m.GamepadButton, presses: u32, held: bool, released: bool) {
    state := m.gamepad_button_state(slot, button);
    check(state.press_count == presses && state.pressed == (presses > 0), "%: % in slot % has % presses", label, button, slot, state.press_count);
    check(state.held == held && state.released == released, "%: % in slot % held % released %", label, button, slot, state.held, state.released);
    check(m.is_gamepad_button_pressed(slot, button) == (presses > 0), "%: % in slot % pressed", label, button, slot);
    check(m.is_gamepad_button_down(slot, button) == held, "%: % in slot % down", label, button, slot);
    check(m.is_gamepad_button_released(slot, button) == released, "%: % in slot % released", label, button, slot);
    check(m.is_gamepad_button_up(slot, button) == (m.is_gamepad_available(slot) && !held), "%: % in slot % up", label, button, slot);
}

expect_only_button :: (label: string, slot: s64, button: m.GamepadButton, presses: u32, held: bool, released: bool) {
    for type_info(m.GamepadButton).values {
        other := cast(m.GamepadButton) it;
        if other == button expect_button(label, slot, other, presses, held, released);
        else expect_button(label, slot, other, 0, false, false);
    }
}

expect_press :: (label: string, slot: s64, button: m.GamepadButton) {
    for 1..2 {
        found, pad := m.get_gamepad_button_pressed();
        check(found == button && pad == slot, "%: press of % in slot %, expected % in slot %", label, found, pad, button, slot);
    }
}

expect_no_press :: (label: string) {
    expect_press(label, 0, .UNKNOWN);
}

rest_position :: (axis: m.GamepadAxis) -> float32 {
    return ifx axis == .LEFT_TRIGGER || axis == .RIGHT_TRIGGER then -1 else 0;
}

expect_axis :: (label: string, slot: s64, axis: m.GamepadAxis, expected: float32, tolerance: float32 = 0) {
    actual := m.get_gamepad_axis_movement(slot, axis);
    check(abs(actual - expected) <= tolerance, "%: % in slot % is %, expected %", label, axis, slot, actual, expected);
}

expect_empty :: (label: string, slot: s64) {
    check(!m.is_gamepad_available(slot), "%: slot % is connected", label, slot);
    check(m.get_gamepad_name(slot) == "", "%: slot % has a name", label, slot);
    check(m.get_gamepad_axis_count(slot) == 0, "%: slot % has axes", label, slot);
    for type_info(m.GamepadAxis).values {
        axis := cast(m.GamepadAxis) it;
        expect_axis(label, slot, axis, rest_position(axis));
    }
    expect_only_button(label, slot, .UNKNOWN, 0, false, false);
}

expect_connected :: (label: string, slot: s64, name: string) {
    check(m.is_gamepad_available(slot) && m.get_gamepad_name(slot) == name, "%: slot % holds '%', expected '%'", label, slot, m.get_gamepad_name(slot), name);
}

expect_vibration_error :: (label: string, slot: s64, left: float32, right: float32, seconds: float32) {
    ok, error := m.set_gamepad_vibration(slot, left, right, seconds);
    check(!ok && error, "% must be refused", label);
}

check_closed :: () {
    expect_empty("closed window", 0);
    expect_no_press("closed window");
    expect_vibration_error("vibration without a window", 0, 1, 1, 1);
    count, error := m.set_gamepad_mappings("");
    check(count == 0 && error, "mappings need a window");
}

check_buttons :: () {
    check(type_info(m.GamepadButton).values.count == 18, "18 button names");
    check(type_info(m.GamepadAxis).values.count == 6, "6 axis names");
    for slot: s64.[-1, 0, 7, 8, 1000000] expect_empty("nothing plugged in", slot);

    pad := plug_in("Full pad");
    expect_empty("before the poll", 0);
    poll_snapshot();
    expect_connected("full pad", 0, "Full pad");
    check(m.get_gamepad_axis_count(0) == 6, "full pad has % axes", m.get_gamepad_axis_count(0));
    expect_no_press("a new pad has no presses");

    for FACE_AND_MIDDLE_BUTTONS {
        set_button(pad, it.index, true);
        poll_snapshot();
        expect_only_button("press", 0, it.button, 1, true, false);
        expect_press("press", 0, it.button);
        poll_snapshot();
        expect_only_button("hold", 0, it.button, 0, true, false);
        expect_no_press("hold");

        set_button(pad, it.index, false);
        if it.index == GUIDE wait_for_release(it.button);
        else poll_snapshot();
        expect_only_button("release", 0, it.button, 0, false, true);
        poll_snapshot();
        expect_only_button("rest", 0, it.button, 0, false, false);
    }
    unknown := m.gamepad_button_state(0, cast(m.GamepadButton) 999);
    check(!unknown.pressed && !unknown.held && !unknown.released, "unknown button");
    unplug(*pad);
    poll_snapshot();
}

wait_for_release :: (button: m.GamepadButton) {
    deadline := SDL.SDL_GetTicks() + PATIENCE_MS;
    while m.gamepad_button_state(0, button).held {
        check(SDL.SDL_GetTicks() < deadline, "% was never released", button);
        poll_snapshot();
    }
}

check_axes :: () {
    pad := plug_in("Full pad");
    poll_snapshot();
    for type_info(m.GamepadAxis).values {
        axis := cast(m.GamepadAxis) it;
        expect_axis("rest", 0, axis, rest_position(axis));
    }

    for axis: m.GamepadAxis.[.LEFT_X, .LEFT_Y, .RIGHT_X, .RIGHT_Y] {
        index := cast(s32) it_index;
        expect_raw_axis(pad, index, axis, LEAST, -1);
        expect_raw_axis(pad, index, axis, -16384, -0.5);
        expect_raw_axis(pad, index, axis, 1, 0.0000305185, 0.0000000001);
        expect_raw_axis(pad, index, axis, MOST, 1);
        expect_raw_axis(pad, index, axis, 0, 0);
    }
    for axis: m.GamepadAxis.[.LEFT_TRIGGER, .RIGHT_TRIGGER] {
        index := cast(s32) it_index + LEFT_PULL;
        expect_raw_axis(pad, index, axis, MOST, 1);
        expect_raw_axis(pad, index, axis, 0, 0, 0.0002);
        expect_raw_axis(pad, index, axis, LEAST, -1);
    }
    expect_axis("unknown axis", 0, cast(m.GamepadAxis) 999, 0);
    unplug(*pad);
    poll_snapshot();

    pad = plug_in("Two axis pad", axes = 2);
    poll_snapshot();
    check(m.get_gamepad_axis_count(0) == 2, "two axis pad has % axes", m.get_gamepad_axis_count(0));
    unplug(*pad);
    poll_snapshot();
}

expect_raw_axis :: (pad: Virtual_Pad, index: s32, axis: m.GamepadAxis, raw: s64, expected: float32, tolerance: float32 = 0) {
    set_axis(pad, index, raw);
    poll_snapshot();
    for type_info(m.GamepadAxis).values {
        other := cast(m.GamepadAxis) it;
        if other == axis expect_axis(tprint("raw %", raw), 0, axis, expected, tolerance);
        else expect_axis(tprint("raw % on %", raw, axis), 0, other, rest_position(other));
    }
}

check_trigger_buttons :: () {
    pad := plug_in("Full pad");
    poll_snapshot();
    for index: s32.[LEFT_PULL, RIGHT_PULL] {
        button := ifx index == LEFT_PULL then m.GamepadButton.LEFT_TRIGGER_2 else .RIGHT_TRIGGER_2;
        set_axis(pad, index, JUST_BELOW_PRESS);
        poll_snapshot();
        expect_only_button("below the press point", 0, button, 0, false, false);
        set_axis(pad, index, JUST_ABOVE_PRESS);
        poll_snapshot();
        expect_only_button("above the press point", 0, button, 1, true, false);
        expect_press("trigger press", 0, button);
        set_axis(pad, index, MOST);
        poll_snapshot();
        expect_only_button("full pull", 0, button, 0, true, false);
        set_axis(pad, index, JUST_BELOW_PRESS);
        set_axis(pad, index, MOST);
        set_axis(pad, index, LEAST);
        poll_snapshot();
        expect_only_button("let go, pull and let go", 0, button, 1, false, true);
        expect_press("second trigger press", 0, button);
    }
    unplug(*pad);
    poll_snapshot();
}

check_press_order :: () {
    first := plug_in("First pad");
    second := plug_in("Second pad");
    poll_snapshot();
    expect_connected("two pads", 0, "First pad");
    expect_connected("two pads", 1, "Second pad");

    set_button(second, B, true);
    set_button(first, A, true);
    set_axis(second, LEFT_PULL, MOST);
    set_button(first, A, false);
    set_button(first, A, true);
    set_axis(first, STICK_X, LEAST);
    poll_snapshot();
    expect_only_button("first pad", 0, .RIGHT_FACE_DOWN, 2, true, true);
    expect_button("second pad", 1, .RIGHT_FACE_RIGHT, 1, true, false);
    expect_button("second pad", 1, .RIGHT_FACE_DOWN, 0, false, false);
    expect_axis("first pad", 0, .LEFT_X, -1);
    expect_axis("second pad", 1, .LEFT_X, 0);
    expect_press("last of four presses", 0, .RIGHT_FACE_DOWN);

    set_button(first, B, true);
    poll_snapshot();
    poll_snapshot();
    expect_no_press("unread presses drop");
    unplug(*first);
    unplug(*second);
    poll_snapshot();
}

check_unplugging :: () {
    first := plug_in("First pad");
    second := plug_in("Second pad");
    poll_snapshot();
    set_button(first, A, true);
    set_axis(first, RIGHT_PULL, MOST);
    set_axis(first, STICK_X, MOST);
    set_button(second, B, true);
    set_axis(second, STICK_X, LEAST);
    poll_snapshot();
    unplug(*first);
    poll_snapshot();
    check(!m.is_gamepad_available(0), "unplugged pad is gone");
    expect_button("unplugged while held", 0, .RIGHT_FACE_DOWN, 0, false, true);
    expect_button("unplugged while pulled", 0, .RIGHT_TRIGGER_2, 0, false, true);
    expect_axis("unplugged", 0, .LEFT_X, 0);
    expect_axis("unplugged", 0, .RIGHT_TRIGGER, -1);
    expect_connected("other pad stays", 1, "Second pad");
    expect_button("other pad stays", 1, .RIGHT_FACE_RIGHT, 0, true, false);
    expect_axis("other pad stays", 1, .LEFT_X, -1);
    poll_snapshot();
    expect_empty("one poll after unplugging", 0);

    third := plug_in("Third pad");
    poll_snapshot();
    expect_connected("lowest free slot", 0, "Third pad");
    expect_connected("lowest free slot", 1, "Second pad");
    expect_only_button("third pad starts at rest", 0, .UNKNOWN, 0, false, false);
    set_button(third, B, true);
    set_axis(third, STICK_X, MOST);
    poll_snapshot();
    queue_removal(third);
    poll_snapshot();
    check(!m.is_gamepad_available(0), "removal event alone");
    expect_button("removal event alone", 0, .RIGHT_FACE_RIGHT, 0, false, true);
    expect_axis("removal event alone", 0, .LEFT_X, 0);
    unplug(*second);
    unplug(*third);
    poll_snapshot();
    poll_snapshot();
    expect_empty("all unplugged", 0);
    expect_empty("all unplugged", 1);
}

check_events_without_a_gamepad :: () {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_GAMEPAD_BUTTON_DOWN;
    queue_event(event);
    event = .{};
    event.type = SDL.SDL_EVENT_GAMEPAD_AXIS_MOTION;
    event.gaxis.value = 32767;
    queue_event(event);
    poll_snapshot();
    expect_empty("events that name no gamepad", 0);
    expect_no_press("events that name no gamepad");
}

check_slot_limit :: () {
    pads: [9] Virtual_Pad;
    for *pads it.* = plug_in("One of many");
    poll_snapshot();
    for 0..7 check(m.is_gamepad_available(it), "slot % is filled", it);
    expect_empty("ninth pad", 8);

    unplug(*pads[3]);
    poll_snapshot();
    check(!m.is_gamepad_available(3), "slot 3 is free");
    replacement := plug_in("Replacement");
    poll_snapshot();
    expect_connected("freed slot", 3, "Replacement");
    unplug(*replacement);
    for *pads if it.id unplug(it);
    poll_snapshot();
    for 0..7 expect_empty("every pad unplugged", it);
}

check_focus :: () {
    pad := plug_in("Full pad");
    poll_snapshot();
    set_button(pad, A, true);
    set_axis(pad, LEFT_PULL, MOST);
    poll_snapshot();
    check(SDL.SDL_HideWindow(fixture_window) && SDL.SDL_GetKeyboardFocus() == null, "drop focus");
    poll_snapshot();
    expect_button("focus lost", 0, .RIGHT_FACE_DOWN, 0, false, true);
    expect_button("focus lost", 0, .LEFT_TRIGGER_2, 0, false, true);
    set_button(pad, B, true);
    set_axis(pad, LEFT_PULL, 30000);
    poll_snapshot();
    expect_only_button("without focus", 0, .UNKNOWN, 0, false, false);
    expect_axis("letting go without focus", 0, .LEFT_TRIGGER, 0.91552, 0.0002);
    expect_no_press("without focus");
    set_button(pad, A, false);
    set_button(pad, B, false);
    set_axis(pad, LEFT_PULL, LEAST);
    check(SDL.SDL_ShowWindow(fixture_window) && SDL.SDL_GetKeyboardFocus() == fixture_window, "regain focus");
    poll_snapshot();
    expect_only_button("focus regained", 0, .UNKNOWN, 0, false, false);
    set_button(pad, A, true);
    poll_snapshot();
    expect_only_button("press after regaining focus", 0, .RIGHT_FACE_DOWN, 1, true, false);
    unplug(*pad);
    poll_snapshot();
}

expect_vibration :: (vibration: *Vibration, left: float32, right: float32, seconds: float32, low: u16, high: u16) {
    ok, error := m.set_gamepad_vibration(1, left, right, seconds);
    check(ok && !error, "vibrate (%, %) for % s: %", left, right, seconds, error);
    check(vibration.low == low && vibration.high == high, "vibrate (%, %) for % s sent (%, %)", left, right, seconds, vibration.low, vibration.high);
}

check_vibration :: () {
    still, moving: Vibration;
    other := plug_in("Still pad", *still);
    pad := plug_in("Vibrating pad", *moving);
    silent := plug_in("Pad without motors");
    poll_snapshot();
    expect_vibration(*moving, 0.25, 1, 60, 16383, 65535);
    expect_vibration(*moving, 1, 0.5, 60, 65535, 32767);
    expect_vibration(*moving, 0, 0, 60, 0, 0);
    expect_vibration(*moving, 3, 0, 1000000, 65535, 0);
    expect_vibration(*moving, 1, 1, 0, 0, 0);
    expect_vibration(*moving, 1, 1, 60, 65535, 65535);

    calls := moving.calls;
    for bad: float32.[-0.1, FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        expect_vibration_error("a bad left strength", 1, bad, 1, 1);
        expect_vibration_error("a bad right strength", 1, 1, bad, 1);
        expect_vibration_error("a bad duration", 1, 1, 1, bad);
    }
    check(moving.calls == calls, "refused vibration reached the pad");
    expect_vibration_error("a pad without motors", 2, 1, 1, 1);
    for slot: s64.[-1, 3, 8] expect_vibration_error("an empty slot", slot, 1, 1, 1);

    start := SDL.SDL_GetTicks();
    expect_vibration(*moving, 0.5, 0.5, 0.25, 32767, 32767);
    while moving.low || moving.high {
        check(SDL.SDL_GetTicks() < start + PATIENCE_MS, "vibration never stopped");
        poll_snapshot();
        SDL.SDL_Delay(1);
    }
    waited := SDL.SDL_GetTicks() - start;
    check(waited >= 250, "0.25 s of vibration stopped after % ms", waited);
    check(still.calls == 0, "the wrong pad vibrated");
    unplug(*other);
    unplug(*pad);
    unplug(*silent);
    poll_snapshot();
}

gamepad_id :: (pad: Virtual_Pad) -> string {
    buffer: [33] u8;
    SDL.SDL_GUIDToString(SDL.SDL_GetJoystickGUIDForID(pad.id), buffer.data, buffer.count);
    return copy_string(to_string(buffer.data),, temp);
}

expect_mappings :: (label: string, text: string, count: s64, error_line: string = "") {
    added, error := m.set_gamepad_mappings(text);
    check(added == count, "%: % mappings, expected % (%)", label, added, count, error);
    if error_line check(begins_with(error, error_line), "%: error '%', expected one for '%'", label, error, error_line);
    else check(!error, "%: %", label, error);
}

check_mappings :: () {
    pad := plug_in("Plain joystick", is_gamepad = false, buttons = 4, axes = 2);
    poll_snapshot();
    expect_empty("no mapping", 0);
    id := gamepad_id(pad);

    expect_mappings("empty text", "", 0);
    expect_mappings("comments", "# comment\n\n   \r\n", 0);
    expect_mappings("other platform", tprint("%,Elsewhere,a:b0,platform:Linux,\n", id), 0);
    expect_mappings("no commas", "nonsense", 0, "Line 1 ");
    expect_mappings("bad id", "# comment\nxyz,Bad id,a:b0,platform:Windows,", 0, "Line 2 ");
    expect_mappings("no name", tprint("%,", id), 0, "Line 1 ");
    expect_mappings("null byte", "ab\0", 0, "Gamepad mappings");
    poll_snapshot();
    expect_empty("no usable mapping", 0);

    text := tprint("# pads\r\n03000000aaaa0000bbbb000000000000,Another pad,a:b0,platform:Windows,\r\nbroken\r\n%,Mapped pad,a:b1,leftx:a1,\r\n", id);
    expect_mappings("two good lines and a bad one", text, 2, "Line 3 ");
    poll_snapshot();
    expect_connected("mapped while plugged in", 0, "Mapped pad");
    check(m.get_gamepad_axis_count(0) == 1, "mapped pad has % axes", m.get_gamepad_axis_count(0));
    set_button(pad, B, true);
    set_axis(pad, 1, MOST);
    poll_snapshot();
    expect_only_button("mapped button", 0, .RIGHT_FACE_DOWN, 1, true, false);
    expect_axis("mapped axis", 0, .LEFT_X, 1);

    expect_mappings("replacement", tprint("%,Remapped pad,y:b1,b:b0,platform:Windows,", id), 1);
    poll_snapshot();
    expect_connected("remapped", 0, "Remapped pad");
    expect_only_button("remapped while held", 0, .RIGHT_FACE_DOWN, 0, false, true);
    expect_axis("remapped", 0, .LEFT_X, 0);
    set_button(pad, B, false);
    set_button(pad, A, true);
    poll_snapshot();
    expect_only_button("remapped button", 0, .RIGHT_FACE_RIGHT, 1, true, false);
    unplug(*pad);
    poll_snapshot();
}

check_pad_present_at_open :: () {
    subsystems := SDL.SDL_WasInit(0);
    check(SDL.SDL_InitSubSystem(.GAMEPAD), "start gamepads before the window");
    pad := plug_in("Early pad");
    for events_waiting: bool.[true, false] {
        if !events_waiting {
            SDL.SDL_PumpEvents();
            SDL.SDL_FlushEvents(SDL.SDL_EVENT_GAMEPAD_AXIS_MOTION, SDL.SDL_EVENT_GAMEPAD_REMAPPED);
        }
        before_open := SDL.SDL_WasInit(0);
        set_axis(pad, STICK_X, MOST);
        m.set_config_flags(.WINDOW_RESIZABLE);
        open := ifx host_events then m.init_window_for_host_events else m.init_window;
        ok, error := open(400, 240, "early pad");
        check(ok, "open window: %", error);
        expect_connected("before the first poll", 0, "Early pad");
        expect_axis("stick already pushed", 0, .LEFT_X, 1);
        poll_snapshot();
        expect_connected("after the first poll", 0, "Early pad");
        expect_empty("one pad fills one slot", 1);
        set_button(pad, DPAD_UP, true);
        poll_snapshot();
        expect_only_button("early pad", 0, .LEFT_FACE_UP, 1, true, false);

        m.close_window();
        expect_empty("closed", 0);
        check(SDL.SDL_GetGamepadFromID(pad.id) == null, "closing the window closes the gamepad");
        check(SDL.SDL_WasInit(0) == before_open, "closing the window keeps the caller's subsystems");
        set_button(pad, DPAD_UP, false);
    }
    unplug(*pad);
    SDL.SDL_QuitSubSystem(.GAMEPAD);
    check(SDL.SDL_WasInit(0) == subsystems, "gamepad support ends with its last user");
}

check_close_while_plugged_in :: () {
    subsystems := SDL.SDL_WasInit(0);
    open_fixture_window();
    pad := plug_in("Left plugged in");
    poll_snapshot();
    set_button(pad, A, true);
    poll_snapshot();
    expect_button("before closing", 0, .RIGHT_FACE_DOWN, 1, true, false);
    m.close_window();
    plugged = 0;
    expect_empty("after closing", 0);
    expect_no_press("after closing");
    check(SDL.SDL_WasInit(0) == subsystems, "closing the window leaves no subsystem running");

    open_fixture_window();
    expect_empty("reopened", 0);
    m.close_window();
}

session :: () {
    before := live_allocations();
    check_closed();
    open_fixture_window();
    check_buttons();
    check_axes();
    check_trigger_buttons();
    check_press_order();
    check_unplugging();
    check_events_without_a_gamepad();
    check_slot_limit();
    check_focus();
    check_vibration();
    check_mappings();
    m.close_window();
    check_pad_present_at_open();
    check_close_while_plugged_in();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
    check_closed();
}

main :: () {
    check(SDL.SDL_InitSubSystem(.GAMEPAD), "start gamepads");
    require_only_virtual_controllers();
    SDL.SDL_Quit();
    run_in_both_modes(session);
    print("PASS gamepads, % buttons and 2 triggers\n", FACE_AND_MIDDLE_BUTTONS.count);
}

#import "String";
