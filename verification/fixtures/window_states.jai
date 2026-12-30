#load "window_scene.jai";
Math :: #import "Math";
#import "String";

WIDTH :: 400;
HEIGHT :: 240;

backdrop: Win.HWND;
monitor: s32;
screen: Win.HMONITOR;
origin: Area;

open_with :: (flags: m.ConfigFlags) {
    m.set_config_flags(flags);
    open_window(WIDTH, HEIGHT);
    check(m.is_window_ready(), "is_window_ready");
    check(m.is_window_state(flags & ~.WINDOW_UNFOCUSED), "% must be active after init_window", flags);
    enter_monitor();
}

enter_monitor :: () {
    if m.get_current_monitor() == monitor return;
    if m.is_window_state(.WINDOW_MAXIMIZED) {
        succeed("restore_window", #code m.restore_window());
        succeed("set_window_monitor", #code m.set_window_monitor(monitor));
        succeed("maximize_window", #code m.maximize_window());
    } else if !m.is_window_minimized() {
        succeed("set_window_monitor", #code m.set_window_monitor(monitor));
    }
    for 1..3 draw_scene();
    check(m.is_window_minimized() || window_monitor() == screen, "the window is on the wrong monitor");
}

move_by :: (x: s32, y: s32) -> bool, string {
    ok, error := m.set_window_position(origin.x + x, origin.y + y);
    return ok, error;
}

close_without :: (flags: m.ConfigFlags) {
    succeed("clear_window_state", #code m.clear_window_state(flags));
    m.close_window();
}

has_frame :: () -> bool {
    outer, client := outer_area(), client_area();
    return outer.y < client.y && outer.height > client.height;
}

is_topmost :: () -> bool {
    return cast(bool) (Win.GetWindowLongW(hwnd, .GWL_EXSTYLE) & Win.WS_EX_TOPMOST);
}

expect_place :: (action: string, x: s32, y: s32, width: s32, height: s32) {
    expected := Area.{origin.x + x, origin.y + y, width, height};
    check(client_area() == expected, "%: client %, expected %", action, client_area(), expected);
}

check_undecorated :: () {
    open_with(.WINDOW_UNDECORATED);
    check(outer_area() == client_area(), "an undecorated window has a frame");
    expect_size("undecorated", WIDTH, HEIGHT);
    expect_pointer("undecorated");
    expect_picture("undecorated");
    place := client_area();

    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_UNDECORATED));
    check(has_frame() && !m.is_window_state(.WINDOW_UNDECORATED), "the frame is missing");
    check(client_area() == place, "the frame moved the picture from % to %", place, client_area());
    expect_picture("decorated");

    succeed("set_window_state", #code m.set_window_state(.WINDOW_UNDECORATED));
    check(client_area() == place && outer_area() == place, "undecorated again: %, expected %", outer_area(), place);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("clear_window_state in fullscreen", #code m.clear_window_state(.WINDOW_UNDECORATED));
    covers_monitor("decorated in fullscreen", screen);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    check(has_frame() && client_area() == place, "decorated after fullscreen: %, expected %", client_area(), place);
    expect_picture("decorated after fullscreen");
    m.close_window();
    print("PASS undecorated\n");
}

Title_Bar_Change :: struct {
    decorates: bool;
    name: string;
}

REMOVED :: Title_Bar_Change.{false, "title bar removed"};
ADDED :: Title_Bar_Change.{true, "title bar added"};

change_title_bar :: (change: Title_Bar_Change, others: m.ConfigFlags = 0) {
    flags := m.ConfigFlags.WINDOW_UNDECORATED | others;
    if change.decorates succeed(change.name, #code m.clear_window_state(flags));
    else                succeed(change.name, #code m.set_window_state(flags));
}

change_behind_backdrop :: (using change: Title_Bar_Change, state: string, resizes: s64) {
    action := sprint("% while %", name, state);
    defer free(action);
    focus_backdrop();
    for 1..3 draw_scene();
    visible, iconic, zoomed := Win.IsWindowVisible(hwnd), Win.IsIconic(hwnd), Win.IsZoomed(hwnd);
    change_title_bar(change);
    expect_resizes(action, resizes);
    check(Win.GetForegroundWindow() == backdrop && m.is_window_state(.WINDOW_UNFOCUSED), "%: the window took the focus", action);
    check(is_behind_backdrop(), "%: the window came to the front", action);
    check(Win.IsWindowVisible(hwnd) == visible, "%: the window changed its visibility", action);
    check(Win.IsIconic(hwnd) == iconic && Win.IsZoomed(hwnd) == zoomed, "%: the window left its state", action);
}

is_behind_backdrop :: () -> bool {
    above := Win.GetWindow(hwnd, Win.GW_HWNDPREV);
    while above && above != backdrop above = Win.GetWindow(above, Win.GW_HWNDPREV);
    return above == backdrop;
}

expect_ordinary :: (change: Title_Bar_Change, state: string, width: s32 = WIDTH, height: s32 = HEIGHT) {
    action := sprint("% while %, then ordinary", change.name, state);
    defer free(action);
    for 1..3 draw_scene();
    expect_flags(action);
    expect_place(action, 150, 300, width, height);
    expect_reported_size(action, width, height);
    if change.decorates check(has_frame(), "%: the title bar is missing", action);
    else                check(outer_area() == client_area(), "%: the window % is larger than its picture %", action, outer_area(), client_area());
    expect_picture(action);
}

expect_filled_work_area :: (change: Title_Bar_Change, state: string) {
    action := sprint("% while %, maximized", change.name, state);
    defer free(action);
    for 1..3 draw_scene();
    expected := monitor_area(window_monitor(), without_taskbar = true);
    if change.decorates {
        title_bar := Win.GetSystemMetricsForDpi(.SM_CYCAPTION, Win.GetDpiForWindow(hwnd));
        expected.y += title_bar;
        expected.height -= title_bar;
    }
    outer, client := outer_area(), client_area();
    expect_flags(action, maximized = true);
    check(client == expected, "%: client %, expected %", action, client, expected);
    check(outer.x <= client.x && outer.y <= client.y && outer.x + outer.width >= client.x + client.width && outer.y + outer.height >= client.y + client.height,
          "%: the picture % lies outside of the window %", action, client, outer);
    expect_reported_size(action, expected.width, expected.height);
    expect_picture(action);
}

check_title_bar :: (using change: Title_Bar_Change) {
    back := Title_Bar_Change.{!decorates, "change the title bar back"};
    open_with(ifx decorates then .WINDOW_RESIZABLE | .WINDOW_ALWAYS_RUN | .WINDOW_UNDECORATED else .WINDOW_RESIZABLE | .WINDOW_ALWAYS_RUN);
    succeed("set_window_position", #code move_by(150, 300));

    change_behind_backdrop(change, "ordinary", 0);
    expect_ordinary(change, "ordinary");
    change_title_bar(back);

    succeed("maximize_window", #code m.maximize_window());
    change_behind_backdrop(change, "maximized", 1);
    expect_filled_work_area(change, "maximized");
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "maximized");
    succeed("maximize_window", #code m.maximize_window());
    expect_filled_work_area(change, "ordinary again");
    change_title_bar(back);
    expect_filled_work_area(back, "maximized");
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(back, "maximized");

    succeed("maximize_window", #code m.maximize_window());
    change_title_bar(change);
    succeed("set_window_size", #code m.set_window_size(500, 280));
    expect_ordinary(change, "maximized with a new size", 500, 280);
    succeed("set_window_size", #code m.set_window_size(WIDTH, HEIGHT));
    change_title_bar(back);

    succeed("minimize_window", #code m.minimize_window());
    change_behind_backdrop(change, "minimized", 0);
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "minimized");
    change_title_bar(back);

    succeed("maximize_window", #code m.maximize_window());
    succeed("minimize_window", #code m.minimize_window());
    change_behind_backdrop(change, "minimized out of maximized", 0);
    succeed("restore_window", #code m.restore_window());
    expect_filled_work_area(change, "minimized out of maximized");
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "minimized out of maximized");
    change_title_bar(back);

    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    change_behind_backdrop(change, "hidden", 0);
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    expect_ordinary(change, "hidden");
    change_title_bar(back);

    succeed("maximize_window", #code m.maximize_window());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    change_behind_backdrop(change, "hidden and maximized", 1);
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    expect_filled_work_area(change, "hidden and maximized");
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "hidden and maximized");
    change_title_bar(back);

    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    change_behind_backdrop(change, "hidden and minimized", 0);
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "hidden and minimized");
    change_title_bar(back);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    change_behind_backdrop(change, "fullscreen", 0);
    covers_monitor("title bar changed in fullscreen", screen);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_ordinary(change, "fullscreen");
    change_title_bar(back);

    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    change_behind_backdrop(change, "borderless", 0);
    covers_monitor("title bar changed in borderless", screen);
    succeed("toggle_borderless_windowed", #code m.toggle_borderless_windowed());
    expect_ordinary(change, "borderless");
    change_title_bar(back);

    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("minimize_window", #code m.minimize_window());
    change_behind_backdrop(change, "fullscreen and minimized", 0);
    succeed("restore_window", #code m.restore_window());
    covers_monitor("title bar changed in minimized fullscreen", screen);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_ordinary(change, "fullscreen and minimized");
    change_title_bar(back);

    succeed("maximize_window", #code m.maximize_window());
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    change_behind_backdrop(change, "fullscreen out of maximized", 0);
    covers_monitor("title bar changed in fullscreen out of maximized", screen);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_filled_work_area(change, "fullscreen out of maximized");
    succeed("restore_window", #code m.restore_window());
    expect_ordinary(change, "fullscreen out of maximized");
    change_title_bar(back);

    if decorates succeed("maximize_window", #code m.maximize_window());
    change_title_bar(change, .WINDOW_MAXIMIZED);
    if !decorates {
        expect_filled_work_area(change, "changing WINDOW_MAXIMIZED");
        succeed("restore_window", #code m.restore_window());
    }
    expect_ordinary(change, "changing WINDOW_MAXIMIZED");
    change_title_bar(back);

    if decorates succeed("minimize_window", #code m.minimize_window());
    change_title_bar(change, .WINDOW_MINIMIZED);
    if !decorates {
        expect_flags("title bar and WINDOW_MINIMIZED in one call", minimized = true);
        succeed("restore_window", #code m.restore_window());
    }
    expect_ordinary(change, "changing WINDOW_MINIMIZED");
    m.close_window();
    print("PASS % in every state\n", name);
}

check_first_return :: () {
    open_with(.WINDOW_RESIZABLE | .WINDOW_ALWAYS_RUN | .WINDOW_UNDECORATED);
    succeed("maximize_window", #code m.maximize_window());
    expect_one_resize("maximized without a title bar");
    succeed("minimize_window", #code m.minimize_window());
    for 1..6 draw_scene();
    succeed("restore_window", #code m.restore_window());
    expect_resizes("the first return", 0);
    expect_filled_work_area(REMOVED, "minimized for the first time");
    close_without(.WINDOW_UNDECORATED | .WINDOW_RESIZABLE);
    print("PASS first return on the monitor at %\n", origin);
}

check_title_bar_of_maximized_start :: (using change: Title_Bar_Change) {
    flags: m.ConfigFlags = ifx decorates then .WINDOW_UNDECORATED | .WINDOW_RESIZABLE else .WINDOW_RESIZABLE;
    m.set_config_flags(flags);
    open_window(WIDTH, HEIGHT);
    place := client_area();
    m.close_window();

    m.set_config_flags(.WINDOW_MAXIMIZED);
    open_window(WIDTH, HEIGHT);
    change_title_bar(change);
    expect_filled_work_area(change, "opened maximized");
    succeed("restore_window", #code m.restore_window());
    check(client_area() == place, "% while opened maximized: client %, expected %", name, client_area(), place);
    expect_size(name, WIDTH, HEIGHT);
    expect_picture(name);
    close_without(flags | .WINDOW_UNDECORATED);
    print("PASS % after WINDOW_MAXIMIZED at the start\n", name);
}

check_topmost :: () {
    open_with(.WINDOW_TOPMOST);
    check(is_topmost(), "the window is not topmost");
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_TOPMOST));
    check(!is_topmost() && !m.is_window_state(.WINDOW_TOPMOST), "the window is still topmost");
    succeed("set_window_state", #code m.set_window_state(.WINDOW_TOPMOST));
    check(is_topmost(), "the window is not topmost again");
    close_without(.WINDOW_TOPMOST);
    print("PASS topmost\n");
}

check_hidden :: () {
    open_with(.WINDOW_HIDDEN);
    check(!Win.IsWindowVisible(hwnd) && m.is_window_hidden(), "the window is visible");
    for 1..3 draw_scene();
    succeed("set_window_size", #code m.set_window_size(500, 300));
    succeed("set_window_position", #code move_by(200, 220));
    for 1..3 draw_scene();
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    check(Win.IsWindowVisible(hwnd) && !m.is_window_hidden(), "the window is hidden");
    expect_place("shown", 200, 220, 500, 300);
    expect_pointer("shown");
    expect_picture("shown");

    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    check(!Win.IsWindowVisible(hwnd) && m.is_window_hidden(), "the window is visible again");
    for 1..3 draw_scene();
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    check(!Win.IsWindowVisible(hwnd) && m.is_window_fullscreen(), "fullscreen while hidden");
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    covers_monitor("shown in fullscreen", screen);
    expect_picture("shown in fullscreen");

    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    for 1..3 draw_scene();
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    check(!m.is_window_fullscreen(), "fullscreen ended while hidden");
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    expect_place("fullscreen ended while hidden", 200, 220, 500, 300);
    expect_picture("fullscreen ended while hidden");
    m.close_window();
    print("PASS hidden\n");
}

check_large_starts :: () {
    open_with(.WINDOW_RESIZABLE | .WINDOW_MAXIMIZED);
    expect_flags("opened maximized", maximized = true);
    expect_picture("opened maximized");
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_MAXIMIZED));
    expect_flags("restored");
    expect_size("restored", WIDTH, HEIGHT);
    succeed("set_window_state", #code m.set_window_state(.WINDOW_MAXIMIZED));
    expect_flags("maximized again", maximized = true);
    m.close_window();

    open_window(WIDTH, HEIGHT);
    expect_flags("the next window");
    m.close_window();

    open_with(.FULLSCREEN_MODE);
    expect_flags("opened in fullscreen", fullscreen = true);
    covers_monitor("opened in fullscreen", screen);
    expect_picture("opened in fullscreen");
    succeed("clear_window_state", #code m.clear_window_state(.FULLSCREEN_MODE));
    expect_size("back from fullscreen", WIDTH, HEIGHT);
    enter_monitor();
    expect_picture("back from fullscreen");

    succeed("set_window_state", #code m.set_window_state(.BORDERLESS_WINDOWED_MODE));
    check(m.is_window_state(.BORDERLESS_WINDOWED_MODE) && !m.is_window_state(.FULLSCREEN_MODE), "borderless");
    covers_monitor("borderless", screen);
    m.close_window();
    open_window(WIDTH, HEIGHT);
    covers_monitor("opened borderless", window_monitor());
    expect_picture("opened borderless");
    close_without(.BORDERLESS_WINDOWED_MODE | .WINDOW_RESIZABLE);
    print("PASS maximized, fullscreen and borderless from the start\n");
}

check_minimized_start :: () {
    open_with(.WINDOW_MINIMIZED | .WINDOW_ALWAYS_RUN);
    expect_flags("opened minimized", minimized = true);
    for 1..3 draw_scene();
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_MINIMIZED));
    enter_monitor();
    expect_flags("restored");
    expect_size("restored", WIDTH, HEIGHT);
    expect_picture("restored");
    succeed("set_window_state", #code m.set_window_state(.WINDOW_MINIMIZED));
    expect_flags("minimized again", minimized = true);
    m.close_window();
    print("PASS minimized from the start\n");
}

user32 :: #library,system "user32";
AttachThreadInput :: (from: u32, to: u32, attach: s32) -> s32 #foreign user32;

focus_backdrop :: () {
    Win.ShowWindow(backdrop, cast(s32) Win.SW_MINIMIZE);
    Win.ShowWindow(backdrop, cast(s32) Win.SW_RESTORE);
    owner := Win.GetWindowThreadProcessId(Win.GetForegroundWindow(), null);
    AttachThreadInput(Win.GetCurrentThreadId(), owner, 1);
    Win.SetForegroundWindow(backdrop);
    AttachThreadInput(Win.GetCurrentThreadId(), owner, 0);
    check(Win.GetForegroundWindow() == backdrop, "Windows did not give the backdrop the focus");
}

check_unfocused :: () {
    focus_backdrop();
    open_with(.WINDOW_UNFOCUSED);
    for 1..3 draw_scene();
    check(Win.GetForegroundWindow() == backdrop, "the window took the focus");
    check(!m.is_window_focused() && m.is_window_state(.WINDOW_UNFOCUSED), "the window claims the focus");
    succeed("set_window_focused", #code m.set_window_focused());
    check(Win.GetForegroundWindow() == hwnd && m.is_window_focused(), "set_window_focused");
    check(!m.is_window_state(.WINDOW_UNFOCUSED), "a focused window is not unfocused");

    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_UNFOCUSED));
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    focus_backdrop();
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    check(Win.GetForegroundWindow() == hwnd, "a shown window did not take the focus");
    close_without(.WINDOW_HIDDEN);
    print("PASS focus\n");
}

screen_color :: (x: s32, y: s32) -> Win.COLORREF {
    screen := Win.GetDC(null);
    defer Win.ReleaseDC(null, screen);
    return Win.GetPixel(screen, x, y);
}

channel :: (color: Win.COLORREF, index: s64) -> s64 {
    return (color >> (index * 8)) & 0xff;
}

mixed_with_backdrop :: (behind: Win.COLORREF, alpha: s64, seen: Win.COLORREF) -> bool {
    for BLUE {
        expected := (it * alpha + channel(behind, it_index) * (255 - alpha)) / 255;
        if Math.abs(channel(seen, it_index) - expected) > 2 return false;
    }
    return true;
}

expect_opacity :: (action: string, alpha: s64, behind: Win.COLORREF) {
    center := client_area();
    deadline := Win.GetTickCount64() + 5000;
    while !mixed_with_backdrop(behind, alpha, screen_color(center.x + WIDTH / 2, center.y + HEIGHT / 2)) {
        draw_scene();
        check(Win.GetTickCount64() < deadline, "%: screen %, behind %, alpha %", action,
              formatInt(screen_color(center.x + WIDTH / 2, center.y + HEIGHT / 2), base = 16), formatInt(behind, base = 16), alpha);
    }
}

check_opacity_and_passthrough :: () {
    open_with(.WINDOW_MOUSE_PASSTHROUGH | .WINDOW_TOPMOST);
    place := client_area();
    check(Win.SetWindowPos(backdrop, null, place.x - 40, place.y - 80, WIDTH + 80, HEIGHT + 120, Win.SWP_NOACTIVATE | Win.SWP_NOZORDER) != 0, "place the backdrop");
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    Win.UpdateWindow(backdrop);
    sleep_milliseconds(200);
    center := Win.POINT.{place.x + WIDTH / 2, place.y + HEIGHT / 2};
    behind := screen_color(center.x, center.y);
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));

    expect_opacity("opaque", 255, behind);
    check(Win.WindowFromPoint(center) != hwnd, "the window catches the mouse");
    succeed("set_window_opacity", #code m.set_window_opacity(0.5));
    expect_opacity("half opaque", 127, behind);
    check(Win.WindowFromPoint(center) != hwnd, "the half opaque window catches the mouse");
    succeed("set_window_opacity", #code m.set_window_opacity(1));
    expect_opacity("opaque again", 255, behind);
    check(Win.WindowFromPoint(center) != hwnd, "the opaque window catches the mouse");

    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_MOUSE_PASSTHROUGH));
    check(Win.WindowFromPoint(center) == hwnd, "the window lets the mouse through");
    expect_opacity("solid", 255, behind);
    expect_pointer("solid");
    succeed("set_window_opacity", #code m.set_window_opacity(-3));
    expect_opacity("invisible", 0, behind);
    succeed("set_window_opacity", #code m.set_window_opacity(7));
    expect_opacity("opaque at last", 255, behind);
    close_without(.WINDOW_TOPMOST);
    print("PASS opacity and mouse passthrough, backdrop %\n", formatInt(behind, base = 16));
}

quadrants :: (side: s32, first: [3] u8) -> m.Image {
    image := m.gen_image_color(side, side, m.BLANK);
    for 0..side * side - 1 {
        x, y := it % side, it / side;
        rgb := first;
        if x >= side / 2 rgb = GREEN;
        if y >= side / 2 rgb = ifx x >= side / 2 then WHITE else YELLOW;
        pixel := image.data.data + it * 4;
        pixel[0], pixel[1], pixel[2], pixel[3] = rgb[0], rgb[1], rgb[2], 255;
    }
    return image;
}

expect_icon :: (action: string, kind: Win.WPARAM, side: s32, first: [3] u8) {
    icon := cast(Win.HICON) Win.SendMessageW(hwnd, Win.WM_GETICON, kind, 0);
    check(icon != null, "%: no icon", action);
    screen := Win.GetDC(null);
    defer Win.ReleaseDC(null, screen);
    dc := Win.CreateCompatibleDC(screen);
    defer Win.DeleteDC(dc);
    bitmap := Win.CreateCompatibleBitmap(screen, side, side);
    defer Win.DeleteObject(bitmap);
    previous := Win.SelectObject(dc, bitmap);
    defer Win.SelectObject(dc, previous);
    check(Win.DrawIconEx(dc, 0, 0, icon, side, side, 0, null, Win.DI_NORMAL) != 0, "%: draw the icon", action);

    expected := ([3] u8).[first, GREEN, YELLOW, WHITE];
    for expected {
        x := side / 4 + cast(s32) (it_index % 2) * side / 2;
        y := side / 4 + cast(s32) (it_index / 2) * side / 2;
        seen := Win.GetPixel(dc, x, y);
        for value: it check(channel(seen, it_index) == value, "%: icon pixel (%, %) is %, expected %", action, x, y, formatInt(seen, base = 16), it);
    }
}

check_icons :: () {
    open_with(0);
    small, big, huge := quadrants(16, RED), quadrants(32, BLUE), quadrants(128, .[90, 0, 90]);
    defer { m.unload_image(small); m.unload_image(big); m.unload_image(huge); }

    succeed("set_window_icons", #code m.set_window_icons(.[huge, big, small]));
    expect_icon("small of three", Win.ICON_SMALL, 16, RED);
    expect_icon("big of three", Win.ICON_BIG, 32, BLUE);

    wrong := m.Image.{width = 1, height = 1, format = .UNCOMPRESSED_GRAYSCALE, data = u8.[7]};
    refuse("a gray icon", #code m.set_window_icon(wrong));
    refuse("an icon without enough pixels", #code m.set_window_icon(.{width = 9, height = 9, data = u8.[1, 2, 3, 4]}));
    expect_icon("after refused icons", Win.ICON_SMALL, 16, RED);

    succeed("set_window_icon", #code m.set_window_icon(huge));
    expect_icon("one icon", Win.ICON_SMALL, 16, .[90, 0, 90]);
    for 1..3 draw_scene();
    succeed("set_window_icon with an empty image", #code m.set_window_icon(.{}));
    check(!Win.SendMessageW(hwnd, Win.WM_GETICON, Win.ICON_SMALL, 0), "the default icon");
    m.close_window();
    print("PASS icons\n");
}

check_position :: () {
    open_with(.WINDOW_RESIZABLE | .WINDOW_ALWAYS_RUN);
    succeed("set_window_position", #code move_by(150, 300));
    expect_place("moved", 150, 300, WIDTH, HEIGHT);
    expect_pointer("moved");
    succeed("maximize_window", #code m.maximize_window());
    succeed("set_window_position", #code move_by(160, 310));
    expect_flags("moved from maximized");
    expect_place("moved from maximized", 160, 310, WIDTH, HEIGHT);
    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_position", #code move_by(170, 320));
    expect_flags("moved from minimized");
    expect_place("moved from minimized", 170, 320, WIDTH, HEIGHT);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("set_window_position", #code move_by(180, 330));
    covers_monitor("moved in fullscreen", screen);
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_place("moved after fullscreen", 180, 330, WIDTH, HEIGHT);
    expect_picture("moved after fullscreen");

    succeed("maximize_window", #code m.maximize_window());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    refuse("set_window_size", #code m.set_window_size(300, 200));
    refuse("set_window_position", #code move_by(190, 340));
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    expect_flags("maximized after hiding", maximized = true);
    succeed("restore_window", #code m.restore_window());
    expect_place("restored after hiding", 180, 330, WIDTH, HEIGHT);

    succeed("minimize_window", #code m.minimize_window());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_HIDDEN));
    for 1..3 draw_scene();
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_HIDDEN));
    expect_flags("minimized after hiding", minimized = true);
    succeed("restore_window", #code m.restore_window());
    expect_flags("restored from minimized");
    expect_place("restored from minimized", 180, 330, WIDTH, HEIGHT);
    expect_picture("restored from minimized");
    m.close_window();
    print("PASS position\n");
}

check_held_clipboard :: () {
    open_with(0);
    check(Win.OpenClipboard(backdrop) != 0, "hold the clipboard with another window");
    ok, error := m.set_clipboard_text("never written");
    Win.CloseClipboard();
    check(!ok && error == "Another program is using the clipboard. Try again in a moment.", "text for a held clipboard: % '%'", ok, error);
    m.close_window();
    print("PASS held clipboard\n");
}

log_lines: s64;
last_line: string;

keep_line :: (level: m.TraceLogLevel, message: string) {
    log_lines += 1;
    free(last_line);
    last_line = copy_string(message);
}

open_ignoring :: (ignored: m.ConfigFlags, name: string, others: m.ConfigFlags) {
    log_lines = 0;
    m.set_config_flags(ignored | others);
    m.set_trace_log_callback(keep_line);
    open_window(WIDTH, HEIGHT);
    m.set_trace_log_callback(null);
    check(log_lines == 1 && contains(last_line, name), "% must be named in one log line, got % lines, last '%'", name, log_lines, last_line);
    check(!m.is_window_state(ignored) && m.is_window_state(others), "% must be ignored and % must count", ignored, others);
    expect_flags(name);
    expect_size(name, WIDTH, HEIGHT);
    expect_picture(name);
}

check_ignored_flags :: () {
    open_ignoring(.WINDOW_MAXIMIZED, "WINDOW_MAXIMIZED", .WINDOW_TOPMOST);
    close_without(.WINDOW_TOPMOST);
    print("PASS ignored flags\n");
}

check_refused_changes :: () {
    only_at_the_start :: m.ConfigFlags.[.MSAA_4X_HINT, .WINDOW_TRANSPARENT, .INTERLACED_HINT];
    open_with(.VSYNC_HINT | .WINDOW_HIGHDPI | .WINDOW_RESIZABLE);
    for only_at_the_start {
        refuse("set_window_state", #code m.set_window_state(it | .WINDOW_UNDECORATED));
        check(!m.is_window_state(it) && !m.is_window_state(.WINDOW_UNDECORATED), "a refused call changed the window");
        succeed("clear_window_state", #code m.clear_window_state(it));
    }
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_RESIZABLE));
    refuse("set_window_state(.WINDOW_MAXIMIZED)", #code m.set_window_state(.WINDOW_MAXIMIZED | .WINDOW_TOPMOST));
    check(!m.is_window_state(.WINDOW_TOPMOST), "a refused call changed the window");
    succeed("set_window_state", #code m.set_window_state(.WINDOW_MAXIMIZED | .WINDOW_RESIZABLE));
    expect_flags("resizable and maximized at once", maximized = true);
    m.close_window();
    print("PASS refused changes\n");
}

check_closed :: () {
    check(!m.is_window_ready() && !m.is_window_hidden() && !m.is_window_state(.VSYNC_HINT) && !m.is_window_state(.WINDOW_UNFOCUSED), "a closed window has no state");
    refuse("set_window_state without a window", #code m.set_window_state(.WINDOW_TOPMOST));
    refuse("set_window_opacity without a window", #code m.set_window_opacity(1));
    refuse("set_window_focused without a window", #code m.set_window_focused());
    refuse("set_window_position without a window", #code m.set_window_position(0, 0));
    refuse("set_window_icon without a window", #code m.set_window_icon(.{}));
    refuse("set_window_icons without a window", #code m.set_window_icons(.[]));
}

choose_monitor :: (chosen: Win.HMONITOR) {
    origin = monitor_area(chosen, without_taskbar = true);
    screen = chosen;
    monitor = -1;
    m.set_config_flags(.WINDOW_HIDDEN);
    open_window(WIDTH, HEIGHT);
    for index: 0..m.get_monitor_count() - 1 {
        place := m.get_monitor_position(index);
        if Win.MonitorFromPoint(.{xx place.x, xx place.y}, .MONITOR_DEFAULTTONULL) == chosen monitor = index;
    }
    close_without(.WINDOW_HIDDEN);
    check(monitor >= 0, "find the monitor at %", origin);
}

main :: () {
    pointer: Win.POINT;
    Win.GetCursorPos(*pointer);
    defer Win.SetCursorPos(pointer.x, pointer.y);

    title = sprint("mrknlib window states %", Win.GetCurrentProcessId());
    monitors := connected_monitors();
    choose_monitor(monitors[monitors.count - 1]);
    check_first_return();
    backdrop = Win.CreateWindowExA(0, "STATIC", "backdrop", cast(u32) (Win.WS_POPUP | Win.WS_VISIBLE | Win.SS_WHITERECT), 100, 100, 200, 200);
    check(backdrop != null, "create the backdrop");
    check_closed();
    check_held_clipboard();
    check_ignored_flags();
    check_title_bar_of_maximized_start(REMOVED);
    check_title_bar_of_maximized_start(ADDED);
    for monitors {
        choose_monitor(it);
        check_states();
        print("PASS window states on the monitor at %\n", origin);
    }
    check_closed();
    Win.DestroyWindow(backdrop);
    print("PASS window states\n");
}

check_states :: () {
    check_undecorated();
    check_topmost();
    check_hidden();
    check_large_starts();
    check_minimized_start();
    check_unfocused();
    check_title_bar(REMOVED);
    check_title_bar(ADDED);
    check_opacity_and_passthrough();
    check_icons();
    check_position();
    check_refused_changes();
}
