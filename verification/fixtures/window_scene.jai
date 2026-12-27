#import "Basic";
Win :: #import "Windows";
m :: #import "mrknlib";
capture :: #import,dir "capture";

MARK :: 40;
BLUE :: u8.[17, 83, 211];
RED :: u8.[230, 41, 55];
GREEN :: u8.[0, 228, 48];
YELLOW :: u8.[253, 249, 0];
WHITE :: u8.[255, 255, 255];

Area :: struct {
    x, y: s32;
    width, height: s32;
}

hwnd: Win.HWND;
title: string;
drawn: Area;

check :: (ok: bool, action: string, args: ..Any) {
    if ok return;
    print("FAIL %\n", tprint(action, ..args));
    m.close_window();
    exit(1);
}

succeed :: (action: string, code: Code) #expand {
    ok, error := #insert code;
    check(ok && !error, "%: %", action, error);
}

refuse :: (action: string, code: Code) #expand {
    ok, error := #insert code;
    check(!ok && error, "% must fail with a reason", action);
}

color :: (rgb: [3] u8) -> m.Color {
    return .{rgb[0], rgb[1], rgb[2], 255};
}

scene_rgb :: (x: s64, y: s64) -> [3] u8 {
    left := x < MARK;
    right := x >= drawn.width - MARK;
    if y < MARK {
        if left return RED;
        if right return GREEN;
    }
    if y >= drawn.height - MARK {
        if left return YELLOW;
        if right return WHITE;
    }
    return BLUE;
}

draw_scene :: () {
    succeed("begin_drawing", #code m.begin_drawing());
    draw_marks();
    succeed("end_drawing", #code m.end_drawing());
    check(!m.window_should_close(), "unexpected close request");
    reset_temporary_storage();
}

draw_marks :: () {
    right := m.get_screen_width() - MARK;
    bottom := m.get_screen_height() - MARK;
    m.clear_background(color(BLUE));
    m.draw_rectangle(0, 0, MARK, MARK, color(RED));
    m.draw_rectangle(right, 0, MARK, MARK, color(GREEN));
    m.draw_rectangle(0, bottom, MARK, MARK, color(YELLOW));
    m.draw_rectangle(right, bottom, MARK, MARK, color(WHITE));
}

outer_area :: () -> Area {
    bounds: Win.RECT;
    check(Win.GetWindowRect(hwnd, *bounds) != 0, "read the window bounds");
    return .{bounds.left, bounds.top, bounds.right - bounds.left, bounds.bottom - bounds.top};
}

client_area :: () -> Area {
    client: Win.RECT;
    corner: Win.POINT;
    check(Win.GetClientRect(hwnd, *client) != 0 && Win.ClientToScreen(hwnd, *corner) != 0, "read the client area");
    return .{corner.x, corner.y, client.right, client.bottom};
}

monitor_area :: (monitor: Win.HMONITOR, without_taskbar := false) -> Area {
    info := Win.MONITORINFO.{cbSize = size_of(Win.MONITORINFO)};
    check(Win.GetMonitorInfoW(monitor, *info) != 0, "read the monitor");
    bounds := ifx without_taskbar then info.rcWork else info.rcMonitor;
    return .{bounds.left, bounds.top, bounds.right - bounds.left, bounds.bottom - bounds.top};
}

window_monitor :: () -> Win.HMONITOR {
    return Win.MonitorFromWindow(hwnd, .MONITOR_DEFAULTTONEAREST);
}

operator == :: (a: Area, b: Area) -> bool {
    return a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height;
}

expect_size :: (action: string, width: s32, height: s32) {
    client := client_area();
    check(client.width == width && client.height == height, "%: client %, expected %x%", action, client, width, height);
    expect_reported_size(action, width, height);
}

expect_reported_size :: (action: string, width: s32, height: s32) {
    check(m.get_screen_width() == width && m.get_screen_height() == height, "%: screen %x%, expected %x%",
          action, m.get_screen_width(), m.get_screen_height(), width, height);
    check(m.get_render_width() == width && m.get_render_height() == height, "%: render %x%, expected %x%",
          action, m.get_render_width(), m.get_render_height(), width, height);
}

expect_one_resize :: (action: string) {
    expect_resizes(action, 1);
}

expect_resizes :: (action: string, expected: s64) {
    count: s64;
    for 1..6 {
        draw_scene();
        if m.is_window_resized() count += 1;
    }
    check(count == expected, "%: is_window_resized was true in % frames, expected %", action, count, expected);
}

expect_pointer :: (action: string) {
    client := client_area();
    x, y := client.width - 15, client.height - 10;
    target := Win.POINT.{client.x + x, client.y + y};
    check(Win.SetCursorPos(target.x, target.y) != 0, "move the pointer");
    check(Win.WindowFromPoint(target) == hwnd, "%: another window covers the fixture", action);
    wait_for_pointer(action, x, y);
}

wait_for_pointer :: (action: string, x: s32, y: s32) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        draw_scene();
        position := m.get_mouse_position();
        if position.x == xx x && position.y == xx y break;
        check(Win.GetTickCount64() < deadline, "%: pointer %, expected (%, %)", action, position, x, y);
    }
}

expect_picture :: (action: string) {
    for 1..3 draw_scene();
    expect_shown(action, scene_rgb);
}

expect_shown :: (action: string, expected_rgb: (x: s64, y: s64) -> [3] u8) {
    drawn = client_area();
    check(capture.check_image(title, "window.bmp", drawn.width, drawn.height, expected_rgb), "%: picture", action);
}

expect_visible :: (action: string, width: s32, height: s32) {
    expect_size(action, width, height);
    expect_one_resize(action);
    expect_pointer(action);
    expect_picture(action);
    print("PASS % at %\n", action, client_area());
}

expect_flags :: (action: string, fullscreen := false, minimized := false, maximized := false) {
    check(m.is_window_fullscreen() == fullscreen, "%: is_window_fullscreen", action);
    check(m.is_window_minimized() == minimized && (Win.IsIconic(hwnd) != 0) == minimized, "%: is_window_minimized", action);
    check(m.is_window_maximized() == maximized && (Win.IsZoomed(hwnd) != 0) == maximized, "%: is_window_maximized", action);
    check(m.is_window_focused() == (Win.GetForegroundWindow() == hwnd), "%: is_window_focused", action);
}

covers_monitor :: (action: string, monitor: Win.HMONITOR) {
    expected := monitor_area(monitor);
    check(outer_area() == expected && client_area() == expected, "%: outer % client %, expected %", action, outer_area(), client_area(), expected);
}

open_window :: (width: s32, height: s32) {
    succeed("init_window", #code m.init_window(width, height, title));
    hwnd = Win.FindWindowA(null, temp_c_string(title));
    check(hwnd != null, "find the fixture window");
    check(m.get_window_handle() == hwnd, "get_window_handle");
}

drag_to :: (x: s32, y: s32) {
    flags: u32 = Win.SWP_NOSIZE | Win.SWP_NOZORDER | Win.SWP_NOACTIVATE;
    check(Win.SetWindowPos(hwnd, null, x, y, 0, 0, flags) != 0, "move the window from outside");
    for 1..3 draw_scene();
}

connected_monitors :: () -> [] Win.HMONITOR {
    monitors: [..] Win.HMONITOR;
    Win.EnumDisplayMonitors(null, null, collect_monitor, cast(Win.LPARAM) *monitors);
    return monitors;
}

collect_monitor :: (monitor: Win.HMONITOR, dc: Win.HDC, clip: Win.LPRECT, data: Win.LPARAM) -> Win.WINBOOL #c_call {
    push_context,defer_pop;
    array_add(cast(*[..] Win.HMONITOR) data, monitor);
    return 1;
}
