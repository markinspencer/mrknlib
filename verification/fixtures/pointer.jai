#load "dummy_input.jai";

queue_motion :: (x: float32, y: float32, dx: float32, dy: float32, id: SDL.SDL_WindowID = fixture_id) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_MOTION;
    event.motion.windowID = id;
    event.motion.x = x;
    event.motion.y = y;
    event.motion.xrel = dx;
    event.motion.yrel = dy;
    queue_event(event);
}

queue_wheel :: (x: float32, y: float32, flipped := false, id: SDL.SDL_WindowID = fixture_id) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_WHEEL;
    event.wheel.windowID = id;
    event.wheel.x = x;
    event.wheel.y = y;
    event.wheel.direction = ifx flipped then .FLIPPED else .NORMAL;
    queue_event(event);
}

queue_button :: (button: u8, down: bool, x: float32, y: float32) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_MOUSE_BUTTON_DOWN else SDL.SDL_EVENT_MOUSE_BUTTON_UP;
    event.button.windowID = fixture_id;
    event.button.button = button;
    event.button.down = down;
    event.button.x = x;
    event.button.y = y;
    queue_event(event);
}

expect_pair :: (label: string, x: float32, y: float32, expected_x: float32, expected_y: float32) {
    check(x == expected_x && y == expected_y, "%: (%, %), expected (%, %)", label, x, y, expected_x, expected_y);
}

expect_pointer :: (label: string, x: float32, y: float32, dx: float32, dy: float32) {
    position := m.get_mouse_position();
    actual_x, actual_y := position.x, position.y;
    expect_pair(tprint("% position", label), actual_x, actual_y, x, y);
    delta := m.get_mouse_delta();
    actual_x, actual_y = delta.x, delta.y;
    expect_pair(tprint("% delta", label), actual_x, actual_y, dx, dy);
}

expect_wheel :: (label: string, x: float32, y: float32, dominant: float32) {
    wheel_move := m.get_mouse_wheel_move_v();
    actual_x, actual_y := wheel_move.x, wheel_move.y;
    expect_pair(tprint("% wheel", label), actual_x, actual_y, x, y);
    actual := m.get_mouse_wheel_move();
    check(actual == dominant, "%: dominant wheel %, expected %", label, actual, dominant);
}

expect_cursor :: (label: string, hidden: bool, shown_by_system: bool, relative: bool) {
    check(m.is_cursor_hidden() == hidden, "%: is_cursor_hidden %", label, m.is_cursor_hidden());
    check(SDL.SDL_CursorVisible() == shown_by_system, "%: SDL cursor visibility", label);
    check(SDL.SDL_GetWindowRelativeMouseMode(fixture_window) == relative, "%: SDL relative mode", label);
}

show_cursor :: (visible: bool) {
    change := ifx visible then m.show_cursor else m.hide_cursor;
    ok, error := change();
    check(ok && !error, "set cursor visible %: %", visible, error);
}

lock_cursor :: (locked: bool) {
    change := ifx locked then m.disable_cursor else m.enable_cursor;
    ok, error := change();
    check(ok && !error, "set cursor locked %: %", locked, error);
}

check_closed :: () {
    transform_mouse(9, 9, 3, 3);
    m.set_mouse_position(7, 8);
    expect_pointer("closed window", 0, 0, 0, 0);
    expect_wheel("closed window", 0, 0, 0);
    check(!m.is_cursor_on_screen() && !m.is_cursor_hidden(), "closed window cursor state");
    ok, error := m.disable_cursor();
    check(!ok && error, "lock without a window");
    ok, error = m.hide_cursor();
    check(!ok && error, "hide without a window");
    ok, error = m.set_mouse_cursor(.DEFAULT);
    check(!ok && error, "shape without a window");
}

check_defaults :: () {
    expect_cursor("defaults", false, true, false);
    queue_motion(10, 20, 3, -2);
    poll_snapshot();
    expect_pointer("defaults", 10, 20, 3, -2);
}

check_buttons :: () {
    buttons := m.MouseButton.[.LEFT, .MIDDLE, .RIGHT, .SIDE, .EXTRA];
    for button: buttons {
        number := cast(u8) (it_index + 1);
        queue_button(number, true, 30, 40);
        poll_snapshot();
        for buttons {
            state := m.mouse_button_state(it);
            check(state.pressed == (it == button) && state.held == (it == button) && !state.released, "% while % is down", it, button);
            check(m.is_mouse_button_pressed(it) == (it == button) && m.is_mouse_button_down(it) == (it == button) &&
                  m.is_mouse_button_up(it) == (it != button) && !m.is_mouse_button_released(it), "queries of % while % is down", it, button);
        }
        expect_pointer("button position", 30, 40, 0, 0);
        poll_snapshot();
        check(!m.is_mouse_button_pressed(button) && m.is_mouse_button_down(button) && !m.is_mouse_button_up(button), "% kept down", button);
        queue_button(number, false, 30, 40);
        poll_snapshot();
        state := m.mouse_button_state(button);
        check(!state.held && !state.pressed && state.released, "% up", button);
        check(!m.is_mouse_button_pressed(button) && !m.is_mouse_button_down(button) &&
              m.is_mouse_button_up(button) && m.is_mouse_button_released(button), "queries of % after its release", button);
    }
}

check_motion :: () {
    queue_motion(13, 18, 3, -2);
    queue_motion(17, 23, 4, 5);
    queue_motion(90, 90, 50, 50, id = fixture_id + 1);
    poll_snapshot();
    expect_pointer("two motions", 17, 23, 7, 3);
    transform_mouse(-5, 7, 2, 0.5);
    expect_pointer("offset then scale", 24, 15, 7, 3);
    transform_mouse(100, 100);
    expect_pointer("offset only", 117, 123, 7, 3);
    transform_mouse(scale_x = 0, scale_y = 0);
    expect_pointer("zero scale", 0, 0, 7, 3);
    transform_mouse(3, -3, -1, -2);
    expect_pointer("negative scale", -20, -40, 7, 3);
    transform_mouse();
    expect_pointer("identity", 17, 23, 7, 3);
    poll_snapshot();
    expect_pointer("no motion", 17, 23, 0, 0);

    queue_motion(-2.75, 10.75, 0, 0);
    poll_snapshot();
    expect_pointer("fractions", -2.75, 10.75, 0, 0);
    check(m.get_mouse_x() == -2 && m.get_mouse_y() == 10, "whole coordinates round toward zero");
}

check_warp :: () {
    transform_mouse(1, 1, 2, 2);
    m.set_mouse_position(100, 50);
    expect_pointer("warp", 202, 102, 0, 0);
    poll_snapshot();
    expect_pointer("warp after its event", 202, 102, 0, 0);
    transform_mouse();
}

check_warp_past_32_bits :: () {
    m.set_mouse_position(0x1_0000_0008, -0x1_0000_0008);
    check(m.get_mouse_x() == 0x7fff_ffff && m.get_mouse_y() == -0x8000_0000, "a far pointer is at % %", m.get_mouse_x(), m.get_mouse_y());
    m.set_mouse_position(100, 50);
    poll_snapshot();
}

check_wheel :: () {
    queue_wheel(2, 1);
    queue_wheel(-0.5, -4);
    queue_wheel(80, 80, id = fixture_id + 1);
    poll_snapshot();
    expect_wheel("both directions", 1.5, -3, -3);
    queue_wheel(2, -3);
    poll_snapshot();
    expect_wheel("mostly down", 2, -3, -3);
    queue_wheel(-3, 2);
    poll_snapshot();
    expect_wheel("mostly left", -3, 2, -3);
    queue_wheel(2, -2);
    poll_snapshot();
    expect_wheel("equal axes", 2, -2, -2);
    queue_wheel(1, 2, flipped = true);
    queue_wheel(5, 0, id = 0);
    poll_snapshot();
    expect_wheel("flipped", 4, -2, 4);
    poll_snapshot();
    expect_wheel("no scrolling", 0, 0, 0);
}

check_window_edge :: () {
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_ENTER, fixture_id);
    poll_snapshot();
    check(m.is_cursor_on_screen(), "pointer entered");
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_LEAVE, fixture_id + 1);
    poll_snapshot();
    check(m.is_cursor_on_screen(), "pointer left another window");
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_LEAVE, fixture_id);
    poll_snapshot();
    check(!m.is_cursor_on_screen(), "pointer left");
    queue_window_event(SDL.SDL_EVENT_WINDOW_MOUSE_ENTER, fixture_id);
    poll_snapshot();
}

check_cursor :: () {
    show_cursor(false);
    expect_cursor("hidden", true, false, false);
    lock_cursor(true);
    expect_cursor("hidden and locked", true, false, true);
    lock_cursor(false);
    expect_cursor("free is shown", false, true, false);
    show_cursor(false);
    expect_cursor("hidden again", true, false, false);
    show_cursor(true);
    expect_cursor("shown", false, true, false);
    lock_cursor(true);
    expect_cursor("locked", true, true, true);

    position := m.get_mouse_position();

    x, y := position.x, position.y;
    queue_motion(x, y, 5, -7);
    queue_motion(x, y, 3, 1);
    poll_snapshot();
    expect_pointer("locked", x, y, 8, -6);

    check(SDL.SDL_HideWindow(fixture_window), "drop focus");
    check(SDL.SDL_GetKeyboardFocus() == null, "focus dropped");
    poll_snapshot();
    expect_cursor("lock request without focus", true, true, true);
    lock_cursor(false);
    expect_cursor("free without focus", false, true, false);
    check(SDL.SDL_ShowWindow(fixture_window), "regain focus");
    poll_snapshot();
    expect_cursor("focus regained", false, true, false);
}

check_shapes :: () {
    created := 0;
    shapes := type_info(m.MouseCursor).values;
    check(shapes.count == 11, "eleven cursor shapes");
    for shapes {
        ok, error := m.set_mouse_cursor(cast(m.MouseCursor) it);
        check(ok != (error != ""), "shape % reports either success or an error", it);
        if ok created += 1;
    }
    ok, error := m.set_mouse_cursor(.DEFAULT);
    check(ok, "default shape: %", error);
    ok, error = m.set_mouse_cursor(cast(m.MouseCursor) 200);
    check(!ok && error, "unknown shape");
    if !host_events print("% of % cursor shapes available from this driver\n", created, shapes.count);
}

session :: () {
    before := live_allocations();
    check_closed();
    open_fixture_window();
    check_defaults();
    check_buttons();
    check_motion();
    check_warp();
    check_warp_past_32_bits();
    check_wheel();
    check_window_edge();
    check_cursor();
    check_shapes();

    transform_mouse(5, 5, 4, 4);
    queue_motion(10, 20, 3, 4);
    queue_wheel(1, 1);
    poll_snapshot();
    show_cursor(false);
    lock_cursor(true);
    m.close_window();
    if host_events check(SDL.SDL_CursorVisible(), "closing shows the host's cursor again");
    check_closed();

    open_fixture_window();
    check_defaults();
    m.close_window();
    left := live_allocations() - before;
    check(left == 0, "% allocations left after close", left);
}

main :: () {
    run_in_both_modes(session);
    print("PASS pointer\n");
}
