#import "Basic"()(MEMORY_DEBUGGER = true);
SDL :: #import "Extensions/SDL3";
m :: #import "mrknlib";
sdl_events :: #import "mrknlib/sdl_events";

host_events: bool;
fixture_window: *SDL.SDL_Window;
fixture_id: SDL.SDL_WindowID;

check :: (ok: bool, format: string, args: .. Any) {
    if ok return;
    print("FAIL % ", ifx host_events then "host mode" else "library mode");
    print(format, ..args);
    print("\n");
    exit(1);
}

require_dummy_video :: () {
    SDL.SDL_SetMainReady();
    started := SDL.SDL_InitSubSystem(.VIDEO);
    driver := copy_string(to_string(SDL.SDL_GetCurrentVideoDriver()));
    defer free(driver);
    SDL.SDL_Quit();
    if started && driver == "dummy" return;
    print("Set SDL_VIDEO_DRIVER=dummy. This fixture refuses the '%' driver.\n", driver);
    exit(1);
}

run_in_both_modes :: (session: () -> ()) {
    require_dummy_video();
    session();
    host_events = true;
    check(SDL.SDL_InitSubSystem(.VIDEO), "host video start");
    session();
    SDL.SDL_Quit();
}

open_fixture_window :: () {
    m.set_config_flags(.WINDOW_RESIZABLE);
    open := ifx host_events then m.init_window_for_host_events else m.init_window;
    ok, error := open(400, 240, "mrknlib dummy input");
    check(ok, "open window: %", error);

    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    fixture_window = windows[0];
    fixture_id = SDL.SDL_GetWindowID(fixture_window);
    SDL.SDL_free(windows);
    poll_snapshot();
}

transform_mouse :: (offset_x: s32 = 0, offset_y: s32 = 0, scale_x: float32 = 1, scale_y: float32 = 1) {
    m.set_mouse_offset(offset_x, offset_y);
    m.set_mouse_scale(scale_x, scale_y);
}

poll_snapshot :: () {
    if !host_events {
        m.poll_input_events();
        return;
    }
    check(sdl_events.begin_poll(), "begin host poll");
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) check(sdl_events.forward_event(*event), "forward host event");
    check(sdl_events.end_poll(), "end host poll");
}

queue_event :: (event: SDL.SDL_Event) {
    queued := event;
    check(SDL.SDL_PeepEvents(*queued, 1, .ADDEVENT, 0, 0) == 1, "queue fixture event");
}

queue_window_event :: (type: u32, id: SDL.SDL_WindowID) {
    event: SDL.SDL_Event;
    event.type = xx type;
    event.window.windowID = id;
    queue_event(event);
}

queue_key :: (scancode: u32, down: bool, repeat := false, id: SDL.SDL_WindowID = fixture_id) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_KEY_DOWN else SDL.SDL_EVENT_KEY_UP;
    event.key.windowID = id;
    event.key.scancode = xx scancode;
    event.key.down = down;
    event.key.repeat = repeat;
    queue_event(event);
}

overwrite_temporary_storage :: () {
    reset_temporary_storage();
    for 1..256 memset(talloc(64), 0xee, 64);
    reset_temporary_storage();
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}
