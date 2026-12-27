#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib clipping";
WIDTH :: 320;
HEIGHT :: 200;
PANEL :: Color.{40, 60, 90, 255};
F_ROWS :: u8.[0, 0xfc, 0x80, 0x80, 0xf8, 0x80, 0x80, 0x80, 0, 0];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

start_clip :: (x: s32, y: s32, width: s32, height: s32) {
    ok, error := begin_scissor_mode(x, y, width, height);
    check(ok, error);
}

finish_clip :: () {
    ok, error := end_scissor_mode();
    check(ok, error);
}

draw_through_a_clip :: (texture: Texture2D) {
    start_clip(20, 20, 60, 50);
    ok, error := draw_rectangle(0, 0, 40, 200, RED);
    check(ok, error);
    ok, error = draw_circle(50, 45, 25, GREEN);
    check(ok, error);
    ok, error = draw_texture(texture, .{0, 0, 1, 1}, .{70, 0, 30, 200}, .{}, 0);
    check(ok, error);
    ok, error = draw_text(get_font_default(), "F", .{38, 10}, 20, 0, WHITE);
    check(ok, error);
    ok, error = draw_line(.{0, 65}, .{320, 65}, 4, ORANGE);
    check(ok, error);
    finish_clip();
}

ignore_the_camera :: () {
    ok, error := begin_mode_2d(.{offset = .{0, 0}, target = .{1000, 1000}, zoom = 2, rotation = 90});
    check(ok, error);
    start_clip(100, 20, 40, 50);
    ok, error = draw_rectangle(0, 0, 4000, 4000, VIOLET);
    check(ok, error);
    ok, error = end_mode_2d();
    check(ok, error);
    ok, error = draw_rectangle(100, 60, 200, 200, SKYBLUE);
    check(ok, error);
    finish_clip();
}

clear_in_a_clip :: () {
    start_clip(160, 20, 40, 50);
    ok, error := clear_background(GOLD);
    check(ok, error);
    ok, error = begin_scissor_mode(0, 0, WIDTH, HEIGHT);
    check_rejected(ok, error, "Call end_scissor_mode() before starting another clip.");
    ok, error = begin_3d(.{position = .{0, 0, 5}});
    check_rejected(ok, error, "Call end_scissor_mode() before begin_3d().");
    ok, error = draw_rectangle(180, 0, 200, 40, MAROON);
    check(ok, error);
    finish_clip();
    ok, error = end_scissor_mode();
    check_rejected(ok, error, "Call begin_scissor_mode() before end_scissor_mode().");
}

draw_nothing_in_an_empty_clip :: () {
    for area: ([4] s32).[.[220, 20, 0, 50], .[220, 20, 40, 0], .[-50, -50, 20, 20], .[WIDTH, 0, 50, 50]] {
        start_clip(area[0], area[1], area[2], area[3]);
        ok, error := draw_rectangle(0, 0, WIDTH, HEIGHT, MAGENTA);
        check(ok, error);
        ok, error = clear_background(MAGENTA);
        check(ok, error);
        finish_clip();
    }
    ok, error := begin_scissor_mode(0, 0, -1, 10);
    check_rejected(ok, error, "The width and height of a clip cannot be negative.");
}

reach_past_the_edges :: () {
    for area: ([4] s32).[.[280, -100, 1000, 150], .[-1000000000, -2000000000, 1000000020, 2000000010]] {
        start_clip(area[0], area[1], area[2], area[3]);
        ok, error := draw_rectangle(0, 0, WIDTH, HEIGHT, LIME);
        check(ok, error);
        finish_clip();
    }
}

draw_a_target_inside_a_clip :: (target: RenderTexture2D) {
    start_clip(20, 90, 120, 100);
    ok, error := begin_texture_mode(target);
    check(ok, error);
    ok, error = clear_background(MAROON);
    check(ok, error);
    start_clip(10, 5, 20, 30);
    ok, error = clear_background(.{0, 0, 255, 85});
    check(ok, error);
    ok, error = draw_rectangle(20, 0, 40, 20, WHITE);
    check(ok, error);
    ok, error = end_texture_mode();
    check_rejected(ok, error, "Call end_scissor_mode() before end_texture_mode().");
    finish_clip();
    ok, error = draw_rectangle(36, 36, 4, 4, GOLD);
    check(ok, error);
    ok, error = end_texture_mode();
    check(ok, error);
    ok, error = draw_texture(target.texture, .{0, 0, 40, 40}, .{10, 80, 160, 160}, .{}, 0);
    check(ok, error);
    finish_clip();
    ok, error = draw_texture(target.texture, .{160, 100}, 0, 2);
    check(ok, error);
}

in_letter :: (x: float64, y: float64) -> bool {
    if x < 0 || y < 0 || x >= 6 || y >= 10 return false;
    return (F_ROWS[cast(s64) y] & (0x80 >> cast(s64) x)) != 0;
}

target_color :: (x: float64, y: float64) -> Color {
    if x >= 36 && y >= 36 return GOLD;
    if x < 10 || x >= 30 || y < 5 || y >= 35 return MAROON;
    if x >= 20 && y < 20 return WHITE;
    third_of_blue_over_panel :: Color.{27, 40, 145, 255};
    return third_of_blue_over_panel;
}

expected_color :: (column: s64, row: s64) -> Color {
    x, y := cast(float64) column + 0.5, cast(float64) row + 0.5;
    inside :: (left: float64, top: float64, width: float64, height: float64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    if inside(20, 20, 60, 50) {
        if y >= 63 && y < 67 return ORANGE;
        if in_letter((x - 38) / 2, (y - 10) / 2) return WHITE;
        if x >= 70 return BLUE;
        if (x - 50) * (x - 50) + (y - 45) * (y - 45) < 25 * 25 return GREEN;
        return ifx x < 40 then RED else PANEL;
    }
    if inside(100, 20, 40, 50) return ifx y >= 60 then SKYBLUE else VIOLET;
    if inside(160, 20, 40, 50) return ifx x >= 180 && y < 40 then MAROON else GOLD;
    if inside(280, 0, 40, 50) || inside(0, 0, 20, 10) return LIME;
    if inside(20, 90, 120, 100) return target_color((x - 10) / 4, (y - 80) / 4);
    if inside(160, 100, 80, 80) return target_color((x - 160) / 2, (y - 100) / 2);
    return PANEL;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := expected_color(x, y);
    return .[color.r, color.g, color.b];
}

leave_clip_open :: () {
    begin_drawing();
    clear_background(MAGENTA);
    start_clip(0, 0, 10, 10);
    ok, error := end_drawing();
    check_rejected(ok, error, "Frame discarded. Call end_scissor_mode() before the frame ends.");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: clipping.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := begin_scissor_mode(0, 0, 10, 10);
    check_rejected(ok, error, "Call begin_drawing() before begin_scissor_mode().");
    ok, error = init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    blue := BLUE;
    texture:, error = load_texture_from_image(.{data = .{4, cast(*u8) *blue}, width = 1, height = 1});
    check(is_texture_valid(texture), error);
    target:, error = load_render_texture(40, 40);
    check(is_render_texture_valid(target), error);

    for 1..3 {
        begin_drawing();
        start_clip(0, 0, WIDTH, HEIGHT / 2);
        ok, error = clear_background(MAGENTA);
        check(ok, error);
        finish_clip();
        clear_background(PANEL);
        draw_through_a_clip(texture);
        ignore_the_camera();
        clear_in_a_clip();
        draw_nothing_in_an_empty_clip();
        reach_past_the_edges();
        draw_a_target_inside_a_clip(target);
        ok, error = end_drawing();
        check(ok, error);
        leave_clip_open();
    }
    file := tprint("%/clipping.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    print("PASS clipping\n");
}
