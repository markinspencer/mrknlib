#load "window_scene.jai";
#import "Windows_Utf8";

bring_to_front :: () {
    succeed("minimize_window", #code m.minimize_window());
    expect_flags("minimized", minimized = true);
    for 1..3 draw_scene();
    check(!m.is_window_resized(), "a minimized window is not a resized window");
    succeed("restore_window", #code m.restore_window());
    check(Win.GetForegroundWindow() == hwnd, "Windows did not give the fixture the focus");
    expect_flags("restored");
}

check_fullscreen :: (monitor: Win.HMONITOR) {
    before := outer_area();
    client := client_area();
    screen := monitor_area(monitor);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("fullscreen", fullscreen = true);
    covers_monitor("fullscreen", monitor);
    expect_visible("fullscreen", screen.width, screen.height);

    succeed("minimize_window", #code m.minimize_window());
    expect_flags("fullscreen, minimized", fullscreen = true, minimized = true);
    for 1..3 draw_scene();
    succeed("restore_window", #code m.restore_window());
    expect_flags("fullscreen, restored", fullscreen = true);
    covers_monitor("fullscreen, restored", monitor);
    expect_picture("fullscreen, restored");

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("back from fullscreen");
    check(outer_area() == before, "back from fullscreen: %, expected %", outer_area(), before);
    expect_visible("back from fullscreen", client.width, client.height);
}

check_borderless :: (monitor: Win.HMONITOR) {
    before := outer_area();
    client := client_area();
    screen := monitor_area(monitor);

    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    expect_flags("borderless");
    covers_monitor("borderless", monitor);
    expect_visible("borderless", screen.width, screen.height);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("fullscreen from borderless", fullscreen = true);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("borderless again");
    covers_monitor("borderless again", monitor);

    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    check(outer_area() == before, "back from borderless: %, expected %", outer_area(), before);
    expect_visible("back from borderless", client.width, client.height);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    expect_flags("borderless from fullscreen");
    covers_monitor("borderless from fullscreen", monitor);
    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    check(outer_area() == before, "back from both modes: %, expected %", outer_area(), before);
    for 1..3 draw_scene();
}

check_maximized :: (monitor: Win.HMONITOR) {
    before := outer_area();
    work := monitor_area(monitor, without_taskbar = true);

    succeed("maximize_window", #code m.maximize_window());
    expect_flags("maximized", maximized = true);
    maximized := client_area();
    check(maximized.x == work.x && maximized.width == work.width && maximized.y + maximized.height == work.y + work.height,
          "maximized: %, expected inside %", maximized, work);
    expect_visible("maximized", maximized.width, maximized.height);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("fullscreen from maximized", fullscreen = true);
    covers_monitor("fullscreen from maximized", monitor);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_flags("maximized again", maximized = true);
    check(client_area() == maximized, "maximized again: %, expected %", client_area(), maximized);

    succeed("restore_window", #code m.restore_window());
    expect_flags("back from maximized");
    check(outer_area() == before, "back from maximized: %, expected %", outer_area(), before);
    for 1..3 draw_scene();
    expect_picture("back from maximized");
}

check_title :: () {
    expected := "Größe 640 – Punkte 12";
    succeed("set_window_title", #code m.set_window_title(expected));
    buffer: [128] u16;
    count := Win.GetWindowTextW(hwnd, buffer.data, buffer.count);
    actual := wide_to_utf8(buffer.data, count);
    check(actual == expected, "title %, expected %", actual, expected);
    refuse("a title with a null byte", #code m.set_window_title("a\0b"));
    succeed("set_window_title", #code m.set_window_title(title));
}

check_size :: () {
    corner := client_area();
    succeed("set_window_size", #code m.set_window_size(720, 400));
    client := client_area();
    check(client.x == corner.x && client.y == corner.y, "set_window_size moved the window");
    expect_visible("720x400", 720, 400);

    refuse("a width of 0", #code m.set_window_size(0, 400));
    refuse("a negative height", #code m.set_window_size(720, -1));
    expect_size("after refused sizes", 720, 400);

    succeed("maximize_window", #code m.maximize_window());
    succeed("set_window_size", #code m.set_window_size(500, 300));
    expect_flags("500x300 from maximized");
    expect_visible("500x300 from maximized", 500, 300);

    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_size", #code m.set_window_size(600, 320));
    expect_flags("600x320 from minimized");
    expect_visible("600x320 from minimized", 600, 320);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("set_window_size", #code m.set_window_size(640, 360));
    covers_monitor("set_window_size in fullscreen", window_monitor());
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_visible("640x360 after fullscreen", 640, 360);
}

drag_to_size :: (width: s32, height: s32) {
    outer, client := outer_area(), client_area();
    flags: u32 = Win.SWP_NOMOVE | Win.SWP_NOZORDER | Win.SWP_NOACTIVATE;
    check(Win.SetWindowPos(hwnd, null, 0, 0, width + outer.width - client.width, height + outer.height - client.height, flags) != 0, "resize from outside");
    for 1..3 draw_scene();
}

check_limits :: () {
    succeed("set_window_min_size", #code m.set_window_min_size(400, 300));
    succeed("set_window_max_size", #code m.set_window_max_size(700, 500));
    drag_to_size(200, 200);
    expect_size("dragged below the smallest size", 400, 300);
    drag_to_size(900, 900);
    expect_size("dragged above the largest size", 700, 500);
    succeed("set_window_size", #code m.set_window_size(100, 100));
    expect_size("set below the smallest size", 400, 300);

    refuse("a smallest size above the largest", #code m.set_window_min_size(701, 300));
    refuse("a largest size below the smallest", #code m.set_window_max_size(700, 299));
    refuse("a negative limit", #code m.set_window_min_size(-1, 0));

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    covers_monitor("fullscreen with limits", window_monitor());
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_size("limits after fullscreen", 400, 300);

    succeed("set_window_min_size", #code m.set_window_min_size(0, 0));
    succeed("set_window_max_size", #code m.set_window_max_size(500, 0));
    drag_to_size(600, 700);
    expect_size("only the width is limited", 500, 700);
    succeed("set_window_max_size", #code m.set_window_max_size(0, 0));
    drag_to_size(640, 360);
    expect_size("no limits", 640, 360);
    print("PASS limits\n");
}

check_change_during_frame :: () {
    target, error := m.load_render_texture(64, 64);
    check(!error, "load_render_texture %", error);
    succeed("begin_texture_mode", #code m.begin_texture_mode(target));
    m.clear_background(m.BLACK);
    succeed("end_texture_mode", #code m.end_texture_mode());
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    draw_scene();
    drawn = client_area();
    check(capture.check_image(title, "window.bmp", drawn.width, drawn.height, scene_rgb), "first frame after a texture and a toggle");

    succeed("begin_drawing", #code m.begin_drawing());
    m.clear_background(m.BLACK);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("end_drawing", #code m.end_drawing());
    expect_picture("toggled during a frame");
    m.unload_render_texture(target);
    print("PASS changes during a frame\n");
}

check_fixed_window :: () {
    open_window(400, 240);
    refuse("maximize_window on a fixed window", #code m.maximize_window());
    expect_flags("fixed window");
    succeed("set_window_size", #code m.set_window_size(480, 270));
    expect_size("fixed window", 480, 270);
    succeed("minimize_window", #code m.minimize_window());
    succeed("restore_window", #code m.restore_window());
    expect_flags("restored fixed window");
    before := outer_area();
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    covers_monitor("fixed window in fullscreen", window_monitor());
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    check(outer_area() == before, "fixed window after fullscreen: %, expected %", outer_area(), before);
    expect_visible("fixed window", 480, 270);
    m.close_window();
}

check_closed :: () {
    check(!m.is_window_fullscreen() && !m.is_window_minimized() && !m.is_window_maximized() && !m.is_window_focused() &&
          !m.is_window_resized() && !m.get_window_handle(), "a closed window has no state");
    refuse("toggle_fullscreen without a window", #code m.toggle_fullscreen());
    refuse("toggle_borderless_windowed without a window", #code m.toggle_borderless_windowed());
    refuse("maximize_window without a window", #code m.maximize_window());
    refuse("minimize_window without a window", #code m.minimize_window());
    refuse("restore_window without a window", #code m.restore_window());
    refuse("set_window_title without a window", #code m.set_window_title("a"));
    refuse("set_window_size without a window", #code m.set_window_size(10, 10));
    refuse("set_window_min_size without a window", #code m.set_window_min_size(10, 10));
    refuse("set_window_max_size without a window", #code m.set_window_max_size(10, 10));
}

main :: () {
    pointer: Win.POINT;
    Win.GetCursorPos(*pointer);
    defer Win.SetCursorPos(pointer.x, pointer.y);

    title = sprint("mrknlib window modes %", Win.GetCurrentProcessId());
    check_closed();
    m.set_config_flags(.WINDOW_ALWAYS_RUN);
    check_fixed_window();
    m.set_config_flags(.WINDOW_RESIZABLE);
    open_window(640, 360);
    bring_to_front();
    check_title();

    monitors := connected_monitors();
    for monitors {
        work := monitor_area(it, without_taskbar = true);
        print("MONITOR %\n", monitor_area(it));
        drag_to(work.x + 100, work.y + 120);
        check(window_monitor() == it, "the window is on the wrong monitor");
        check_fullscreen(it);
        check_borderless(it);
        check_maximized(it);
        check_size();
        check_limits();
        check_change_during_frame();
    }
    m.close_window();
    check_closed();
    print("PASS window modes on % monitors\n", monitors.count);
}
