#load "dummy_input.jai";

Usage :: struct {
    key: m.Key;
    scancode: u32;
}

KEYBOARD_USAGES :: Usage.[
    .{.A, 4}, .{.B, 5}, .{.C, 6}, .{.D, 7}, .{.E, 8}, .{.F, 9}, .{.G, 10}, .{.H, 11}, .{.I, 12},
    .{.J, 13}, .{.K, 14}, .{.L, 15}, .{.M, 16}, .{.N, 17}, .{.O, 18}, .{.P, 19}, .{.Q, 20}, .{.R, 21},
    .{.S, 22}, .{.T, 23}, .{.U, 24}, .{.V, 25}, .{.W, 26}, .{.X, 27}, .{.Y, 28}, .{.Z, 29},
    .{._1, 30}, .{._2, 31}, .{._3, 32}, .{._4, 33}, .{._5, 34}, .{._6, 35}, .{._7, 36}, .{._8, 37}, .{._9, 38}, .{._0, 39},
    .{.ENTER, 40}, .{.ESCAPE, 41}, .{.BACKSPACE, 42}, .{.TAB, 43}, .{.SPACE, 44},
    .{.MINUS, 45}, .{.EQUAL, 46}, .{.LEFT_BRACKET, 47}, .{.RIGHT_BRACKET, 48}, .{.BACKSLASH, 49},
    .{.SEMICOLON, 51}, .{.APOSTROPHE, 52}, .{.GRAVE, 53}, .{.COMMA, 54}, .{.PERIOD, 55}, .{.SLASH, 56}, .{.CAPS_LOCK, 57},
    .{.F1, 58}, .{.F2, 59}, .{.F3, 60}, .{.F4, 61}, .{.F5, 62}, .{.F6, 63},
    .{.F7, 64}, .{.F8, 65}, .{.F9, 66}, .{.F10, 67}, .{.F11, 68}, .{.F12, 69},
    .{.PRINT_SCREEN, 70}, .{.SCROLL_LOCK, 71}, .{.PAUSE, 72},
    .{.INSERT, 73}, .{.HOME, 74}, .{.PAGE_UP, 75}, .{.DELETE, 76}, .{.END, 77}, .{.PAGE_DOWN, 78},
    .{.RIGHT, 79}, .{.LEFT, 80}, .{.DOWN, 81}, .{.UP, 82},
    .{.NUM_LOCK, 83}, .{.KP_DIVIDE, 84}, .{.KP_MULTIPLY, 85}, .{.KP_SUBTRACT, 86}, .{.KP_ADD, 87}, .{.KP_ENTER, 88},
    .{.KP_1, 89}, .{.KP_2, 90}, .{.KP_3, 91}, .{.KP_4, 92}, .{.KP_5, 93}, .{.KP_6, 94}, .{.KP_7, 95}, .{.KP_8, 96}, .{.KP_9, 97},
    .{.KP_0, 98}, .{.KP_DECIMAL, 99}, .{.KB_MENU, 101}, .{.KP_EQUAL, 103}, .{.VOLUME_UP, 128}, .{.VOLUME_DOWN, 129},
    .{.LEFT_CTRL, 224}, .{.LEFT_SHIFT, 225}, .{.LEFT_ALT, 226}, .{.LEFT_GUI, 227},
    .{.RIGHT_CTRL, 228}, .{.RIGHT_SHIFT, 229}, .{.RIGHT_ALT, 230}, .{.RIGHT_GUI, 231},
    .{.BACK, 282},
];

A :: 4;
B :: 5;
Q :: 20;
ESCAPE :: 41;

queue_text :: (text: *u8, id: SDL.SDL_WindowID = fixture_id) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_TEXT_INPUT;
    event.text.windowID = id;
    event.text.text = text;
    queue_event(event);
}

expect_state :: (label: string, key: m.Key, presses: u32, held: bool, released: bool, repeats: u32 = 0) {
    state := m.key_state(key);
    check(state.press_count == presses && state.pressed == (presses > 0), "%: % presses", label, state.press_count);
    check(state.held == held && state.released == released, "%: held % released %", label, state.held, state.released);
    count := m.key_repeat_count(key);
    check(count == repeats, "%: % repeats", label, count);
}

expect_keys :: (label: string, expected: .. m.Key) {
    for expected {
        key, ok := m.next_pressed_key();
        check(ok && key == it, "%: key % is % (%), expected %", label, it_index, key, ok, it);
    }
    key, ok := m.next_pressed_key();
    check(!ok && key == .NONE, "%: extra key %", label, key);
}

expect_characters :: (label: string, expected: .. u32) {
    for expected {
        code, ok := m.next_character();
        check(ok && code == it, "%: character % is % (%), expected %", label, it_index, code, ok, it);
    }
    code, ok := m.next_character();
    check(!ok && code == 0, "%: extra character %", label, code);
}

check_closed :: () {
    expect_state("closed window", .A, 0, false, false);
    expect_keys("closed window");
    expect_characters("closed window");
    check(m.key_name(.A) == "", "closed window has no key names");
    ok, error := m.set_text_input(true);
    check(!ok && error, "text input needs a window");
    m.set_exit_key(.Q);
}

check_defaults :: () {
    check(!SDL.SDL_TextInputActive(fixture_window), "text input starts off");
    queue_text("x");
    queue_key(Q, true);
    queue_key(Q, false);
    queue_key(ESCAPE, true);
    queue_key(ESCAPE, false);
    poll_snapshot();
    expect_characters("text while input is off");
    expect_keys("default keys", .Q, .ESCAPE);
    check(!m.window_should_close(), "no exit key by default");
}

check_key_list :: () {
    for usage: KEYBOARD_USAGES {
        label := tprint("%", usage.key);
        queue_key(usage.scancode, true);
        poll_snapshot();
        expect_state(label, usage.key, 1, true, false);
        expect_keys(label, usage.key);
        queue_key(usage.scancode, false);
        poll_snapshot();
        expect_state(label, usage.key, 0, false, true);
        expect_keys(label);
    }
    queue_key(0, true);
    poll_snapshot();
    expect_state("unknown key", .NONE, 0, false, false);
    expect_keys("unknown key");
}

check_queue :: () {
    queue_key(A, true);
    queue_key(A, false);
    queue_key(B, true);
    queue_key(A, true);
    queue_key(A, false);
    poll_snapshot();
    expect_state("two taps", .A, 2, false, true);
    expect_state("one hold", .B, 1, true, false);
    expect_keys("press order", .A, .B, .A);

    for 1..3 queue_key(B, true, repeat = true);
    poll_snapshot();
    expect_state("three repeats", .B, 0, true, false, repeats = 3);
    expect_keys("repeats are not presses");
    poll_snapshot();
    expect_state("repeats clear", .B, 0, true, false);

    queue_window_event(SDL.SDL_EVENT_WINDOW_FOCUS_LOST, fixture_id);
    queue_key(B, true, repeat = true);
    poll_snapshot();
    expect_state("focus loss", .B, 0, false, true);
    expect_keys("focus loss");

    queue_key(A, true, id = fixture_id + 1);
    poll_snapshot();
    expect_state("other window", .A, 0, false, false);
    expect_keys("other window");

    for 1..20 for down: bool.[true, false] queue_key(cast(u32) it + 29, down);
    poll_snapshot();
    expect_keys("twenty presses", ._1, ._2, ._3, ._4, ._5, ._6, ._7, ._8, ._9, ._0,
        .ENTER, .ESCAPE, .BACKSPACE, .TAB, .SPACE, .MINUS, .EQUAL, .LEFT_BRACKET, .RIGHT_BRACKET, .BACKSLASH);

    for code: u32.[A, B] for down: bool.[true, false] queue_key(code, down);
    poll_snapshot();
    first, ok := m.next_pressed_key();
    check(ok && first == .A, "first of two");
    poll_snapshot();
    expect_keys("unread keys drop");
}

check_text :: () {
    ok, error := m.set_text_input(true);
    check(ok && SDL.SDL_TextInputActive(fixture_window), "text input on: %", error);
    queue_text("a\xC3\xA9\xE2\x82\xAC\xF0\x9F\x98\x80");
    queue_key(B, true);
    queue_key(B, false);
    queue_text("z");
    queue_text("other", id = fixture_id + 1);
    queue_text("w", id = 0);
    poll_snapshot();
    expect_characters("text order", 0x61, 0xe9, 0x20ac, 0x1f600, 0x7a, 0x77);
    expect_keys("text adds no keys", .B);

    queue_text("a\xFFb");
    poll_snapshot();
    expect_characters("malformed text", 0x61, 0xfffd, 0x62);

    queue_text("0123456789ABCDEFGHIJ");
    poll_snapshot();
    expect_characters("twenty characters", 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39,
        0x41, 0x42, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, 0x4a);

    queue_text("pq");
    poll_snapshot();
    first, found := m.next_character();
    check(found && first == #char "p", "first of two characters");
    poll_snapshot();
    expect_characters("unread characters drop");

    ok, error = m.set_text_input(false);
    check(ok && !SDL.SDL_TextInputActive(fixture_window), "text input off: %", error);
    queue_text("x");
    poll_snapshot();
    expect_characters("text after turning input off");
    m.set_text_input(true);
}

check_first_poll_under_temporary_allocator :: () {
    open_fixture_window();
    ok, error := m.set_text_input(true);
    check(ok, "text input on: %", error);
    reset_temporary_storage();
    queue_key(A, true);
    queue_key(A, false);
    queue_key(B, true);
    queue_text("hi");
    {
        push_allocator(temp);
        poll_snapshot();
    }
    overwrite_temporary_storage();
    expect_keys("keys outlive temporary storage", .A, .B);
    expect_characters("characters outlive temporary storage", 0x68, 0x69);
    m.close_window();
}

check_names :: () {
    check(m.key_name(.A) == "a", "A is named '%'", m.key_name(.A));
    check(m.key_name(.SEMICOLON) == ";", "semicolon is named '%'", m.key_name(.SEMICOLON));
    check(m.key_name(.SPACE) == "Space", "space is named '%'", m.key_name(.SPACE));
    check(m.key_name(.LEFT) == "Left", "left is named '%'", m.key_name(.LEFT));
    check(m.key_name(.NONE) == "", "no key is named '%'", m.key_name(.NONE));
}

check_exit_key :: () {
    m.set_exit_key(.Q);
    m.set_exit_key(.NONE);
    queue_key(Q, true);
    poll_snapshot();
    check(!m.window_should_close(), "NONE turns the exit key off");
    m.set_exit_key(.Q);
    queue_key(Q, true, repeat = true);
    queue_key(Q, false);
    queue_key(A, true);
    queue_key(Q, true, id = fixture_id + 1);
    poll_snapshot();
    check(!m.window_should_close(), "only a press of the exit key closes");
    queue_key(Q, true);
    queue_key(Q, false);
    poll_snapshot();
    check(m.window_should_close(), "exit key closes");
    poll_snapshot();
    check(m.window_should_close(), "close request stays");
}

session :: () {
    before := live_allocations();
    check_closed();
    open_fixture_window();
    check_defaults();
    check_key_list();
    check_queue();
    check_text();
    check_names();
    check_exit_key();
    m.close_window();
    check_first_poll_under_temporary_allocator();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
    check_closed();

    open_fixture_window();
    check_defaults();
    m.close_window();
}

main :: () {
    run_in_both_modes(session);
    print("PASS keyboard, % keys\n", KEYBOARD_USAGES.count);
}
