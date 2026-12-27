#import "Basic";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

check_closed :: () {
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    pw, ph := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(mrknlib.window_should_close() && w == 0 && h == 0 && pw == 0 && ph == 0, "closed state");
}

open_fixture :: (width: s32, height: s32) -> Win.HWND {
    pid := Win.GetCurrentProcessId();
    title := tprint("mrknlib window fixture %", pid);
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(width, height, title);
    check(ok && error.count == 0, tprint("init_window %", error));

    name := to_c_string(title);
    defer free(name);
    hwnd := Win.FindWindowA(null, name);
    owner: u32;
    check(hwnd != null && Win.GetWindowThreadProcessId(hwnd, *owner) != 0 && owner == pid, "find our own window");
    style := Win.GetWindowLongW(hwnd, Win.GWL_STYLE);
    check((style & Win.WS_THICKFRAME) != 0, "resizable window");
    return hwnd;
}

visible_client: Win.RECT;

wait_for_size :: (hwnd: Win.HWND, action: string, width: s32, height: s32, minimized := false) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        mrknlib.poll_input_events();
        check(!mrknlib.window_should_close(), "unexpected close request");
        w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
        pw, ph := mrknlib.get_render_width(), mrknlib.get_render_height();
        client: Win.RECT;
        check(Win.GetClientRect(hwnd, *client) != 0, "read client area");
        iconic := Win.IsIconic(hwnd) != 0;
        if !iconic visible_client = client;
        pixels_match := pw == visible_client.right && ph == visible_client.bottom && pw > 0 && ph > 0;
        ready := Win.IsWindowVisible(hwnd) != 0 && iconic == minimized && mrknlib.is_window_minimized() == minimized &&
            w == width && h == height && pixels_match;
        if ready || Win.GetTickCount64() >= deadline {
            print("% logical %x% drawable %x% client %x% minimized %\n",
                action, w, h, pw, ph, client.right, client.bottom, iconic);
            check(ready, action);
            return;
        }
        sleep_milliseconds(1);
    }
}

request_close :: (hwnd: Win.HWND) {
    check(Win.PostMessageW(hwnd, Win.WM_CLOSE, 0, 0) != 0, "post close request");
    deadline := Win.GetTickCount64() + 5000;
    while true {
        mrknlib.poll_input_events();
        if mrknlib.window_should_close() break;
        check(Win.GetTickCount64() < deadline, "observe close request");
        sleep_milliseconds(1);
    }
    mrknlib.poll_input_events();
    check(mrknlib.window_should_close() && Win.IsWindow(hwnd) != 0, "pending close request");
    mrknlib.close_window();
    check(Win.IsWindow(hwnd) == 0, "destroy native window");
    check_closed();
    mrknlib.close_window();
    check_closed();
    print("closed\n");
}

main :: () {
    check(Win.SetEnvironmentVariableA("SDL_VIDEO_DRIVER", "mrknlib-missing") != 0, "select missing driver");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, "Unavailable driver");
    check(!ok && error.count > 0, "report unavailable driver");
    print("expected failure %\n", error);
    check_closed();
    check(Win.SetEnvironmentVariableA("SDL_VIDEO_DRIVER", null) != 0, "clear missing driver");

    hwnd := open_fixture(400, 240);
    wait_for_size(hwnd, "opened", 400, 240);
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    second, reason := mrknlib.init_window(320, 180, "Duplicate");
    check(!second && reason.count > 0, "reject second open");
    wait_for_size(hwnd, "after rejected open", 400, 240);

    bounds: Win.RECT;
    check(Win.GetWindowRect(hwnd, *bounds) != 0, "read window bounds");
    flags: u32 = Win.SWP_NOMOVE | Win.SWP_NOZORDER | Win.SWP_NOACTIVATE;
    check(Win.SetWindowPos(hwnd, null, 0, 0, bounds.right - bounds.left + 120,
        bounds.bottom - bounds.top + 80, flags) != 0, "resize");
    wait_for_size(hwnd, "resized", 520, 320);
    Win.ShowWindow(hwnd, Win.SW_SHOWMINNOACTIVE);
    wait_for_size(hwnd, "minimized", 520, 320, minimized = true);
    Win.ShowWindow(hwnd, Win.SW_SHOWNOACTIVATE);
    wait_for_size(hwnd, "restored", 520, 320);
    request_close(hwnd);

    reopened := open_fixture(360, 200);
    wait_for_size(reopened, "reopened", 360, 200);
    Win.ShowWindow(reopened, Win.SW_SHOWMINNOACTIVE);
    wait_for_size(reopened, "minimized again", 360, 200, minimized = true);
    request_close(reopened);
    print("PASS window lifecycle\n");
}
