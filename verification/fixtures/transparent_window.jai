#load "window_scene.jai";
Math :: #import "Math";

CELL :: 40;
WIDTH :: 2 * CELL;
HEIGHT :: 8 * CELL;
RED_GLASS :: m.Color.{255, 0, 0, 128};
GREEN_GLASS :: m.Color.{0, 255, 0, 128};
COUNTS_FROM_THE_START :: "MSAA_4X_HINT, WINDOW_TRANSPARENT and INTERLACED_HINT count for the next init_window() only. Close this window first.";

Rgb :: [3] float64;

corner: Win.POINT;
backdrop: [2] Rgb;
pane: m.RenderTexture2D;
log_lines: [..] string;

keep_line :: (level: m.TraceLogLevel, message: string) {
    array_add(*log_lines, copy_string(message));
}

open_backdrop :: () {
    for style, half: u32.[xx Win.SS_WHITERECT, xx Win.SS_BLACKRECT] {
        always_behind_the_fixture: u32 = xx (Win.WS_EX_TOPMOST | Win.WS_EX_TOOLWINDOW | Win.WS_EX_NOACTIVATE);
        made := Win.CreateWindowExA(always_behind_the_fixture, "STATIC", "backdrop", cast(u32) (Win.WS_POPUP | Win.WS_VISIBLE) | style,
                                    corner.x + xx (half * CELL), corner.y, CELL, HEIGHT);
        check(made != null, "open the backdrop");
        Win.UpdateWindow(made);
    }
    sleep_milliseconds(300);
    for * backdrop it.* = screen_color(it_index, 0);
    check(backdrop[0][0] - backdrop[1][0] > 100, "the backdrop must have two colors: %", backdrop);
}

screen_color :: (half: s64, cell: s64) -> Rgb {
    screen := Win.GetDC(null);
    defer Win.ReleaseDC(null, screen);
    color := cast(u32) Win.GetPixel(screen, corner.x + xx (half * CELL + CELL / 2), corner.y + xx (cell * CELL + CELL / 2));
    return .[xx (color & 0xff), xx ((color >> 8) & 0xff), xx ((color >> 16) & 0xff)];
}

over :: (color: m.Color, behind: Rgb) -> Rgb {
    share := color.a / 255.0;
    return .[color.r * share + behind[0] * (1 - share), color.g * share + behind[1] * (1 - share), color.b * share + behind[2] * (1 - share)];
}

shown_cell :: (cell: s64, ground: Rgb, behind: Rgb, solid: bool) -> Rgb {
    if cell == {
        case 0; return ground;
        case 1; return over(m.RED, ground);
        case 2; #through;
        case 3; #through;
        case 4; return over(RED_GLASS, ground);
        case 5; return over(RED_GLASS, over(RED_GLASS, ground));
        case 6; return over(m.BLUE, ground);
        case;   return ifx solid then over(.{0, 255, 0, 255}, behind) else over(GREEN_GLASS, behind);
    }
}

draw_panes :: (color: m.Color, cleared_twice: bool) {
    succeed("begin_drawing", #code m.begin_drawing());
    if cleared_twice {
        m.clear_background(m.WHITE);
        m.draw_circle(CELL, CELL, CELL, m.GOLD);
    }
    m.clear_background(color);
    box :: (cell: s64, color: m.Color) { m.draw_rectangle(0, cell * CELL, WIDTH, CELL, color); }
    box(1, m.RED);
    box(2, RED_GLASS);
    m.begin_texture_mode(pane);
    m.clear_background(m.BLANK);
    m.draw_rectangle(0, 0, WIDTH, CELL, RED_GLASS);
    m.end_texture_mode();
    m.draw_texture(pane.texture, 0, 3 * CELL, m.WHITE);
    m.draw_triangle(.{0, 4 * CELL}, .{0, 5 * CELL}, .{2 * WIDTH, 4 * CELL}, RED_GLASS);
    m.draw_triangle(.{2 * WIDTH, 4 * CELL}, .{0, 5 * CELL}, .{2 * WIDTH, 5 * CELL}, RED_GLASS);
    box(5, RED_GLASS);
    box(5, RED_GLASS);
    draw_board();
    m.begin_scissor_mode(0, 7 * CELL, WIDTH, CELL);
    m.clear_background(m.BLANK);
    m.clear_background(GREEN_GLASS);
    m.end_scissor_mode();
    succeed("end_drawing", #code m.end_drawing());
    reset_temporary_storage();
}

draw_board :: () {
    width, height := cast(float32) m.get_screen_width(), cast(float32) m.get_screen_height();
    succeed("begin_mode_3d", #code m.begin_mode_3d(.{
        position = .{width / 2, -height / 2, 100}, target = .{width / 2, -height / 2, 0}, up = .{0, 1, 0}, fovy = height, projection = .ORTHOGRAPHIC
    }));
    succeed("draw_cube", #code m.draw_cube(m.Vector3.{CELL, -6.5 * CELL, 0}, WIDTH, CELL, 10, m.BLUE));
    succeed("end_mode_3d", #code m.end_mode_3d());
}

expect_panes :: (action: string, clear_color: m.Color, cleared_twice := false, solid := false) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        draw_panes(clear_color, cleared_twice);
        wrong := wrong_pane(clear_color, solid);
        if !wrong break;
        check(Win.GetTickCount64() < deadline, "%: %", action, wrong);
    }
    print("PASS % on %%\n", action, clear_color, ifx cleared_twice then ", cleared twice" else "");
}

wrong_pane :: (clear_color: m.Color, solid: bool) -> string {
    BLACK: Rgb : .[0, 0, 0];
    for half: 0..1 {
        behind := ifx solid then BLACK else backdrop[half];
        ground := over(clear_color, behind);
        for cell: 0..HEIGHT / CELL - 1 {
            expected := shown_cell(cell, ground, behind, solid);
            shown := screen_color(half, cell);
            for expected if Math.abs(it - shown[it_index]) > 2 return tprint("half %, cell % shows %, expected %", half, cell, shown, expected);
        }
    }
    return "";
}

expect_read_colors :: () {
    draw_panes(m.BLANK, false);
    image, error := m.load_image_from_screen();
    check(!error, "load_image_from_screen: %", error);
    defer m.unload_image(image);
    for expected: m.Color.[.{0, 0, 0, 255}, .{m.RED.r, m.RED.g, m.RED.b, 255}, .{128, 0, 0, 255}] {
        color := m.get_image_color(image, CELL, it_index * CELL + CELL / 2);
        check(color.r == expected.r && color.g == expected.g && color.b == expected.b && color.a == 255,
              "load_image_from_screen: cell % is %, expected %", it_index, color, expected);
    }
    print("PASS read colors\n");
}

expect_only_at_start :: (action: string) {
    transparent := m.is_window_state(.WINDOW_TRANSPARENT);
    change := ifx transparent then m.clear_window_state else m.set_window_state;
    ok, error := change(.WINDOW_TRANSPARENT);
    check(!ok, "%: an open window took the change", action);
    check(error == COUNTS_FROM_THE_START, "%: changing WINDOW_TRANSPARENT returned '%'", action, error);
    check(m.is_window_state(.WINDOW_TRANSPARENT) == transparent, "%: a refused call changed the state", action);
}

open :: (transparent: bool, expected_log := "") {
    log_lines.count = 0;
    m.set_trace_log_callback(keep_line);
    open_window(WIDTH, HEIGHT);
    m.set_trace_log_callback(null);
    if expected_log check(log_lines.count == 1 && log_lines[0] == expected_log, "init_window wrote %, expected '%'", log_lines, expected_log);
    else check(log_lines.count == 0, "init_window wrote %", log_lines);
    check(m.is_window_state(.WINDOW_TRANSPARENT) == transparent, "WINDOW_TRANSPARENT is %", m.is_window_state(.WINDOW_TRANSPARENT));
    succeed("set_window_position", #code m.set_window_position(corner.x, corner.y));
    if m.renderer_info().backend != .VULKAN return;
    error: string;
    pane, error = m.load_render_texture(WIDTH, CELL);
    check(!error, error);
}

expect_all :: (action: string) {
    expect_panes(action, m.BLANK);
    expect_panes(action, GREEN_GLASS);
    expect_panes(action, GREEN_GLASS, cleared_twice = true);
}

check_transparent :: () {
    m.set_config_flags(.WINDOW_TRANSPARENT);
    open(transparent = true);
    expect_all("opened");
    expect_panes("opened", m.DARKGRAY);
    expect_read_colors();
    expect_only_at_start("transparent");
    succeed("set_window_size", #code m.set_window_size(WIDTH + 30, HEIGHT + 50));
    expect_all("resized");
    succeed("clear_window_state", #code m.clear_window_state(.VSYNC_HINT));
    expect_all("without synchronization");
    succeed("set_window_state", #code m.set_window_state(.VSYNC_HINT));
    expect_all("synchronized again");
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_all("fullscreen");
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_all("after fullscreen");
    succeed("set_window_title", #code m.set_window_title(title));
    expect_all("with a new title");
    succeed("set_window_state", #code m.set_window_state(.WINDOW_MOUSE_PASSTHROUGH));
    expect_all("with the mouse passing through");
    succeed("clear_window_state", #code m.clear_window_state(.WINDOW_MOUSE_PASSTHROUGH | .WINDOW_UNDECORATED));
    succeed("set_window_position", #code m.set_window_position(corner.x, corner.y));
    expect_all("with a frame");
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    expect_all("fullscreen without the frame");
    succeed("toggle_fullscreen", #code m.toggle_fullscreen());
    succeed("set_window_state", #code m.set_window_state(.WINDOW_UNDECORATED));
    succeed("set_window_position", #code m.set_window_position(corner.x, corner.y));
    expect_all("without the frame");
    m.close_window();

    m.set_config_flags(.MSAA_4X_HINT);
    open(transparent = true);
    expect_all("opened again with four samples");
    m.close_window();
    succeed("clear_window_state without a window", #code m.clear_window_state(.WINDOW_TRANSPARENT | .MSAA_4X_HINT));
}

check_solid :: () {
    open(transparent = false);
    expect_panes("solid", m.BLANK, solid = true);
    expect_only_at_start("solid");
    m.close_window();
}

check_direct3d_12 :: () {
    m.set_config_flags(.WINDOW_TRANSPARENT);
    open(transparent = false, "init_window() opens the window without WINDOW_TRANSPARENT. Direct3D 12 does not support this yet.");
    expect_picture("Direct3D 12");
    expect_only_at_start("Direct3D 12");
    m.close_window();
}

main :: () {
    title = sprint("mrknlib transparent window %", Win.GetCurrentProcessId());
    area := monitor_area(Win.MonitorFromPoint(.{}, .MONITOR_DEFAULTTOPRIMARY));
    corner = .{area.x, area.y};
    m.set_config_flags(.WINDOW_UNDECORATED | .WINDOW_TOPMOST);
    if m.renderer_info().backend == .VULKAN {
        open_backdrop();
        check_transparent();
        check_solid();
    } else check_direct3d_12();
    print("PASS transparent window\n");
}
