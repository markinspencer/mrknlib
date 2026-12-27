#import "Basic";
#import "File";
#import "String";
Math :: #import "Math";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
m :: #import "mrknlib";
sdl_events :: #import "mrknlib/sdl_events";
capture :: #import,dir "capture";
#load "renderer_check.jai";

BACKGROUND :: m.Color.{17, 24, 39, 255};
TAG :: m.Color.{251, 146, 60, 255};
TRIANGLE :: m.Color.{45, 212, 191, 255};
ABANDONED :: m.Color.{255, 0, 255, 255};
VIEW :: m.Camera3D.{position = .{4, 2, 1}, target = .{0, 2, 1}, fovy = 90};
WIDTH :: 320;
HEIGHT :: 192;
RESIZED_WIDTH :: 400;
RESIZED_HEIGHT :: 240;
RGB :: [3] u8;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

ready_window :: () -> *SDL.SDL_Window {
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows && count == 1, "exactly one SDL window");
    defer SDL.SDL_free(windows);
    return windows[0];
}

queue_key :: (window: *SDL.SDL_Window, code: SDL.SDL_Scancode, down := true) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_KEY_DOWN else SDL.SDL_EVENT_KEY_UP;
    event.key.windowID = SDL.SDL_GetWindowID(window);
    event.key.scancode = code;
    event.key.down = down;
    check(SDL.SDL_PeepEvents(*event, 1, .ADDEVENT, 0, 0) == 1, "queue SDL key");
}

queue_close :: (window: *SDL.SDL_Window) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED;
    event.window.windowID = SDL.SDL_GetWindowID(window);
    check(SDL.SDL_PeepEvents(*event, 1, .ADDEVENT, 0, 0) == 1, "queue window close request");
}

just_pressed :: (key: m.KeyboardKey) -> bool {
    state := m.key_state(key);
    return state.pressed && state.held && state.press_count == 1;
}

scene_pixel :: (column: s64, row: s64, cx: s64, cy: s64) -> RGB {
    x := 2*(column - cx) + 1;
    y := 2*(cy - row) - 1;
    radius := cy/2;
    if 8 <= column && column < 32 && 12 <= row && row < 28 return .[251, 146, 60];
    if -12 < x && x < 12 && -6 < y && y < 6 return .[255, 255, 255];
    if -radius < y && y < radius - 2*Math.abs(x) return .[45, 212, 191];
    return .[17, 24, 39];
}

first_size_pixel :: (x: s64, y: s64) -> RGB {
    return scene_pixel(x, y, WIDTH/2, HEIGHT/2);
}

resized_pixel :: (x: s64, y: s64) -> RGB {
    return scene_pixel(x, y, RESIZED_WIDTH/2, RESIZED_HEIGHT/2);
}

draw_scene :: () {
    ok, error := m.draw_rectangle(8, 12, 24, 16, TAG);
    check(ok && !error, error);
    ok, error = m.begin_mode_3d(VIEW);
    check(ok && !error, error);
    ok, error = m.draw_triangle_3d(.{2, 1.5, 1.5}, .{2, 1.5, 0.5}, .{2, 2.5, 1}, TRIANGLE);
    check(ok && !error, error);
    ok, error = m.end_mode_3d();
    check(ok && !error, error);
    w, h := m.get_screen_width(), m.get_screen_height();
    ok, error = m.draw_rectangle(.{cast(float32) (w/2 - 6), cast(float32) (h/2 - 3), 12, 6}, m.WHITE);
    check(ok && !error, error);
}

check_explicit_and_nested :: (window: *SDL.SDL_Window, title: string, output: string) {
    m.poll_input_events();
    queue_key(window, .A);
    check(!m.window_should_close() && !m.is_key_pressed(.A), "close query leaves pending keyboard input for poll");

    owner, error := m.begin_frame(BACKGROUND);
    check(owner.status == .READY && !error, error);
    status, rejected := m.draw_frame(ABANDONED, #code check(false, "ran during explicit ownership"));
    check(status == .FAILED && contains(rejected, "current frame") && !m.is_key_pressed(.A),
          "reject short form with explicit owner before consuming SDL input");
    draw_scene();
    ok: bool;
    _, error, ok = m.end_frame(owner);
    check(ok && !error, error);
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    check(capture.check_image(title, tprint("%/explicit.bmp", output), WIDTH, HEIGHT, first_size_pixel), "explicit scene");

    reset_temporary_storage();
    sentinel := tprint("caller keeps % across the frame", 123456);
    status, error = m.draw_frame(BACKGROUND, #code {
        check(just_pressed(.A), "first short update sees the queued input exactly once");
        temporary := tprint("temporary text belongs to frame %", 654321);
        check(temporary == "temporary text belongs to frame 654321", "format text in the caller's temporary storage");
        queue_key(window, .B);
        status, error := m.draw_frame(ABANDONED, #code check(false, "ran a nested body"));
        check(status == .FAILED && contains(error, "current frame"), "reject nested short form");
        check(just_pressed(.A) && !m.is_key_pressed(.B), "nested short form leaves snapshot and SDL queue intact");
        owner, begin_error := m.begin_frame(ABANDONED);
        check(owner.status == .FAILED && begin_error, "explicit begin rejected within short form");
        draw_scene();
    });
    check(status == .PRESENTED && !error, error);
    check(sentinel == "caller keeps 123456 across the frame", "caller temporary text survived the frame");
    check(capture.check_image(title, tprint("%/scoped.bmp", output), WIDTH, HEIGHT, first_size_pixel), "scoped scene");

    status, error = m.draw_frame(BACKGROUND, #code {
        check(!m.is_key_pressed(.A) && m.key_state(.A).press_count == 0, "same key edge consumed once");
        check(just_pressed(.B), "nested rejection left input queued for the next update");
        draw_scene();
        ok, error := m.begin_mode_3d(VIEW);
        check(ok && !error, error);
        defer {
            ok, error := m.end_mode_3d();
            check(ok && !error, error);
        }
    });
    check(status == .PRESENTED && !error, error);
    print("PASS explicit ownership, nested rejection, equivalent pixels, input snapshots, temporary storage\n");
}

draw_then_return_error :: () -> string {
    _, diagnostic := m.draw_frame(ABANDONED, #code {
        m.draw_rectangle(.{0, 0, WIDTH, HEIGHT}, ABANDONED);
        ok, error := m.begin_mode_3d(VIEW);
        check(ok && !error, error);
        ok, error = m.draw_circle(.{24, 24}, 8, ABANDONED);
        if !ok return error;
        check(false, "2D drawing within a 3D view unexpectedly succeeded");
    });
    return diagnostic;
}

check_abandoned_frames :: (title: string, output: string) {
    prior_fps := m.get_fps();
    print("BEGIN abandoned frames\n");
    reason := draw_then_return_error();
    check(contains(reason, "draw_circle") && contains(reason, "end_mode_3d"), "return preserves the original draw error");
    print("draw error %\n", reason);
    check(m.frame_stats().native_draws == 0, "the early return submitted no work");

    visits := 0;
    for attempt: 1..2 {
        _, diagnostic := m.draw_frame(ABANDONED, #code {
            visits += 1;
            m.draw_rectangle(.{0, 0, WIDTH, HEIGHT}, ABANDONED);
            if attempt == 1 continue;
            break;
        });
        check(false, tprint("caller control transfer fell through %", diagnostic));
    }
    check(visits == 2, "continue and break each target the caller's loop");

    status, diagnostic := m.draw_frame(ABANDONED, #code {
        ok, error := m.begin_mode_3d(VIEW);
        check(ok && !error, error);
    });
    check(status == .FAILED && contains(diagnostic, "end_mode_3d"), "unfinished view returns the presentation diagnostic");
    check(m.frame_stats().native_draws == 0 && m.get_fps() == prior_fps, "discarded frames never present");
    print("END abandoned frames\n");
    check(capture.check_image(title, tprint("%/retained.bmp", output), WIDTH, HEIGHT, first_size_pixel),
          "abandoned magenta frames leave the last image visible");

    status, diagnostic = m.draw_frame(BACKGROUND, #code draw_scene());
    check(status == .PRESENTED && !diagnostic, diagnostic);
    check(capture.check_image(title, tprint("%/recovered.bmp", output), WIDTH, HEIGHT, first_size_pixel), "recover after discards");
    print("PASS return, break, continue, diagnostics, and presentation recovery\n");
}

reports: [..] string;

record_report :: (message: string, data: *void, info: Log_Info) {
    array_add(*reports, copy_string(message));
}

expect_reports :: (count: s64, reason: string, action: string) {
    check(reports.count == count && contains(reports[count - 1], reason), tprint("% reports %", action, reports));
}

leave_camera_open :: () {
    ok, error := m.begin_mode_2d(.{});
    check(ok, error);
}

leave_view_open :: () {
    ok, error := m.begin_mode_3d(VIEW);
    check(ok, error);
}

end_drawing_after :: (body: ()) -> bool {
    ok, error := m.begin_drawing();
    check(ok, error);
    body();
    return m.end_drawing();
}

discard_and_present_frames :: () {
    nothing :: () {}
    check(end_drawing_after(nothing), "present before the discards");
    for 1..3 check(!end_drawing_after(leave_camera_open), "discard an open camera");
    for 1..2 check(m.draw_frame(ABANDONED, #code leave_camera_open()) == .FAILED, "discard an open camera in draw_frame");
    expect_reports(1, "end_mode_2d()", "five frames with the same reason");
    for 1..2 check(!end_drawing_after(leave_view_open), "discard an open view");
    expect_reports(2, "end_mode_3d()", "two frames with another reason");
    check(end_drawing_after(nothing), "present between the discards");
    for 1..2 check(m.draw_frame(ABANDONED, #code leave_view_open()) == .FAILED, "discard an open view in draw_frame");
    expect_reports(3, "end_mode_3d()", "the same reason after a presented frame");
    owner, error := m.begin_frame(ABANDONED);
    check(owner.status == .READY, error);
    leave_camera_open();
    ok: bool;
    ok, error = m.end_frame(owner);
    check(!ok && contains(error, "end_mode_2d()") && reports.count == 3, "end_frame returns its reason and logs nothing");
    check(end_drawing_after(nothing), "present after the discards");
}

check_reported_discards :: () {
    recording := context;
    recording.logger = record_report;
    push_context recording { discard_and_present_frames(); }
    print("PASS one report for each reason of discarded frames\n");
}

check_skip_and_restore :: (window: *SDL.SDL_Window, title: string, output: string) {
    prior_fps := m.get_fps();
    print("BEGIN skipped frames\n");
    status, diagnostic := m.draw_frame(ABANDONED, #code {
        m.draw_rectangle(.{0, 0, WIDTH, HEIGHT}, ABANDONED);
        check(SDL.SDL_MinimizeWindow(window) && SDL.SDL_SyncWindow(window), "minimize during a frame");
        width := m.get_render_width();
        height := m.get_render_height();
        check(m.is_window_minimized() && width == WIDTH && height == HEIGHT, "the render size stays during minimize");
        print("BEGIN library skip at presentation\n");
    });
    print("END library skip at presentation\n");
    check(status == .SKIPPED && !diagnostic && m.get_fps() == prior_fps, "end skips presentation when minimized");

    queue_key(window, .C);
    print("BEGIN library skips at frame start\n");
    start := SDL.SDL_GetTicksNS();
    for attempt: 1..4 {
        status, diagnostic = m.draw_frame(ABANDONED, #code check(false, "ran a body while minimized"));
        check(status == .SKIPPED && !diagnostic && m.get_fps() == prior_fps, "minimized begin skips without changing FPS");
        check(m.key_state(.C).press_count == (ifx attempt == 1 then 1 else 0), "short form processes input while minimized");
    }
    waited_ms := cast(float64) (SDL.SDL_GetTicksNS() - start) / 1000000;
    print("END library skips at frame start\n");
    print("Four skipped attempts waited % ms\n", waited_ms);
    check(waited_ms >= 56, "skipped frames yield without spinning");
    print("END skipped frames\n");

    check(SDL.SDL_RestoreWindow(window) && SDL.SDL_SyncWindow(window), "restore from minimize");
    check(SDL.SDL_SetWindowSize(window, RESIZED_WIDTH, RESIZED_HEIGHT) && SDL.SDL_SyncWindow(window), "resize window");
    status, diagnostic = m.draw_frame(BACKGROUND, #code draw_scene());
    check(status == .PRESENTED && !diagnostic, diagnostic);
    check(capture.check_image(title, tprint("%/restored.bmp", output), RESIZED_WIDTH, RESIZED_HEIGHT, resized_pixel),
          "restored frame uses the new extent");
    print("PASS minimize during and before drawing, input while minimized, idle pacing, restore and resize\n");
}

check_close_and_timing :: (window: *SDL.SDL_Window, title: string, output: string) {
    check(SDL.SDL_MinimizeWindow(window) && SDL.SDL_SyncWindow(window), "minimize before quit");
    queue_close(window);
    id := SDL.SDL_GetWindowID(window);
    check(!m.window_should_close(), "close query does not process pending SDL close");
    status, diagnostic := m.draw_frame(ABANDONED, #code check(false, "ran after close request"));
    check(status == .CLOSED && !diagnostic && m.window_should_close(), "short form observes a close on a minimized window");
    check(SDL.SDL_GetWindowFromID(id) == window, "close request leaves native lifetime to caller");
    m.close_window();

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, title);
    check(ok && !error && !m.window_should_close() && m.get_fps() == 0 && m.get_frame_time() == 0, "reopen with fresh timing");
    check(m.set_clip_planes(1, 8), "set clip planes");
    m.set_target_fps(8);
    previous_before, previous_update: u64;
    x: float32 = 16;
    for sample: 0..3 {
        update: u64;
        before := SDL.SDL_GetTicksNS();
        status, diagnostic = m.draw_frame(BACKGROUND, #code {
            update = SDL.SDL_GetTicksNS();
            delta := m.get_frame_time();
            if !sample check(delta == 0, "first update after reopen starts with zero delta");
            else {
                earliest := cast(float64) (before - previous_update) / 1000000000;
                latest := cast(float64) (update - previous_before) / 1000000000;
                check(earliest <= delta && delta <= latest, "update sees the delta of this ready frame");
            }
            x += cast(float32) (100 * delta);
            m.draw_rectangle(.{x, 48, 24, 16}, TAG);
            print("update % delta % x %\n", sample, delta, x);
        });
        check(status == .PRESENTED && !diagnostic, diagnostic);
        duration_ms := cast(float64) (SDL.SDL_GetTicksNS() - before) / 1000000;
        check(duration_ms >= 124, "successful short frame obeys the configured 8 FPS period");
        if !sample check(m.get_fps() == 0, "one presentation has no FPS interval");
        else check(0 < m.get_fps() && m.get_fps() <= 8, "FPS uses completed capped presentations");
        print("presentation % return after % ms FPS %\n", sample, duration_ms, m.get_fps());
        previous_before = before;
        previous_update = update;
    }
    status, diagnostic = m.draw_frame(BACKGROUND, #code draw_scene());
    check(status == .PRESENTED && !diagnostic, diagnostic);
    check(capture.check_image(title, tprint("%/reopened.bmp", output), WIDTH, HEIGHT, first_size_pixel), "reopened scene");
    m.close_window();
    print("PASS close query, close while minimized, reopen, current frame time and FPS cap\n");
}

host_poll :: (watched: SDL.SDL_Scancode = .UNKNOWN) -> s64 {
    check(sdl_events.begin_poll(), "begin host poll");
    received := forward_queue(watched);
    check(sdl_events.end_poll(), "end host poll");
    return received;
}

forward_queue :: (watched: SDL.SDL_Scancode) -> s64 {
    received := 0;
    event: SDL.SDL_Event;
    while SDL.SDL_PollEvent(*event) {
        check(sdl_events.forward_event(*event), "forward host event");
        if event.type == SDL.SDL_EVENT_KEY_DOWN && event.key.scancode == watched received += 1;
    }
    return received;
}

reject_host_draw :: (reason: string, action: string) {
    status, diagnostic := m.draw_frame(ABANDONED, #code check(false, tprint("ran a body %", action)));
    check(status == .FAILED && contains(diagnostic, reason), tprint("reject a host draw %", action));
}

check_host_states :: (window: *SDL.SDL_Window) {
    queue_key(window, .D);
    reject_host_draw("sdl_events poll", "before the first poll");
    check(!m.is_key_pressed(.D), "a rejected draw forwards no input");

    check(sdl_events.begin_poll(), "begin the first host poll");
    reject_host_draw("end_poll", "during a poll");
    check(!sdl_events.begin_poll(), "reject a nested host poll");
    check(forward_queue(.D) == 1 && just_pressed(.D), "rejected draws leave the queued key for the host");
    reject_host_draw("end_poll", "before the poll ends");
    check(just_pressed(.D), "a rejected draw keeps the forwarded press");
    check(sdl_events.end_poll() && !sdl_events.end_poll(), "end the poll once");
    check(just_pressed(.D), "the completed snapshot keeps the forwarded press");
    print("PASS host poll states, nested poll rejection and preserved queue\n");
}

check_host_explicit :: (title: string, output: string) {
    owner, error := m.begin_frame(BACKGROUND);
    check(owner.status == .READY && !error, error);
    ok: bool;
    ok, error = m.cancel_frame(owner);
    check(ok && !error, "explicit frame can be cancelled in host mode");

    owner, error = m.begin_frame(BACKGROUND);
    check(owner.status == .READY && !error, error);
    reject_host_draw("current frame", "during explicit ownership");
    draw_scene();
    _, error, ok = m.end_frame(owner);
    check(ok && !error, error);
    check(capture.check_image(title, tprint("%/explicit.bmp", output), WIDTH, HEIGHT, first_size_pixel), "explicit host scene");
    print("PASS explicit host frames\n");
}

check_host_snapshot :: (window: *SDL.SDL_Window, title: string, output: string) {
    for 1..2 {
        queue_key(window, .SPACE);
        queue_key(window, .SPACE, down = false);
    }
    host_poll();
    queue_key(window, .E);
    for 1..2 {
        status, diagnostic := m.draw_frame(BACKGROUND, #code {
            reject_host_draw("current frame", "inside a scoped frame");
            space := m.key_state(.SPACE);
            check(space.pressed && space.released && space.press_count == 2, "each draw sees both taps from the poll");
            check(!m.is_key_pressed(.E), "a draw leaves later input queued");
            draw_scene();
        });
        check(status == .PRESENTED && !diagnostic, diagnostic);
    }
    check(capture.check_image(title, tprint("%/scoped.bmp", output), WIDTH, HEIGHT, first_size_pixel), "scoped host scene");

    check(host_poll(.E) == 1 && just_pressed(.E), "the host receives the later key once");
    check(m.key_state(.SPACE).press_count == 0, "the next poll clears the taps");
    check(host_poll(.E) == 0 && !m.is_key_pressed(.E) && m.key_state(.E).press_count == 0, "an empty poll clears the press");
    print("PASS two draws from one host poll\n");
}

check_host_skips :: (window: *SDL.SDL_Window, title: string, output: string) {
    prior_fps := m.get_fps();
    status, diagnostic := m.draw_frame(ABANDONED, #code {
        m.draw_rectangle(.{0, 0, WIDTH, HEIGHT}, ABANDONED);
        check(SDL.SDL_MinimizeWindow(window) && SDL.SDL_SyncWindow(window), "minimize during a host frame");
        print("BEGIN host skip at presentation\n");
    });
    print("END host skip at presentation\n");
    check(status == .SKIPPED && !diagnostic && m.get_fps() == prior_fps, "host presentation skips when minimized");

    queue_key(window, .C);
    host_poll();
    queue_key(window, .F);
    fastest_ms: float64 = 1000;
    print("BEGIN host skips at frame start\n");
    for 1..20 {
        start := SDL.SDL_GetTicksNS();
        status, diagnostic = m.draw_frame(ABANDONED, #code check(false, "ran a host body while minimized"));
        fastest_ms = min(fastest_ms, cast(float64) (SDL.SDL_GetTicksNS() - start) / 1000000);
        check(status == .SKIPPED && !diagnostic && m.get_fps() == prior_fps, "a minimized host draw skips");
        check(just_pressed(.C) && !m.is_key_pressed(.F), "a skipped host draw keeps the snapshot and the queue");
    }
    print("END host skips at frame start\n");
    print("Fastest skipped host draw took % ms\n", fastest_ms);
    check(fastest_ms < 8, "a skipped host draw returns without a retry wait");
    check(host_poll(.F) == 1 && just_pressed(.F), "the host receives input queued across skips once");

    check(SDL.SDL_RestoreWindow(window) && SDL.SDL_SyncWindow(window), "restore the host window");
    check(SDL.SDL_SetWindowSize(window, RESIZED_WIDTH, RESIZED_HEIGHT) && SDL.SDL_SyncWindow(window), "resize the host window");
    host_poll();
    status, diagnostic = m.draw_frame(BACKGROUND, #code draw_scene());
    check(status == .PRESENTED && !diagnostic, diagnostic);
    check(capture.check_image(title, tprint("%/restored.bmp", output), RESIZED_WIDTH, RESIZED_HEIGHT, resized_pixel), "restored host scene");
    print("PASS host skips at both sites, restore and resize\n");
}

check_host_close :: (window: *SDL.SDL_Window) {
    queue_close(window);
    check(!m.window_should_close(), "a queued close waits for the host");
    host_poll();
    id := SDL.SDL_GetWindowID(window);
    status, diagnostic := m.draw_frame(ABANDONED, #code check(false, "ran a host body after close"));
    check(status == .CLOSED && !diagnostic && SDL.SDL_GetWindowFromID(id) == window, "a forwarded close ends host drawing");
    m.close_window();
}

check_host_pacing :: () {
    m.set_target_fps(8);
    host_poll();
    for sample: 0..2 {
        before := SDL.SDL_GetTicksNS();
        status, diagnostic := m.draw_frame(BACKGROUND, #code draw_scene());
        check(status == .PRESENTED && !diagnostic, diagnostic);
        duration_ms := cast(float64) (SDL.SDL_GetTicksNS() - before) / 1000000;
        check(duration_ms >= 124, "a presented host frame obeys the configured 8 FPS period");
        if sample check(0 < m.get_fps() && m.get_fps() <= 8, "host FPS uses completed capped presentations");
        print("host presentation % return after % ms FPS %\n", sample, duration_ms, m.get_fps());
    }
}

check_host :: (title: string, output: string) {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window_for_host_events(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    defer SDL.SDL_Quit();
    defer m.close_window();
    window := ready_window();
    check_host_states(window);
    check_host_explicit(title, output);
    check_host_snapshot(window, title, output);
    check_abandoned_frames(title, output);
    check_host_skips(window, title, output);
    check_host_close(window);

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error = m.init_window_for_host_events(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    reject_host_draw("sdl_events poll", "after reopening");
    check_host_pacing();
    check(capture.check_image(title, tprint("%/reopened.bmp", output), WIDTH, HEIGHT, first_size_pixel), "reopened host scene");
    print("PASS host close, reopen and FPS cap\n");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: loop.exe EVIDENCE_DIRECTORY");
    status, diagnostic := m.draw_frame(ABANDONED, #code check(false, "ran before open"));
    check(status == .FAILED && contains(diagnostic, "init_window"), "reject missing window");
    title := sprint("mrknlib loop checks %", Win.GetCurrentProcessId());
    defer free(title);

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    check(m.set_clip_planes(1, 8), "set clip planes");
    window := ready_window();
    check(SDL.SDL_GetWindowDisplayScale(window) == 1, "use 100% display scaling");
    print("ready SDL % scale %\n", SDL.SDL_GetVersion(), SDL.SDL_GetWindowDisplayScale(window));

    check_explicit_and_nested(window, title, args[1]);
    check_abandoned_frames(title, args[1]);
    check_reported_discards();
    check_skip_and_restore(window, title, args[1]);
    check_close_and_timing(window, title, args[1]);
    host_output := sprint("%/host", args[1]);
    defer free(host_output);
    check(make_directory_if_it_does_not_exist(host_output), "create the host image folder");
    check_host(title, host_output);
    print("PASS % scoped game loop\n", renderer_protocol_backend(DRAWING_RENDERER));
}
