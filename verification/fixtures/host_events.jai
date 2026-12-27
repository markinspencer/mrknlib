#import "Basic";
SDL :: #import "Extensions/SDL3";
m :: #import "mrknlib";
sdl_events :: #import "mrknlib/sdl_events";

HOST_SUBSYSTEMS :: SDL.SDL_InitFlags.AUDIO | SDL.SDL_InitFlags.GAMEPAD;
SCRIPT_TIMESTAMP :: 9000000000001;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

check_sdl :: (ok: bool, action: string) {
    if !ok check(false, tprint("% (%)", action, to_string(SDL.SDL_GetError())));
}

check_host_subsystems :: (device: SDL.SDL_AudioDeviceID, video_active: bool) {
    active := SDL.SDL_WasInit(HOST_SUBSYSTEMS | .VIDEO);
    expected := ifx video_active then HOST_SUBSYSTEMS | .VIDEO else HOST_SUBSYSTEMS;
    check(active == expected, "host audio, gamepad and expected video stay initialized");
    format: SDL.SDL_AudioSpec;
    check_sdl(SDL.SDL_GetAudioDeviceFormat(device, *format, null) && format.freq > 0, "host audio device remains open");
}

find_window :: (other: *SDL.SDL_Window = null) -> *SDL.SDL_Window {
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check_sdl(windows != null, "list SDL windows");
    defer SDL.SDL_free(windows);
    for i: 0..count - 1 if windows[i] != other return windows[i];
    check(false, "find the fixture's mrknlib window");
    return null;
}

allow_live_event :: (userdata: *void, event: *SDL.SDL_Event) -> bool #c_call {
    kind := event.type;
    return kind != SDL.SDL_EVENT_KEY_DOWN && kind != SDL.SDL_EVENT_KEY_UP &&
        kind != SDL.SDL_EVENT_MOUSE_MOTION && kind != SDL.SDL_EVENT_MOUSE_BUTTON_DOWN &&
        kind != SDL.SDL_EVENT_MOUSE_BUTTON_UP && kind != SDL.SDL_EVENT_WINDOW_FOCUS_LOST &&
        kind != SDL.SDL_EVENT_QUIT && kind != SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
}

queue :: (event: *SDL.SDL_Event) {
    event.common.timestamp = SCRIPT_TIMESTAMP;
    check_sdl(SDL.SDL_PeepEvents(event, 1, .ADDEVENT, 0, 0) == 1, "queue a scripted SDL event");
}

check_size :: (label: string, width: s32, height: s32, minimized := false) -> render_width: s32, render_height: s32 {
    w, h := m.get_screen_width(), m.get_screen_height();
    pw, ph := m.get_render_width(), m.get_render_height();
    print("% logical %x% drawable %x%\n", label, w, h, pw, ph);
    check(w == width && h == height && m.is_window_minimized() == minimized, label);
    check(pw > 0 && ph > 0, "expected a render size");
    return pw, ph;
}

host_poll :: (id: SDL.SDL_WindowID, native_event: u32 = 0) {
    check(sdl_events.begin_poll(), "begin host poll");
    seen := false;
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) {
        check(sdl_events.forward_event(*event), "forward SDL event");
        if event.type == native_event && event.window.windowID == id seen = true;
    }
    check(sdl_events.end_poll(), "end host poll");
    if native_event != 0 check(seen, "host observed native window event");
}

check_closed_poll :: () {
    quit: SDL.SDL_Event;
    quit.type = SDL.SDL_EVENT_QUIT;
    check(!sdl_events.begin_poll() && !sdl_events.forward_event(*quit) &&
        !sdl_events.end_poll(), "host poll rejected before open or after close");
}

queue_host_script :: (id: SDL.SDL_WindowID, other_id: SDL.SDL_WindowID) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_KEY_DOWN;
    event.key.windowID = id;
    event.key.scancode = .A;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_MOUSE_WHEEL;
    event.wheel.windowID = id;
    event.wheel.x = 2;
    event.wheel.y = -3;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_GAMEPAD_ADDED;
    event.gdevice.which = 301;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_MOUSE_MOTION;
    event.motion.windowID = id;
    event.motion.x = 42.5;
    event.motion.y = 83.25;
    event.motion.xrel = -9;
    event.motion.yrel = 7;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_GAMEPAD_BUTTON_DOWN;
    event.gbutton.which = 301;
    event.gbutton.button = xx SDL.SDL_GAMEPAD_BUTTON_SOUTH;
    event.gbutton.down = true;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
    event.window.windowID = other_id;
    queue(*event);

    event = .{};
    event.type = SDL.SDL_EVENT_GAMEPAD_REMOVED;
    event.gdevice.which = 301;
    queue(*event);
}

check_scripted_payload :: (event: *SDL.SDL_Event, id: SDL.SDL_WindowID, other_id: SDL.SDL_WindowID) {
    if event.type == {
        case SDL.SDL_EVENT_KEY_DOWN;
            check(event.key.windowID == id && event.key.scancode == .A, "host sees the A key");
        case SDL.SDL_EVENT_MOUSE_WHEEL;
            check(event.wheel.windowID == id && event.wheel.x == 2 && event.wheel.y == -3, "host sees both wheel axes");
        case SDL.SDL_EVENT_GAMEPAD_ADDED; #through;
        case SDL.SDL_EVENT_GAMEPAD_REMOVED;
            check(event.gdevice.which == 301, "host sees the gamepad device ID");
        case SDL.SDL_EVENT_MOUSE_MOTION;
            check(event.motion.windowID == id && event.motion.xrel == -9 && event.motion.yrel == 7, "host sees relative motion");
        case SDL.SDL_EVENT_GAMEPAD_BUTTON_DOWN;
            check(event.gbutton.which == 301 && event.gbutton.button == xx SDL.SDL_GAMEPAD_BUTTON_SOUTH &&
                event.gbutton.down, "host sees the gamepad button");
        case SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
            check(event.window.windowID == other_id, "host sees the other window's close event");
    }
}

check_host_script :: (id: SDL.SDL_WindowID, other_id: SDL.SDL_WindowID) {
    queue_host_script(id, other_id);
    m.poll_input_events();
    check(m.key_state(.A).press_count == 0, "ordinary poll leaves queued host input alone");

    expected := u32.[
        SDL.SDL_EVENT_KEY_DOWN, SDL.SDL_EVENT_MOUSE_WHEEL, SDL.SDL_EVENT_GAMEPAD_ADDED,
        SDL.SDL_EVENT_MOUSE_MOTION, SDL.SDL_EVENT_GAMEPAD_BUTTON_DOWN,
        SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED, SDL.SDL_EVENT_GAMEPAD_REMOVED
    ];
    check(sdl_events.begin_poll(), "begin scripted poll");
    check(!sdl_events.forward_event(null), "reject null event in active host poll");
    seen := 0;
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) {
        check(sdl_events.forward_event(*event), "forward every event to mrknlib");
        if event.common.timestamp != SCRIPT_TIMESTAMP continue;

        check(seen < expected.count && event.type == expected[seen], "host sees each scripted event in queue order");
        check_scripted_payload(*event, id, other_id);
        seen += 1;
        if seen == 1 {
            check(!sdl_events.begin_poll(), "reject nested begin");
            m.poll_input_events();
            check(m.key_state(.A).press_count == 1, "wrong-mode and nested polls preserve active edges");
        }
    }
    check(sdl_events.end_poll(), "end scripted poll");
    check(!sdl_events.end_poll(), "reject a second end");
    check(seen == expected.count, "host saw all seven scripted events");
    state := m.key_state(.A);
    check(state.pressed && state.held && !state.released && state.press_count == 1, "host snapshot records the key");
    position := m.get_mouse_position();
    x, y := position.x, position.y;
    check(x == 42.5 && y == 83.25, "host snapshot records absolute motion");
    check(!m.window_should_close(), "unrelated close leaves the mrknlib window open");
    print("host saw seven scripted events once in order, including wheel, relative motion and gamepad\n");

    quit: SDL.SDL_Event;
    quit.type = SDL.SDL_EVENT_QUIT;
    check(!sdl_events.forward_event(*quit) && !m.window_should_close(), "forwarding after end cannot close the window");
    host_poll(id);
    state = m.key_state(.A);
    check(!state.pressed && state.held && !state.released && state.press_count == 0, "next poll resets edges and retains held state");
}

check_host_video_session :: (device: SDL.SDL_AudioDeviceID, old_id: SDL.SDL_WindowID) {
    check_sdl(SDL.SDL_InitSubSystem(.VIDEO), "host starts its own video session");
    defer SDL.SDL_QuitSubSystem(.VIDEO);
    check(to_string(SDL.SDL_GetCurrentVideoDriver()) == "windows", "Windows desktop required");
    other := SDL.SDL_CreateWindow("Unrelated host window", 160, 120, .HIDDEN);
    check_sdl(other != null, "create unrelated host window");
    defer SDL.SDL_DestroyWindow(other);
    other_id := SDL.SDL_GetWindowID(other);
    check_sdl(other_id != 0, "other host window ID");

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, reason := m.init_window(400, 240, "Ordinary window in host video session");
    check(!ok && reason.count > 0, "ordinary opener rejects an existing host video session");
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, reason = m.init_window_for_host_events(400, 240, "Host events fixture");
    check(ok, reason);
    defer m.close_window();
    window := find_window(other);
    id := SDL.SDL_GetWindowID(window);
    check_sdl(id != 0 && id != old_id, "reopen has a fresh window ID");
    check_size("reopened", 400, 240);

    stale: SDL.SDL_Event;
    stale.type = SDL.SDL_EVENT_QUIT;
    check(!sdl_events.forward_event(*stale) && !m.window_should_close(), "reopened window requires begin before forwarding");
    SDL.SDL_SetEventFilter(allow_live_event, null);
    defer SDL.SDL_SetEventFilter(null, null);
    host_poll(id);
    check_host_script(id, other_id);
    stale.type = SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
    stale.window.windowID = old_id;
    queue(*stale);
    host_poll(id);
    check(!m.window_should_close(), "a close for the former window ID does not close the new window");

    check_sdl(SDL.SDL_SetWindowSize(window, 520, 320) && SDL.SDL_SyncWindow(window), "resize host event window");
    host_poll(id, SDL.SDL_EVENT_WINDOW_RESIZED);
    shown_width, shown_height := check_size("resized", 520, 320);
    check_sdl(SDL.SDL_MinimizeWindow(window) && SDL.SDL_SyncWindow(window), "minimize host event window");
    host_poll(id, SDL.SDL_EVENT_WINDOW_MINIMIZED);
    kept_width, kept_height := check_size("minimized", 520, 320, minimized = true);
    check(kept_width == shown_width && kept_height == shown_height, "the render size stays while minimized");
    check_sdl(SDL.SDL_RestoreWindow(window) && SDL.SDL_SyncWindow(window), "restore host event window");
    host_poll(id, SDL.SDL_EVENT_WINDOW_RESTORED);
    check_size("restored", 520, 320);

    quit: SDL.SDL_Event;
    quit.type = SDL.SDL_EVENT_QUIT;
    queue(*quit);
    host_poll(id);
    check(m.window_should_close(), "forwarded SDL quit requests close");
    host_poll(id);
    check(m.window_should_close() && SDL.SDL_GetWindowFromID(id) == window, "close request persists until explicit cleanup");
    m.close_window();
    m.close_window();
    check(!SDL.SDL_GetWindowFromID(id) && SDL.SDL_GetWindowFromID(other_id) == other, "close destroys only the mrknlib window");
    check_host_subsystems(device, true);
    check_closed_poll();
    check(!m.is_key_down(.A), "close clears the held key");
}

main :: () {
    check_closed_poll();
    SDL.SDL_SetMainReady();
    check_sdl(SDL.SDL_Init(HOST_SUBSYSTEMS), "start host audio and gamepad");
    defer SDL.SDL_Quit();
    check(to_string(SDL.SDL_GetCurrentAudioDriver()) == "disk", "fixture uses the SDL disk audio driver");
    device := SDL.SDL_OpenAudioDevice(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, null);
    check_sdl(device != 0, "open host audio device");
    defer SDL.SDL_CloseAudioDevice(device);
    check_host_subsystems(device, false);

    check(SDL.SDL_SetHint("SDL_VIDEO_DRIVER", "mrknlib-missing"), "select missing video driver");
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, reason := m.init_window_for_host_events(400, 240, "Unavailable driver");
    check(!ok && reason.count > 0, "report host video startup failure");
    print("expected startup failure %\n", reason);
    check_host_subsystems(device, false);
    check_closed_poll();
    check(SDL.SDL_ResetHint("SDL_VIDEO_DRIVER"), "reset video driver");

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, reason = m.init_window_for_host_events(360, 200, "Host without a video reference");
    check(ok, reason);
    old_id := SDL.SDL_GetWindowID(find_window());
    check_sdl(old_id != 0, "original mrknlib window ID");
    check_host_subsystems(device, true);
    close: SDL.SDL_Event;
    close.type = SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
    close.window.windowID = old_id;
    queue(*close);
    host_poll(old_id, SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED);
    check(m.window_should_close(), "forwarded close of the active SDL window requests close");
    check(sdl_events.begin_poll(), "open a poll before closing");
    m.close_window();
    check(!SDL.SDL_GetWindowFromID(old_id), "close destroys the original native window");
    check_host_subsystems(device, false);
    check_closed_poll();

    check_host_video_session(device, old_id);
    check_host_subsystems(device, false);
    print("PASS host SDL event stream and lifetime\n");
}
