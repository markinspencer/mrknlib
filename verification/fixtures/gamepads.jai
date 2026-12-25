#import "Math";
#load "dummy_input.jai";

Position :: struct {
    index: s32;
    button: m.Gamepad_Button;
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

STICK_X :: 0;
LEFT_PULL :: 4;
RIGHT_PULL :: 5;
LEAST :: -32768;
MOST :: 32767;
JUST_BELOW_PRESS :: 3276;
JUST_ABOVE_PRESS :: 3277;

PATIENCE_MS :: 20000;

Vibration :: struct {
    low, high: u16;
    calls: s64;
}

Virtual_Pad :: struct {
    id: SDL.SDL_JoystickID;
    joystick: *SDL.SDL_Joystick;
}

Press :: struct {
    slot: s64;
    button: m.Gamepad_Button;
}

plugged: s64;

listed_controllers :: () -> s64 {
    count: s32;
    SDL.SDL_free(SDL.SDL_GetJoysticks(*count));
    return count;
}

require_only_virtual_controllers :: () {
    found := listed_controllers();
    if found == plugged return;
    print("SDL lists % controllers that this fixture did not create. Turn off its controller readers first.\n", found - plugged);
    exit(1);
}

plug_in :: (name: *u8, vibration: *Vibration = null, buttons: u16 = 15, axes: u16 = 6, is_gamepad := true) -> Virtual_Pad {
    require_only_virtual_controllers();

    desc: SDL.SDL_VirtualJoystickDesc;
    desc.version = size_of(SDL.SDL_VirtualJoystickDesc);
    if is_gamepad desc.type = xx SDL.SDL_JoystickType.GAMEPAD;
    desc.name = name;
    desc.nbuttons = buttons;
    desc.naxes = axes;
    if is_gamepad {
        desc.button_mask = (1 << cast(u32) buttons) - 1;
        desc.axis_mask = (1 << cast(u32) axes) - 1;
    }
    if vibration {
        desc.userdata = vibration;
        desc.Rumble = (userdata: *void, low: u16, high: u16) -> bool #c_call {
            vibration := cast(*Vibration) userdata;
            vibration.* = .{low, high, vibration.calls + 1};
            return true;
        };
    }
    id := SDL.SDL_AttachVirtualJoystick(*desc);
    check(id != 0, "attach a virtual controller: %", to_string(SDL.SDL_GetError()));
    plugged += 1;
    joystick := SDL.SDL_OpenJoystick(id);
    check(joystick != null, "open a virtual controller");
    pad := Virtual_Pad.{id, joystick};
    report_rest_position(pad);
    return pad;
}

report_rest_position :: (pad: Virtual_Pad) {
    set_axis(pad, STICK_X, 0);
}

unplug :: (pad: *Virtual_Pad) {
    check(SDL.SDL_DetachVirtualJoystick(pad.id), "detach a virtual controller");
    SDL.SDL_CloseJoystick(pad.joystick);
    pad.* = .{};
    plugged -= 1;
}

queue_removal :: (pad: Virtual_Pad) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_GAMEPAD_REMOVED;
    event.gdevice.which = pad.id;
    queue_event(event);
}

set_button :: (pad: Virtual_Pad, index: s32, down: bool) {
    check(SDL.SDL_SetJoystickVirtualButton(pad.joystick, index, down), "set virtual button %", index);
    SDL.SDL_UpdateJoysticks();
}

set_axis :: (pad: Virtual_Pad, axis: s32, raw: s64) {
    check(SDL.SDL_SetJoystickVirtualAxis(pad.joystick, axis, cast(s16) raw), "set virtual axis %", axis);
    SDL.SDL_UpdateJoysticks();
}

expect_button :: (label: string, slot: s64, button: m.Gamepad_Button, presses: u32, held: bool, released: bool) {
    state := m.gamepad_button_state(slot, button);
    check(state.press_count == presses && state.pressed == (presses > 0), "%: % in slot % has % presses", label, button, slot, state.press_count);
    check(state.held == held && state.released == released, "%: % in slot % held % released %", label, button, slot, state.held, state.released);
}

expect_only_button :: (label: string, slot: s64, button: m.Gamepad_Button, presses: u32, held: bool, released: bool) {
    for type_info(m.Gamepad_Button).values {
        other := cast(m.Gamepad_Button) it;
        if other == button expect_button(label, slot, other, presses, held, released);
        else expect_button(label, slot, other, 0, false, false);
    }
}

expect_presses :: (label: string, expected: .. Press) {
    for expected {
        slot, button, ok := m.next_pressed_gamepad_button();
        check(ok && slot == it.slot && button == it.button, "%: press % is % in slot % (%)", label, it_index, button, slot, ok);
    }
    slot, button, ok := m.next_pressed_gamepad_button();
    check(!ok && slot == 0 && button == .NONE, "%: extra press % in slot %", label, button, slot);
}

expect_axis :: (label: string, slot: s64, axis: m.Gamepad_Axis, expected: float32, tolerance: float32 = 0) {
    actual := m.gamepad_axis(slot, axis);
    check(abs(actual - expected) <= tolerance, "%: % in slot % is %, expected %", label, axis, slot, actual, expected);
}

expect_empty :: (label: string, slot: s64) {
    check(!m.gamepad_connected(slot), "%: slot % is connected", label, slot);
    check(m.gamepad_name(slot) == "", "%: slot % has a name", label, slot);
    check(m.gamepad_axis_count(slot) == 0, "%: slot % has axes", label, slot);
    for type_info(m.Gamepad_Axis).values expect_axis(label, slot, cast(m.Gamepad_Axis) it, 0);
    expect_only_button(label, slot, .NONE, 0, false, false);
}

expect_connected :: (label: string, slot: s64, name: string) {
    check(m.gamepad_connected(slot) && m.gamepad_name(slot) == name, "%: slot % holds '%', expected '%'", label, slot, m.gamepad_name(slot), name);
}

expect_vibration_error :: (label: string, slot: s64, left: float32, right: float32, seconds: float32) {
    ok, error := m.vibrate_gamepad(slot, left, right, seconds);
    check(!ok && error, "% must be refused", label);
}

check_closed :: () {
    expect_empty("closed window", 0);
    expect_presses("closed window");
    expect_vibration_error("vibration without a window", 0, 1, 1, 1);
    count, error := m.add_gamepad_mappings("");
    check(count == 0 && error, "mappings need a window");
}

check_buttons :: () {
    check(type_info(m.Gamepad_Button).values.count == 18, "18 button names");
    check(type_info(m.Gamepad_Axis).values.count == 6, "6 axis names");
    for slot: s64.[-1, 0, 7, 8, 1000000] expect_empty("nothing plugged in", slot);

    pad := plug_in("Full pad");
    expect_empty("before the poll", 0);
    poll_snapshot();
    expect_connected("full pad", 0, "Full pad");
    check(m.gamepad_axis_count(0) == 6, "full pad has % axes", m.gamepad_axis_count(0));
    expect_presses("a new pad has no presses");

    for FACE_AND_MIDDLE_BUTTONS {
        set_button(pad, it.index, true);
        poll_snapshot();
        expect_only_button("press", 0, it.button, 1, true, false);
        expect_presses("press", .{0, it.button});
        poll_snapshot();
        expect_only_button("hold", 0, it.button, 0, true, false);
        expect_presses("hold");

        set_button(pad, it.index, false);
        if it.index == GUIDE wait_for_release(it.button);
        else poll_snapshot();
        expect_only_button("release", 0, it.button, 0, false, true);
        poll_snapshot();
        expect_only_button("rest", 0, it.button, 0, false, false);
    }
    unknown := m.gamepad_button_state(0, cast(m.Gamepad_Button) 999);
    check(!unknown.pressed && !unknown.held && !unknown.released, "unknown button");
    unplug(*pad);
    poll_snapshot();
}

wait_for_release :: (button: m.Gamepad_Button) {
    deadline := SDL.SDL_GetTicks() + PATIENCE_MS;
    while m.gamepad_button_state(0, button).held {
        check(SDL.SDL_GetTicks() < deadline, "% was never released", button);
        poll_snapshot();
    }
}

check_axes :: () {
    pad := plug_in("Full pad");
    poll_snapshot();
    for axis: type_info(m.Gamepad_Axis).values expect_axis("rest", 0, cast(m.Gamepad_Axis) axis, 0);

    for axis: m.Gamepad_Axis.[.LEFT_X, .LEFT_Y, .RIGHT_X, .RIGHT_Y] {
        index := cast(s32) it_index;
        expect_raw_axis(pad, index, axis, LEAST, -1);
        expect_raw_axis(pad, index, axis, -16384, -0.5);
        expect_raw_axis(pad, index, axis, 1, 0.0000305185, 0.0000000001);
        expect_raw_axis(pad, index, axis, MOST, 1);
        expect_raw_axis(pad, index, axis, 0, 0);
    }
    for axis: m.Gamepad_Axis.[.LEFT_TRIGGER, .RIGHT_TRIGGER] {
        index := cast(s32) it_index + LEFT_PULL;
        expect_raw_axis(pad, index, axis, MOST, 1);
        expect_raw_axis(pad, index, axis, 0, 0.5, 0.0001);
        expect_raw_axis(pad, index, axis, LEAST, 0);
    }
    expect_axis("unknown axis", 0, cast(m.Gamepad_Axis) 999, 0);
    unplug(*pad);
    poll_snapshot();

    pad = plug_in("Two axis pad", axes = 2);
    poll_snapshot();
    check(m.gamepad_axis_count(0) == 2, "two axis pad has % axes", m.gamepad_axis_count(0));
    unplug(*pad);
    poll_snapshot();
}

expect_raw_axis :: (pad: Virtual_Pad, index: s32, axis: m.Gamepad_Axis, raw: s64, expected: float32, tolerance: float32 = 0) {
    set_axis(pad, index, raw);
    poll_snapshot();
    for type_info(m.Gamepad_Axis).values {
        if it == cast(s64) axis expect_axis(tprint("raw %", raw), 0, axis, expected, tolerance);
        else expect_axis(tprint("raw % on %", raw, axis), 0, cast(m.Gamepad_Axis) it, 0);
    }
}

check_trigger_buttons :: () {
    pad := plug_in("Full pad");
    poll_snapshot();
    for index: s32.[LEFT_PULL, RIGHT_PULL] {
        button := ifx index == LEFT_PULL then m.Gamepad_Button.LEFT_TRIGGER_2 else .RIGHT_TRIGGER_2;
        set_axis(pad, index, JUST_BELOW_PRESS);
        poll_snapshot();
        expect_only_button("below the press point", 0, button, 0, false, false);
        set_axis(pad, index, JUST_ABOVE_PRESS);
        poll_snapshot();
        expect_only_button("above the press point", 0, button, 1, true, false);
        expect_presses("trigger press", .{0, button});
        set_axis(pad, index, MOST);
        poll_snapshot();
        expect_only_button("full pull", 0, button, 0, true, false);
        set_axis(pad, index, JUST_BELOW_PRESS);
        set_axis(pad, index, MOST);
        set_axis(pad, index, LEAST);
        poll_snapshot();
        expect_only_button("let go, pull and let go", 0, button, 1, false, true);
        expect_presses("second trigger press", .{0, button});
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
    expect_presses("press order", .{1, .RIGHT_FACE_RIGHT}, .{0, .RIGHT_FACE_DOWN}, .{1, .LEFT_TRIGGER_2}, .{0, .RIGHT_FACE_DOWN});

    set_button(first, B, true);
    poll_snapshot();
    poll_snapshot();
    expect_presses("unread presses drop");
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
    check(!m.gamepad_connected(0), "unplugged pad is gone");
    expect_button("unplugged while held", 0, .RIGHT_FACE_DOWN, 0, false, true);
    expect_button("unplugged while pulled", 0, .RIGHT_TRIGGER_2, 0, false, true);
    expect_axis("unplugged", 0, .LEFT_X, 0);
    expect_axis("unplugged", 0, .RIGHT_TRIGGER, 0);
    expect_connected("other pad stays", 1, "Second pad");
    expect_button("other pad stays", 1, .RIGHT_FACE_RIGHT, 0, true, false);
    expect_axis("other pad stays", 1, .LEFT_X, -1);
    poll_snapshot();
    expect_empty("one poll after unplugging", 0);

    third := plug_in("Third pad");
    poll_snapshot();
    expect_connected("lowest free slot", 0, "Third pad");
    expect_connected("lowest free slot", 1, "Second pad");
    expect_only_button("third pad starts at rest", 0, .NONE, 0, false, false);
    set_button(third, B, true);
    set_axis(third, STICK_X, MOST);
    poll_snapshot();
    queue_removal(third);
    poll_snapshot();
    check(!m.gamepad_connected(0), "removal event alone");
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
    expect_presses("events that name no gamepad");
}

check_slot_limit :: () {
    pads: [9] Virtual_Pad;
    for *pads it.* = plug_in("One of many");
    poll_snapshot();
    for 0..7 check(m.gamepad_connected(it), "slot % is filled", it);
    expect_empty("ninth pad", 8);

    unplug(*pads[3]);
    poll_snapshot();
    check(!m.gamepad_connected(3), "slot 3 is free");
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
    expect_only_button("without focus", 0, .NONE, 0, false, false);
    expect_axis("letting go without focus", 0, .LEFT_TRIGGER, 0.95776, 0.0001);
    expect_presses("without focus");
    set_button(pad, A, false);
    set_button(pad, B, false);
    set_axis(pad, LEFT_PULL, LEAST);
    check(SDL.SDL_ShowWindow(fixture_window) && SDL.SDL_GetKeyboardFocus() == fixture_window, "regain focus");
    poll_snapshot();
    expect_only_button("focus regained", 0, .NONE, 0, false, false);
    set_button(pad, A, true);
    poll_snapshot();
    expect_only_button("press after regaining focus", 0, .RIGHT_FACE_DOWN, 1, true, false);
    unplug(*pad);
    poll_snapshot();
}

expect_vibration :: (vibration: *Vibration, left: float32, right: float32, seconds: float32, low: u16, high: u16) {
    ok, error := m.vibrate_gamepad(1, left, right, seconds);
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
    added, error := m.add_gamepad_mappings(text);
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
    check(m.gamepad_axis_count(0) == 1, "mapped pad has % axes", m.gamepad_axis_count(0));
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
        open := ifx host_events then m.open_window_for_host_events else m.open_window;
        ok, error := open("early pad", 400, 240);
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
    expect_presses("after closing");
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
