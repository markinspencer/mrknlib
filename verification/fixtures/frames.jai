#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

wait_for_drawable :: (hwnd: Win.HWND, width: s32, height: s32) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        mrknlib.poll_events();
        check(!mrknlib.window_should_close(), "unexpected close request");
        w, h := mrknlib.drawable_size();
        client: Win.RECT;
        check(Win.GetClientRect(hwnd, *client) != 0, "read client area");
        minimized := Win.IsIconic(hwnd) != 0;
        ready := ifx width == 0 then minimized else
            !minimized && client.right == width && client.bottom == height;
        if ready && w == width && h == height return;
        check(Win.GetTickCount64() < deadline, tprint("expected %x%, drawable %x%, client %x%, minimized %",
            width, height, w, h, client.right, client.bottom, minimized));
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

visible_frames :: (expected: string, title: string, file: string, rgb: [3] u8) {
    w, h := mrknlib.drawable_size();
    extent := tprint(" %x%", w, h);
    for frame: 1..8 {
        mrknlib.poll_events();
        check(!mrknlib.window_should_close(), "unexpected close while drawing");
        color: mrknlib.Color = .{red = rgb[0], green = rgb[1], blue = rgb[2]};
        if frame < 8 color.red = 0;
        ok, error := mrknlib.present_clear(color);
        check(ok && !error, tprint("% present_clear %", file, error));
        info := mrknlib.renderer_info();
        check(ends_with(info, extent), tprint("% expected %x% renderer, got %", file, w, h, info));
        if frame == 1 check_renderer(expected, info);
    }
    check(capture.check_clear(title, file, rgb), file);
}

suspend :: (hwnd: Win.HWND) {
    Win.ShowWindow(hwnd, Win.SW_SHOWMINNOACTIVE);
    wait_for_drawable(hwnd, 0, 0);
    print("BEGIN suspended 0x0\n");
    for 1..3 {
        mrknlib.poll_events();
        ok, error := mrknlib.present_clear(.{red = 255, blue = 255});
        check(!ok && !error, tprint("expected skipped frame, got % %", ok, error));
    }
    print("END suspended\n");
    Win.ShowWindow(hwnd, Win.SW_SHOWNOACTIVATE);
}

main :: () {
    expected := expected_renderer();
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    pid := Win.GetCurrentProcessId();
    title := sprint("mrknlib frames %", pid);
    defer free(title);
    for session: 1..2 {
        ok, error := mrknlib.open_window(title, 400, 240);
        check(ok && !error, tprint("open_window %", error));
        hwnd := Win.FindWindowA(null, temp_c_string(title));
        owner: u32;
        check(hwnd != null && Win.GetWindowThreadProcessId(hwnd, *owner) == Win.GetCurrentThreadId() &&
            owner == pid, "find our own window");
        wait_for_drawable(hwnd, 400, 240);
        check(!mrknlib.renderer_info(), "stale renderer at startup");
        if session == 1 visible_frames(expected, title, "open.bmp", .[17, 83, 211]);
        else visible_frames(expected, title, "reopen.bmp", .[20, 177, 213]);

        resize(hwnd, 520, 320);
        visible_frames(expected, title, tprint("grow-%.bmp", session), .[229, 121, 34]);
        suspend(hwnd);
        wait_for_drawable(hwnd, 520, 320);
        visible_frames(expected, title, tprint("restore-large-%.bmp", session), .[40, 179, 102]);

        resize(hwnd, 360, 200);
        visible_frames(expected, title, tprint("shrink-%.bmp", session), .[173, 41, 103]);
        suspend(hwnd);
        wait_for_drawable(hwnd, 360, 200);
        visible_frames(expected, title, tprint("restore-small-%.bmp", session), .[75, 52, 198]);

        mrknlib.poll_events();
        ok, error = mrknlib.present_clear(.{green = 255});
        mrknlib.close_window();
        check(ok && !error, tprint("last present_clear %", error));
        check(!Win.IsWindow(hwnd) && !mrknlib.renderer_info() && mrknlib.window_should_close(), "closed state");
        ok, error = mrknlib.present_clear(.{blue = 255});
        check(!ok && error.count > 0, "drawing after close must report an error");
        print("Closed session %\n", session);
    }
    print("PASS % frame cycles\n", expected);
}
