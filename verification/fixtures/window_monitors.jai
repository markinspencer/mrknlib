#load "window_scene.jai";
#import "Math";

WIDTH :: 480;
HEIGHT :: 270;

monitors: [] Win.HMONITOR;

numbered_monitor :: (number: s32) -> Win.HMONITOR {
    corner := m.get_monitor_position(number);
    return Win.MonitorFromPoint(.{xx corner.x, xx corner.y}, .MONITOR_DEFAULTTONULL);
}

check_sizes :: () {
    count := m.get_monitor_count();
    check(count == monitors.count, "get_monitor_count is %, Windows has %", count, monitors.count);
    monitors = NewArray(count, Win.HMONITOR);
    for number: 0..count - 1 {
        monitor := numbered_monitor(number);
        check(monitor != null, "monitor % has no place on the desktop", number);
        for monitors check(it != monitor, "monitor % is listed twice", number);
        monitors[number] = monitor;

        area := monitor_area(monitor);
        corner := m.get_monitor_position(number);
        reported := Area.{xx corner.x, xx corner.y, m.get_monitor_width(number), m.get_monitor_height(number)};
        check(reported == area, "monitor % is %, expected %", number, reported, area);

        info := Win.MONITORINFOEXW.{cbSize = size_of(Win.MONITORINFOEXW)};
        mode := Win.DEVMODEW.{dmSize = size_of(Win.DEVMODEW)};
        check(Win.GetMonitorInfoW(monitor, cast(Win.LPMONITORINFO) *info) != 0 &&
              Win.EnumDisplaySettingsW(info.szDevice.data, .ENUM_CURRENT_SETTINGS, *mode) != 0, "read the display settings");
        rate := m.get_monitor_refresh_rate(number);
        check(abs(rate - cast(s32) mode.dmDisplayFrequency) <= 1, "monitor % runs at % Hz, expected %", number, rate, mode.dmDisplayFrequency);
        print("MONITOR % '%' % %x% mm % Hz\n", number, m.get_monitor_name(number), area,
              m.get_monitor_physical_width(number), m.get_monitor_physical_height(number), rate);
    }
}

check_unknown :: (number: s32) {
    check(m.get_monitor_position(number) == .{} && !m.get_monitor_width(number) && !m.get_monitor_height(number) &&
          !m.get_monitor_physical_width(number) && !m.get_monitor_physical_height(number) &&
          !m.get_monitor_refresh_rate(number) && !m.get_monitor_name(number), "monitor % does not exist", number);
    refuse("set_window_monitor", #code m.set_window_monitor(number));
}

expect_monitor :: (action: string, number: s32) {
    check(window_monitor() == monitors[number], "%: Windows has the window on another monitor", action);
    check(m.get_current_monitor() == number, "%: get_current_monitor is %, expected %", action, m.get_current_monitor(), number);
    client := client_area();
    position := m.get_window_position();
    check(position.x == xx client.x && position.y == xx client.y, "%: get_window_position is %, expected %", action, position, client);
    scale := m.get_window_scale_dpi();
    dpi := Win.GetDpiForWindow(hwnd);
    check(scale.x == xx dpi / 96.0 && scale.y == scale.x, "%: scale %, Windows has % dpi", action, scale, dpi);
}

expect_centered :: (action: string, number: s32) {
    client := client_area();
    work := monitor_area(monitors[number], without_taskbar = true);
    expected := Area.{work.x + (work.width - client.width) / 2, work.y + (work.height - client.height) / 2, client.width, client.height};
    check(client == expected, "%: %, expected %", action, client, expected);
    expect_monitor(action, number);
}

check_window :: (from: s32, to: s32) {
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    expect_centered("first monitor", from);
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    expect_centered("other monitor", to);
    expect_size("other monitor", WIDTH, HEIGHT);
    expect_pointer("other monitor");
    expect_picture("other monitor");

    work := monitor_area(monitors[from], without_taskbar = true);
    drag_to(work.x + 30, work.y + 30);
    expect_monitor("dragged back", from);

    succeed("maximize_window", #code m.maximize_window());
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    expect_flags("from maximized");
    expect_centered("from maximized", to);
    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    expect_flags("from minimized");
    expect_centered("from minimized", from);

    succeed("set_window_size", #code m.set_window_size(work.width, 300));
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    corner := client_area();
    check(corner.x == work.x && corner.y == work.y, "a window as wide as the monitor starts at %, expected %", corner, work);
    succeed("set_window_size", #code m.set_window_size(WIDTH, HEIGHT));
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    for 1..3 draw_scene();
}

move_maximized :: (to: s32) {
    outer, here, there := outer_area(), monitor_area(window_monitor(), without_taskbar = true), monitor_area(monitors[to], without_taskbar = true);
    margin := here.x - outer.x;
    flags: u32 = Win.SWP_NOZORDER | Win.SWP_NOACTIVATE;
    moved := Win.SetWindowPos(hwnd, null, there.x - margin, there.y - margin, there.width + 2 * margin, there.height + 2 * margin, flags);
    check(moved != 0 && Win.IsZoomed(hwnd) != 0, "move the maximized window from outside");
    for 1..3 draw_scene();
    expect_monitor("moved while maximized", to);
}

check_covering :: (from: s32, to: s32, toggle: () -> (bool, string)) {
    before := outer_area();
    screen := monitor_area(monitors[to]);
    fullscreen := toggle == m.toggle_fullscreen;

    succeed("toggle", #code toggle());
    covers_monitor("covering", monitors[from]);
    expect_monitor("covering", from);
    for 1..3 draw_scene();
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    covers_monitor("covering the other monitor", monitors[to]);
    expect_flags("covering the other monitor", fullscreen = fullscreen);
    expect_monitor("covering the other monitor", to);
    expect_visible("covering the other monitor", screen.width, screen.height);

    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    covers_monitor("covering from minimized", monitors[from]);
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    succeed("toggle", #code toggle());
    check(outer_area() == before, "back from the other monitor: %, expected %", outer_area(), before);
    expect_monitor("back from the other monitor", from);
    expect_visible("back from the other monitor", WIDTH, HEIGHT);

    succeed("maximize_window", #code m.maximize_window());
    maximized := client_area();
    succeed("toggle", #code toggle());
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    covers_monitor("covering from maximized", monitors[to]);
    succeed("toggle", #code toggle());
    expect_flags("maximized again", maximized = true);
    check(client_area() == maximized, "maximized again: %, expected %", client_area(), maximized);
    succeed("restore_window", #code m.restore_window());
    expect_size("restored", WIDTH, HEIGHT);
    check(outer_area() == before, "restored: %, expected %", outer_area(), before);

    succeed("maximize_window", #code m.maximize_window());
    succeed("toggle", #code toggle());
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    succeed("set_window_monitor", #code m.set_window_monitor(from));
    succeed("toggle", #code toggle());
    check(client_area() == maximized, "maximized after both monitors: %, expected %", client_area(), maximized);
    succeed("restore_window", #code m.restore_window());
    check(outer_area() == before, "restored after both monitors: %, expected %", outer_area(), before);

    succeed("maximize_window", #code m.maximize_window());
    move_maximized(to);
    elsewhere := client_area();
    succeed("toggle", #code toggle());
    covers_monitor("covering after a move while maximized", monitors[to]);
    succeed("toggle", #code toggle());
    expect_flags("maximized on the other monitor", maximized = true);
    check(client_area() == elsewhere, "maximized on the other monitor: %, expected %", client_area(), elsewhere);
    succeed("restore_window", #code m.restore_window());
    expect_monitor("restored on the other monitor", to);
    expect_size("restored on the other monitor", WIDTH, HEIGHT);
    succeed("set_window_monitor", #code m.set_window_monitor(from));

    succeed("toggle", #code toggle());
    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    refuse("set_window_monitor", #code m.set_window_monitor(to));
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    succeed("restore_window", #code m.restore_window());
    covers_monitor("covering after a refused move", monitors[from]);
    succeed("toggle", #code toggle());

    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    succeed("toggle", #code toggle());
    succeed("set_window_monitor", #code m.set_window_monitor(to));
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    covers_monitor("covering after hiding", monitors[to]);
    expect_picture("covering after hiding");
    succeed("toggle", #code toggle());
    expect_centered("back after hiding", from);
    for 1..3 draw_scene();
}

check_spanning_window :: (left: Win.HMONITOR, right: Win.HMONITOR) {
    WIDER_PART :: 300;
    seam := monitor_area(right);
    top := max(monitor_area(left).y, seam.y) + 200;
    placements := s32.[seam.x - WIDTH + WIDER_PART, seam.x - WIDER_PART];
    for x: placements {
        succeed("set_window_position", #code m.set_window_position(x, top));
        for 1..3 draw_scene();
        before := outer_area();
        monitor := window_monitor();
        check(monitor == (ifx it_index == 0 then right else left), "the wider part is on the wrong monitor");
        succeed("maximize_window", #code m.maximize_window());
        check(window_monitor() == monitor, "maximized on the wrong monitor");
        succeed("toggle_fullscreen", #code m.toggle_fullscreen());
        covers_monitor("a window on both monitors", monitor);
        succeed("set_window_monitor", #code m.set_window_monitor(0));
        succeed("set_window_monitor", #code m.set_window_monitor(1));
        succeed("toggle_fullscreen", #code m.toggle_fullscreen());
        expect_flags("a window on both monitors", maximized = true);
        check(window_monitor() == monitor, "maximized again on the wrong monitor");
        succeed("restore_window", #code m.restore_window());
        check(outer_area() == before, "a window on both monitors: %, expected %", outer_area(), before);
        expect_picture("a window on both monitors");
    }
    print("PASS a window on both monitors\n");
}

check_closed :: () {
    check(!m.get_monitor_count() && !m.get_current_monitor() && m.get_window_position() == .{}, "a closed window has no monitors");
    check(m.get_window_scale_dpi() == .{1, 1}, "a closed window has the scale 1");
    check_unknown(0);
}

main :: () {
    pointer: Win.POINT;
    Win.GetCursorPos(*pointer);
    defer Win.SetCursorPos(pointer.x, pointer.y);

    title = sprint("mrknlib window monitors %", Win.GetCurrentProcessId());
    monitors = connected_monitors();
    check(monitors.count >= 2, "this fixture needs two monitors");
    check_closed();
    m.set_config_flags(.WINDOW_RESIZABLE);
    open_window(WIDTH, HEIGHT);
    succeed("minimize_window", #code m.minimize_window());
    succeed("restore_window", #code m.restore_window());

    check_sizes();
    check_unknown(-1);
    check_unknown(m.get_monitor_count());
    for from: 0..cast(s32) monitors.count - 1 {
        to := cast(s32) ((from + 1) % monitors.count);
        check_window(from, to);
        check_covering(from, to, m.toggle_fullscreen);
        check_covering(from, to, m.toggle_borderless_windowed);
        print("PASS from monitor % to %\n", from, to);
    }
    for left: monitors {
        area := monitor_area(left);
        for right: monitors if monitor_area(right).x == area.x + area.width check_spanning_window(left, right);
    }
    m.close_window();
    check_closed();
    print("PASS window monitors\n");
}
