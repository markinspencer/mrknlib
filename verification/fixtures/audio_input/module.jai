check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_audio_device();
    mrknlib.close_window();
    exit(1);
}

queue_space :: () {
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    defer SDL.SDL_free(windows);
    id := SDL.SDL_GetWindowID(windows[0]);
    check(id != 0, "fixture window ID");
    for down: bool.[true, false] {
        event: SDL.SDL_Event;
        event.type = ifx down then SDL.SDL_EVENT_KEY_DOWN else SDL.SDL_EVENT_KEY_UP;
        event.key.windowID = id;
        event.key.scancode = .SPACE;
        event.key.down = down;
        check(SDL.SDL_PushEvent(*event), "queue Space");
    }
}

before_space :: (x: s64, y: s64) -> [3] u8 {
    if x >= 68 && x < 132 && y >= 100 && y < 140 return .[56, 189, 248];
    return .[17, 24, 39];
}

after_space :: (x: s64, y: s64) -> [3] u8 {
    if x >= 268 && x < 332 && y >= 100 && y < 140 return .[251, 146, 60];
    return .[17, 24, 39];
}

present :: (title: string, path: string, expected: (s64, s64) -> [3] u8) {
    mrknlib.poll_input_events();
    space := mrknlib.key_state(.SPACE);
    print("Space %\n", space);
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    if space.pressed mrknlib.draw_rectangle(268, 100, 64, 40, .{251, 146, 60, 255});
    else mrknlib.draw_rectangle(68, 100, 64, 40, .{56, 189, 248, 255});
    ok: bool;
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check(capture.check_image(title, path, 400, 240, expected), path);
}

#scope_file

#import "Basic";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
capture :: #import,dir "../capture";
