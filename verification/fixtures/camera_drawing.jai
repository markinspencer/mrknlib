#import "Basic";
#import "mrknlib";
Math :: #import "Math";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib camera drawing";
WIDTH :: 360;
HEIGHT :: 280;
SCORE_HEIGHT :: 12;
MIDDLE :: Vector2.{180, 140};
FAR_AWAY :: Vector2.{10000, -5000};
THREE_FOUR_FIVE :: 36.8699;
PAPER :: Color.{12, 18, 30, 255};
CORNERS :: Color.[RED, GREEN, BLUE, GOLD];
F_ROWS :: u8.[0, 0xfc, 0x80, 0x80, 0xf8, 0x80, 0x80, 0x80, 0, 0];

CAMERAS :: Camera2D.[
    .{offset = MIDDLE, target = FAR_AWAY, zoom = 2},
    .{offset = MIDDLE, target = FAR_AWAY, zoom = 2, rotation = THREE_FOUR_FIVE},
    .{offset = MIDDLE, target = FAR_AWAY, zoom = 1, rotation = 90},
    .{offset = MIDDLE, target = FAR_AWAY, zoom = -2},
];

shown: Camera2D;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

world :: (x: float32, y: float32) -> Vector2 {
    return .{FAR_AWAY.x + x, FAR_AWAY.y + y};
}

world :: (x: float32, y: float32, width: float32, height: float32) -> Rectangle {
    return .{FAR_AWAY.x + x, FAR_AWAY.y + y, width, height};
}

fill_target :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
    clear_background(SKYBLUE);
    ok, error = draw_rectangle(0, 0, 8, 16, MAROON);
    check(ok, error);
    ok, error = begin_mode_2d(.{zoom = 100});
    check(ok, error);
    ok, error = end_texture_mode();
    check_rejected(ok, error, "Call end_mode_2d() before end_texture_mode().");
    ok, error = end_mode_2d();
    check(ok, error);
    ok, error = end_texture_mode();
    check(ok, error);
}

draw_world :: (texture: Texture2D, target: RenderTexture2D) {
    ok, error := draw_rectangle(world(-45, -45, 30, 20), RED);
    check(ok, error);
    fill_target(target);
    ok, error = draw_texture(target.texture, world(-10, -45));
    check(ok, error);
    ok, error = draw_rectangle(world(25, -35, 24, 8), .{12, 4}, 90, BLUE);
    check(ok, error);
    ok, error = draw_pixel(world(40, -40), WHITE);
    check(ok, error);
    ok, error = draw_texture(texture, .{0, 0, 2, 2}, world(-45, -15, 20, 20), .{}, 0);
    check(ok, error);
    ok, error = draw_text(get_font_default(), "F", world(-15, -15), 20, 0, WHITE);
    check(ok, error);
    ok, error = draw_circle(world(12, -5), 10, GREEN);
    check(ok, error);
    ok, error = draw_circle_lines(world(36, -5), 10, 3, ORANGE);
    check(ok, error);
    ok, error = draw_circle_lines(world(-35, 22), 10, VIOLET);
    check(ok, error);
    ok, error = draw_line(world(-10, 20), world(40, 20), 4, PURPLE);
    check(ok, error);
    ok, error = draw_line(world(-20, 35), world(40, 35), LIME);
    check(ok, error);
    ok, error = draw_rectangle(10, 20, 100, 100, MAGENTA);
    check(ok, error);
}

draw_score :: () {
    ok, error := draw_rectangle(0, 0, WIDTH, SCORE_HEIGHT, GOLD);
    check(ok, error);
    ok, error = draw_text("F", 3, 1, 10, BLACK);
    check(ok, error);
}

in_letter :: (x: float64, y: float64) -> bool {
    if x < 0 || y < 0 || x >= 6 || y >= 10 return false;
    return (F_ROWS[cast(s64) y] & (0x80 >> cast(s64) x)) != 0;
}

on_screen :: (x: float64, y: float64) -> float64, float64 {
    angle := shown.rotation * Math.PI64 / 180;
    across := (x * Math.cos(angle) - y * Math.sin(angle)) * shown.zoom;
    down := (x * Math.sin(angle) + y * Math.cos(angle)) * shown.zoom;
    return MIDDLE.x + across, MIDDLE.y + down;
}

on_thin_line :: (x: float64, y: float64) -> bool {
    start: [2] float64;
    end: [2] float64;
    start[0], start[1] = on_screen(-20, 35);
    end[0], end[1] = on_screen(40, 35);
    point := float64.[x, y];
    major := ifx Math.abs(end[0] - start[0]) >= Math.abs(end[1] - start[1]) then 0 else 1;
    along := (point[major] - start[major]) / (end[major] - start[major]);
    if along < 0 || along >= 1 return false;
    middle := start[1 - major] + (end[1 - major] - start[1 - major]) * along;
    return Math.floor(middle + 0.001) == Math.floor(point[1 - major]);
}

expected_color :: (pixel_x: s64, pixel_y: s64) -> Color {
    screen_x, screen_y := cast(float64) pixel_x + 0.5, cast(float64) pixel_y + 0.5;
    if pixel_y < SCORE_HEIGHT return ifx in_letter(screen_x - 3, screen_y - 1) then BLACK else GOLD;

    angle := shown.rotation * Math.PI64 / 180;
    across, down := (screen_x - MIDDLE.x) / shown.zoom, (screen_y - MIDDLE.y) / shown.zoom;
    x := across * Math.cos(angle) + down * Math.sin(angle);
    y := down * Math.cos(angle) - across * Math.sin(angle);
    inside :: (left: float64, top: float64, width: float64, height: float64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    away :: (center_x: float64, center_y: float64) -> float64 #expand {
        return Math.sqrt((x - center_x) * (x - center_x) + (y - center_y) * (y - center_y));
    }

    if on_thin_line(screen_x, screen_y) return LIME;
    if inside(-45, -45, 30, 20) return RED;
    if inside(-10, -45, 16, 16) return ifx x < -2 then MAROON else SKYBLUE;
    if inside(21, -47, 8, 24) return BLUE;
    if inside(40, -40, 1, 1) return WHITE;
    if inside(-45, -15, 20, 20) return CORNERS[(cast(s64) (y >= -5)) * 2 + cast(s64) (x >= -35)];
    if in_letter((x + 15) / 2, (y + 15) / 2) return WHITE;
    if away(12, -5) < 10 return GREEN;
    if away(36, -5) >= 7 && away(36, -5) < 10 return ORANGE;
    if Math.abs(away(-35, 22) - 10) * Math.abs(shown.zoom) < 0.5 return VIOLET;
    if inside(-10, 18, 50, 4) return PURPLE;
    return PAPER;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := expected_color(x, y);
    return .[color.r, color.g, color.b];
}

check_rejections :: () {
    camera := shown;
    camera.target.x = Math.FLOAT32_NAN;
    ok, error := begin_mode_2d(camera);
    check_rejected(ok, error, "The offset, target, rotation and zoom of a camera must be finite.");
    ok, error = end_mode_2d();
    check_rejected(ok, error, "Call begin_mode_2d() before end_mode_2d().");
}

check_rejections_inside :: () {
    ok, error := begin_mode_2d(.{});
    check_rejected(ok, error, "Call end_mode_2d() before starting another camera.");
    ok, error = begin_mode_3d(.{position = .{0, 0, 5}});
    check_rejected(ok, error, "Call end_mode_2d() before begin_mode_3d().");
}

leave_camera_open :: () {
    begin_drawing();
    clear_background(MAGENTA);
    ok, error := begin_mode_2d(.{zoom = 100});
    check(ok, error);
    ok, error = end_drawing();
    check_rejected(ok, error, "Frame discarded. Call end_mode_2d() before the frame ends.");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: camera-drawing.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := begin_mode_2d(.{});
    check_rejected(ok, error, "Call begin_drawing() before begin_mode_2d().");
    ok, error = init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    corners := CORNERS;
    texture:, error = load_texture_from_image(.{data = .{size_of(type_of(corners)), cast(*u8) corners.data}, width = 2, height = 2});
    check(is_texture_valid(texture), error);
    target:, error = load_render_texture(16, 16);
    check(is_render_texture_valid(target), error);

    for camera, number: CAMERAS {
        shown = camera;
        for 1..3 {
            begin_drawing();
            clear_background(PAPER);
            check_rejections();
            ok, error = begin_mode_2d(camera);
            check(ok, error);
            check_rejections_inside();
            draw_world(texture, target);
            ok, error = end_mode_2d();
            check(ok, error);
            draw_score();
            ok, error = end_drawing();
            check(ok, error);
        }
        file := tprint("%/camera-%.bmp", args[1], number + 1);
        check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
        leave_camera_open();
    }
    close_window();
    print("PASS camera drawing\n");
}
