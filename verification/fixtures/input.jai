#import "Basic";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
sdl_events :: #import "mrknlib/sdl_events";

host_events: bool;

poll_snapshot :: () {
    if !host_events {
        mrknlib.poll_input_events();
        return;
    }

    check(sdl_events.begin_poll(), "begin host input poll");
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) {
        check(sdl_events.forward_event(*event), "forward host input event");
    }
    check(sdl_events.end_poll(), "end host input poll");
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

allow_live_event :: (userdata: *void, event: *SDL.SDL_Event) -> bool #c_call {
    kind := event.type;
    return kind != SDL.SDL_EVENT_KEY_DOWN && kind != SDL.SDL_EVENT_KEY_UP &&
        kind != SDL.SDL_EVENT_MOUSE_MOTION && kind != SDL.SDL_EVENT_MOUSE_BUTTON_DOWN &&
        kind != SDL.SDL_EVENT_MOUSE_BUTTON_UP && kind != SDL.SDL_EVENT_WINDOW_FOCUS_LOST &&
        kind != SDL.SDL_EVENT_WINDOW_FOCUS_GAINED;
}

queue_scripted_event :: (event: *SDL.SDL_Event) {
    check(SDL.SDL_PeepEvents(event, 1, .ADDEVENT, 0, 0) == 1, "queue fixture event");
}

key_event :: (id: u32, code: SDL.SDL_Scancode, down: bool, repeat := false) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_KEY_DOWN else SDL.SDL_EVENT_KEY_UP;
    event.key.windowID = id;
    event.key.scancode = code;
    event.key.down = down;
    event.key.repeat = repeat;
    queue_scripted_event(*event);
}

button_event :: (id: u32, button: u8, down: bool, x: float32, y: float32) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_MOUSE_BUTTON_DOWN else SDL.SDL_EVENT_MOUSE_BUTTON_UP;
    event.button.windowID = id;
    event.button.button = button;
    event.button.x = x;
    event.button.y = y;
    event.button.down = down;
    queue_scripted_event(*event);
}

expect :: (label: string, state: mrknlib.KeyState, presses: u32, held: bool, released: bool) {
    print("% pressed % held % released % press_count %\n", label, state.pressed, state.held, state.released, state.press_count);
    check(state.press_count == presses, tprint("% expected % presses", label, presses));
    check(state.pressed == (presses > 0) && state.held == held && state.released == released, label);
}

check_keyboard :: (id: u32) {
    key_event(id, .ESCAPE, true);
    expect("before poll", mrknlib.key_state(.ESCAPE), 0, false, false);
    poll_snapshot();
    expect("Escape down", mrknlib.key_state(.ESCAPE), 1, true, false);
    if !host_events {
        quit: SDL.SDL_Event;
        quit.type = SDL.SDL_EVENT_QUIT;
        check(!sdl_events.begin_poll() && !sdl_events.forward_event(*quit) &&
            !sdl_events.end_poll(), "ordinary window refuses host mode");
        check(!mrknlib.window_should_close(), "wrong-mode forwarding leaves the ordinary window open");
    }
    expect("same snapshot", mrknlib.key_state(.ESCAPE), 1, true, false);
    expect("other key", mrknlib.key_state(.SPACE), 0, false, false);
    key_event(id, .ESCAPE, true, repeat = true);
    poll_snapshot();
    expect("Escape repeat", mrknlib.key_state(.ESCAPE), 0, true, false);
    poll_snapshot();
    expect("Escape held", mrknlib.key_state(.ESCAPE), 0, true, false);
    key_event(id, .ESCAPE, false);
    poll_snapshot();
    expect("Escape up", mrknlib.key_state(.ESCAPE), 0, false, true);
    poll_snapshot();
    expect("Escape idle", mrknlib.key_state(.ESCAPE), 0, false, false);
    key_event(id, .ESCAPE, true);
    key_event(id, .ESCAPE, false);
    poll_snapshot();
    expect("Escape tap", mrknlib.key_state(.ESCAPE), 1, false, true);
    check(!mrknlib.window_should_close(), "Escape leaves exit policy to the caller");
}

expect_position :: (x: float32, y: float32) {
    position := mrknlib.get_mouse_position();
    actual_x, actual_y := position.x, position.y;
    print("pointer % %\n", actual_x, actual_y);
    check(actual_x == x && actual_y == y, tprint("expected pointer % %", x, y));
}

corner :: (id: u32, x: float32, y: float32) {
    button_event(id, SDL.SDL_BUTTON_LEFT, true, x, y);
    button_event(id, SDL.SDL_BUTTON_LEFT, false, x, y);
    poll_snapshot();
    expect("left click", mrknlib.mouse_button_state(.LEFT), 1, false, true);
    expect("other button", mrknlib.mouse_button_state(.RIGHT), 0, false, false);
    expect_position(x, y);
    poll_snapshot();
    expect("left idle", mrknlib.mouse_button_state(.LEFT), 0, false, false);
}

check_corners :: (id: u32, width: s32, height: s32) {
    poll_snapshot();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    print("logical %x%\n", w, h);
    check(w == width && h == height, "logical window size");
    right := cast(float32) width - 2;
    bottom := cast(float32) height - 2;
    corner(id, 1, 1);
    corner(id, right, 1);
    corner(id, 1, bottom);
    corner(id, right, bottom);
}

check_queued_taps :: (id: u32) {
    for taps: 2..3 {
        for 1..taps {
            key_event(id, .ESCAPE, true);
            key_event(id, .ESCAPE, false);
            button_event(id, SDL.SDL_BUTTON_LEFT, true, 120, 90);
            button_event(id, SDL.SDL_BUTTON_LEFT, false, 120, 90);
        }
        poll_snapshot();
        expect("Escape taps", mrknlib.key_state(.ESCAPE), cast(u32) taps, false, true);
        expect("left taps", mrknlib.mouse_button_state(.LEFT), cast(u32) taps, false, true);
        expect("same left snapshot", mrknlib.mouse_button_state(.LEFT), cast(u32) taps, false, true);
    }

    key_event(id + 1, .ESCAPE, true);
    button_event(id + 1, SDL.SDL_BUTTON_LEFT, true, 10, 20);
    poll_snapshot();
    expect("other window Escape", mrknlib.key_state(.ESCAPE), 0, false, false);
    expect("other window left", mrknlib.mouse_button_state(.LEFT), 0, false, false);
    expect_position(120, 90);
}

check_focus :: (id: u32) {
    for 1..2 {
        button_event(id, SDL.SDL_BUTTON_LEFT, true, 10, 20);
        key_event(id, .ESCAPE, true);
    }
    poll_snapshot();
    expect("left down", mrknlib.mouse_button_state(.LEFT), 1, true, false);
    expect("Escape down", mrknlib.key_state(.ESCAPE), 1, true, false);
    expect_position(10, 20);

    key_event(id, .ESCAPE, true);
    button_event(id, SDL.SDL_BUTTON_LEFT, true, 10, 20);
    poll_snapshot();
    expect("duplicate Escape down", mrknlib.key_state(.ESCAPE), 0, true, false);
    expect("duplicate left down", mrknlib.mouse_button_state(.LEFT), 0, true, false);

    motion: SDL.SDL_Event;
    motion.type = SDL.SDL_EVENT_MOUSE_MOTION;
    motion.motion.windowID = id;
    motion.motion.x = 42.5;
    motion.motion.y = 83.25;
    queue_scripted_event(*motion);
    poll_snapshot();
    expect_position(42.5, 83.25);
    expect("left held", mrknlib.mouse_button_state(.LEFT), 0, true, false);

    key_event(id, .A, true);
    button_event(id, SDL.SDL_BUTTON_RIGHT, true, 42.5, 83.25);
    loss: SDL.SDL_Event;
    loss.type = SDL.SDL_EVENT_WINDOW_FOCUS_LOST;
    loss.window.windowID = id;
    queue_scripted_event(*loss);
    poll_snapshot();
    expect("focus lost left", mrknlib.mouse_button_state(.LEFT), 0, false, true);
    expect("focus lost Escape", mrknlib.key_state(.ESCAPE), 0, false, true);
    expect("A before focus loss", mrknlib.key_state(.A), 1, false, true);
    expect("right before focus loss", mrknlib.mouse_button_state(.RIGHT), 1, false, true);

    key_event(id, .ESCAPE, true, repeat = true);
    button_event(id, SDL.SDL_BUTTON_LEFT, false, 10, 20);
    poll_snapshot();
    expect("late repeat", mrknlib.key_state(.ESCAPE), 0, false, false);
    expect("late release", mrknlib.mouse_button_state(.LEFT), 0, false, false);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 1 || (args.count == 2 && args[1] == "--host-events"), "usage: input [--host-events]");
    host_events = args.count == 2;
    ok: bool;
    error: string;
    defer if host_events SDL.SDL_Quit();
    if host_events {
        mrknlib.set_config_flags(.WINDOW_RESIZABLE);
        ok, error = mrknlib.init_window_for_host_events(400, 240, "mrknlib input fixture");
    } else {
        mrknlib.set_config_flags(.WINDOW_RESIZABLE);
        ok, error = mrknlib.init_window(400, 240, "mrknlib input fixture");
    }
    check(ok, error);
    defer mrknlib.close_window();
    mrknlib.set_exit_key(.NULL);

    driver := to_string(SDL.SDL_GetCurrentVideoDriver());
    check(driver == "windows", "Windows desktop required");
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    window := windows[0];
    SDL.SDL_free(windows);
    id := SDL.SDL_GetWindowID(window);
    check(id != 0, "fixture window ID");
    print("ready % SDL % scale %\n", driver, SDL.SDL_GetVersion(), SDL.SDL_GetWindowDisplayScale(window));

    SDL.SDL_SetEventFilter(allow_live_event, null);
    poll_snapshot();
    check_keyboard(id);
    check_corners(id, 400, 240);
    check(SDL.SDL_SetWindowSize(window, 520, 320) && SDL.SDL_SyncWindow(window), "resize");
    check_corners(id, 520, 320);
    check_queued_taps(id);
    check_focus(id);

    gain: SDL.SDL_Event;
    gain.type = SDL.SDL_EVENT_WINDOW_FOCUS_GAINED;
    gain.window.windowID = id;
    queue_scripted_event(*gain);
    key_event(id, .A, true);
    button_event(id, SDL.SDL_BUTTON_RIGHT, true, 27, 38);
    poll_snapshot();
    expect("A after refocus", mrknlib.key_state(.A), 1, true, false);
    expect("right after refocus", mrknlib.mouse_button_state(.RIGHT), 1, true, false);
    SDL.SDL_SetEventFilter(null, null);
    mrknlib.close_window();
    expect("closed A", mrknlib.key_state(.A), 0, false, false);
    expect("closed right", mrknlib.mouse_button_state(.RIGHT), 0, false, false);
    expect_position(0, 0);
    print("PASS input\n");
}
