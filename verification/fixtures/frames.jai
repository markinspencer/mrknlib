#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "present_clear.jai";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

wait_for_drawable :: (hwnd: Win.HWND, width: s32, height: s32, minimized := false) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        mrknlib.poll_input_events();
        check(!mrknlib.window_should_close(), "unexpected close request");
        w, h := mrknlib.get_render_width(), mrknlib.get_render_height();
        client: Win.RECT;
        check(Win.GetClientRect(hwnd, *client) != 0, "read client area");
        iconic := Win.IsIconic(hwnd) != 0;
        shown := minimized || (client.right == width && client.bottom == height);
        ready := iconic == minimized && mrknlib.is_window_minimized() == minimized && shown;
        if ready && w == width && h == height return;
        check(Win.GetTickCount64() < deadline, tprint("expected %x%, drawable %x%, client %x%, minimized %",
            width, height, w, h, client.right, client.bottom, iconic));
        sleep_milliseconds(1);
    }
}

resize :: (hwnd: Win.HWND, width: s32, height: s32) {
    outer, client: Win.RECT;
    check(Win.GetWindowRect(hwnd, *outer) && Win.GetClientRect(hwnd, *client), "read window bounds");
    flags: u32 = Win.SWP_NOMOVE | Win.SWP_NOZORDER | Win.SWP_NOACTIVATE;
    check(Win.SetWindowPos(hwnd, null, 0, 0, width + outer.right - outer.left - client.right,
        height + outer.bottom - outer.top - client.bottom, flags) != 0, "resize window");
    wait_for_drawable(hwnd, width, height);
}

report_renderer :: (step: string) -> mrknlib.RendererInfo {
    print("QUERY %\n", step);
    info := mrknlib.renderer_info();
    print("RESULT % active % backend % format % extent %x% device [%]\n", step, info.active,
          info.backend, info.format, info.width, info.height, info.device_name);
    return info;
}

check_inactive :: (step: string, expected: mrknlib.RendererBackend) {
    info := report_renderer(step);
    check(!info.active && info.backend == expected && info.format == .NONE &&
          !info.device_name && !info.width && !info.height, "expected no active swapchain");
}

check_previous :: (step: string, previous: mrknlib.RendererInfo) {
    check(same_renderer(report_renderer(step), previous), "swapchain changed without presenting");
}

visible_frames :: (expected: mrknlib.RendererBackend, title: string, file: string, rgb: [3] u8) {
    w, h := mrknlib.get_render_width(), mrknlib.get_render_height();
    for frame: 1..8 {
        mrknlib.poll_input_events();
        check(!mrknlib.window_should_close(), "unexpected close while drawing");
        color: mrknlib.Color = .{r = rgb[0], g = rgb[1], b = rgb[2]};
        if frame < 8 color.r = 0;
        ok, error := present_clear(color);
        check(ok && !error, tprint("% present_clear %", file, error));
        info := ifx frame == 1 then report_renderer(file) else mrknlib.renderer_info();
        check(info.active && info.width == cast(u32) w && info.height == cast(u32) h,
              tprint("% expected %x% renderer, got %", file, w, h, mrknlib.renderer_description(info)));
        if frame == 1 check_renderer(expected, info);
    }
    check(capture.check_clear(title, file, rgb), file);
}

suspend :: (hwnd: Win.HWND, width: s32, height: s32) {
    previous := mrknlib.renderer_info();
    check(previous.active, "expected active swapchain before minimizing");
    previous.device_name = copy_string(previous.device_name);
    defer free(previous.device_name);
    Win.ShowWindow(hwnd, Win.SW_SHOWMINNOACTIVE);
    wait_for_drawable(hwnd, width, height, minimized = true);
    check_previous("minimized", previous);
    print("BEGIN suspended\n");
    for 1..3 {
        mrknlib.poll_input_events();
        ok, error := present_clear(.{r = 255, b = 255});
        check(!ok && !error, tprint("expected skipped frame, got % %", ok, error));
    }
    check_previous("minimized-skips", previous);
    print("END suspended\n");
    Win.ShowWindow(hwnd, Win.SW_SHOWNOACTIVATE);
}

main :: () {
    expected := expected_renderer();
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    pid := Win.GetCurrentProcessId();
    title := sprint("mrknlib frames %", pid);
    defer free(title);
    check_inactive("before-open", expected);
    for session: 1..2 {
        mrknlib.set_config_flags(.WINDOW_RESIZABLE);
        ok, error := mrknlib.init_window(400, 240, title);
        check(ok && !error, tprint("init_window %", error));
        hwnd := Win.FindWindowA(null, temp_c_string(title));
        owner: u32;
        check(hwnd != null && Win.GetWindowThreadProcessId(hwnd, *owner) == Win.GetCurrentThreadId() &&
            owner == pid, "find our own window");
        wait_for_drawable(hwnd, 400, 240);
        check_inactive("before-first-presentation", expected);
        args := get_command_line_arguments();
        defer free(args.data);
        if session == 1 && Win.GetEnvironmentVariableA("MRKN_TEST_RENDERER_STARTUP", null, 0) != 0 {
            ok, error = present_clear(.{255, 0, 255, 255});
            check(!ok && contains(error, "Renderer startup probe"), tprint("expected startup failure, got %", error));
            print("EXPECTED startup failure %\n", error);
            check_inactive("startup-failed", expected);
        }
        if session == 1 visible_frames(expected, title, "open.bmp", .[17, 83, 211]);
        else visible_frames(expected, title, "reopen.bmp", .[20, 177, 213]);

        previous := mrknlib.renderer_info();
        previous.device_name = copy_string(previous.device_name);
        defer free(previous.device_name);
        resize(hwnd, 520, 320);
        check_previous("resized-before-presentation", previous);
        visible_frames(expected, title, tprint("grow-%.bmp", session), .[229, 121, 34]);
        suspend(hwnd, 520, 320);
        wait_for_drawable(hwnd, 520, 320);
        visible_frames(expected, title, tprint("restore-large-%.bmp", session), .[40, 179, 102]);

        resize(hwnd, 360, 200);
        visible_frames(expected, title, tprint("shrink-%.bmp", session), .[173, 41, 103]);
        suspend(hwnd, 360, 200);
        wait_for_drawable(hwnd, 360, 200);
        visible_frames(expected, title, tprint("restore-small-%.bmp", session), .[75, 52, 198]);

        mrknlib.poll_input_events();
        ok, error = present_clear(.{g = 255});
        mrknlib.close_window();
        check(ok && !error, tprint("last present_clear %", error));
        check(!Win.IsWindow(hwnd) && mrknlib.window_should_close(), "closed state");
        check_inactive("closed", expected);
        ok, error = present_clear(.{b = 255});
        check(!ok && error.count > 0, "drawing after close must report an error");
        print("Closed session %\n", session);
    }
    print("PASS % frame cycles\n", renderer_protocol_backend(expected));
}
