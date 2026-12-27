#load "dummy_input.jai";
#load "key_usages.jai";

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

expect_state :: (label: string, key: m.KeyboardKey, presses: u32, held: bool, released: bool, repeats := false) {
    state := m.key_state(key);
    check(state.press_count == presses && state.pressed == (presses > 0), "%: % presses", label, state.press_count);
    check(state.held == held && state.released == released, "%: held % released %", label, state.held, state.released);
    check(m.is_key_pressed(key) == (presses > 0) && m.is_key_down(key) == held && m.is_key_released(key) == released &&
          m.is_key_up(key) == !held, "%: queries", label);
    check(m.is_key_pressed_repeat(key) == repeats, "%: repeats", label);
}

expect_keys :: (label: string, expected: .. m.KeyboardKey) {
    for expected {
        key := m.get_key_pressed();
        ok := key != .NULL;
        check(ok && key == it, "%: key % is % (%), expected %", label, it_index, key, ok, it);
    }
    key := m.get_key_pressed();
    ok := key != .NULL;
    check(!ok && key == .NULL, "%: extra key %", label, key);
}

expect_characters :: (label: string, expected: .. u32) {
    for expected {
        code := m.get_char_pressed();
        ok := code != 0;
        check(ok && code == it, "%: character % is % (%), expected %", label, it_index, code, ok, it);
    }
    code := m.get_char_pressed();
    ok := code != 0;
    check(!ok && code == 0, "%: extra character %", label, code);
}

check_closed :: () {
    expect_state("closed window", .A, 0, false, false);
    expect_keys("closed window");
    expect_characters("closed window");
    check(m.get_key_name(.A) == "", "closed window has no key names");
    ok, error := m.set_text_input(true);
    check(!ok && error, "text input needs a window");
    m.set_exit_key(.Q);
}

check_defaults :: () {
    check(SDL.SDL_TextInputActive(fixture_window), "text input starts on");
    m.set_text_input(false);
    m.set_exit_key(.NULL);
    queue_text("x");
    queue_key(Q, true);
    queue_key(Q, false);
    queue_key(ESCAPE, true);
    queue_key(ESCAPE, false);
    poll_snapshot();
    expect_characters("text while input is off");
    expect_keys("default keys", .Q, .ESCAPE);
    check(!m.window_should_close(), "no exit key");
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
    expect_state("unknown key", .NULL, 0, false, false);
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
    expect_state("three repeats", .B, 0, true, false, repeats = true);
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
    expect_keys("twenty presses", .ONE, .TWO, .THREE, .FOUR, .FIVE, .SIX, .SEVEN, .EIGHT, .NINE, .ZERO,
        .ENTER, .ESCAPE, .BACKSPACE, .TAB, .SPACE, .MINUS, .EQUAL, .LEFT_BRACKET, .RIGHT_BRACKET, .BACKSLASH);

    for code: u32.[A, B] for down: bool.[true, false] queue_key(code, down);
    poll_snapshot();
    first := m.get_key_pressed();
    ok := first != .NULL;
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
    first := m.get_char_pressed();
    found := first != 0;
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
    check(m.get_key_name(.A) == "a", "A is named '%'", m.get_key_name(.A));
    check(m.get_key_name(.SEMICOLON) == ";", "semicolon is named '%'", m.get_key_name(.SEMICOLON));
    check(m.get_key_name(.SPACE) == "Space", "space is named '%'", m.get_key_name(.SPACE));
    check(m.get_key_name(.LEFT) == "Left", "left is named '%'", m.get_key_name(.LEFT));
    check(m.get_key_name(.NULL) == "", "no key is named '%'", m.get_key_name(.NULL));
}

check_exit_key :: () {
    m.set_exit_key(.Q);
    m.set_exit_key(.NULL);
    queue_key(Q, true);
    poll_snapshot();
    check(!m.window_should_close(), "NULL turns the exit key off");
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

check_default_exit_key :: () {
    open_fixture_window();
    queue_key(Q, true);
    poll_snapshot();
    check(!m.window_should_close(), "other keys leave the window open");
    queue_key(ESCAPE, true);
    poll_snapshot();
    check(m.window_should_close(), "Escape closes by default");
    m.close_window();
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
    check_default_exit_key();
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
