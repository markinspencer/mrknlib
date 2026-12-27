#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
Raylib :: #import "Extensions/Raylib";
capture :: #import,dir "capture";

TITLE :: "mrknlib shapes like raylib";
COLUMNS :: 9;
ROWS :: 5;
CELL :: 100;
WIDTH :: COLUMNS * CELL;
HEIGHT :: ROWS * CELL;
INK :: Raylib.Color.{255, 255, 255, 255};
PICTURE :: Color.[RED, GREEN, BLUE, YELLOW];

expected: [] Color;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

raylib :: (point: Vector2) -> Raylib.Vector2 {
    return .{point.x, point.y};
}

raylib :: (rec: Rectangle) -> Raylib.Rectangle {
    return .{rec.x, rec.y, rec.width, rec.height};
}

spot :: (column: s64, row: s64, x: float32, y: float32) -> Vector2 {
    return .{cast(float32) (column * CELL) + x, cast(float32) (row * CELL) + y};
}

frame_at :: (column: s64, row: s64, x: float32, y: float32, width: float32, height: float32) -> Rectangle {
    corner := spot(column, row, x, y);
    return .{corner.x, corner.y, width, height};
}

compare :: (theirs: Code, ours: Code, caller := #scope_caller) #expand {
    if caller.with_raylib {
        #insert theirs;
    } else {
        ok, error := #insert ours;
        check(ok, error);
    }
}

draw_filled :: (with_raylib: bool, row: s64) {
    fan := Vector2.[spot(0, row, 24, 22), spot(0, row, 24, 78), spot(0, row, 78, 78), spot(0, row, 78, 22)];
    compare(#code Raylib.DrawTriangleFan(cast(*Raylib.Vector2) fan.data, 4, INK), #code draw_triangle_fan(fan, WHITE));
    center := spot(1, row, 50, 50);
    compare(#code Raylib.DrawPoly(raylib(center), 5, 34, 0, INK), #code draw_poly(center, 5, 34, 0, WHITE));
    rec := frame_at(2, row, 16.375, 20.875, 68, 58);
    compare(#code Raylib.DrawRectangleRounded(raylib(rec), 0.5, 4, INK), #code draw_rectangle_rounded(rec, 0.5, 4, WHITE));
    center = spot(3, row, 50, 50);
    compare(#code Raylib.DrawCircleSector(raylib(center), 34, 0, 270, 7, INK), #code draw_circle_sector(center, 34, 0, 270, 7, WHITE));
    center = spot(4, row, 50, 50);
    compare(#code Raylib.DrawRing(raylib(center), 15, 34, 0, 270, 7, INK), #code draw_ring(center, 15, 34, 0, 270, 7, WHITE));
    center = spot(5, row, 50, 50);
    compare(#code Raylib.DrawCircleV(raylib(center), 34, INK), #code draw_circle(center, 34, WHITE));
    rec = frame_at(6, row, 16, 21, 68, 58);
    compare(#code Raylib.DrawRectangleRec(raylib(rec), INK), #code draw_rectangle(rec, WHITE));
    a, b, c := spot(7, row, 50, 15), spot(7, row, 15, 80), spot(7, row, 85, 70);
    compare(#code Raylib.DrawTriangle(raylib(a), raylib(b), raylib(c), INK), #code draw_triangle(a, b, c, WHITE));
    center = spot(8, row, 50, 50);
    compare(#code Raylib.DrawPoly(raylib(center), 9, 34, 20, INK), #code draw_poly(center, 9, 34, 20, WHITE));
}

draw_outlines :: (with_raylib: bool, row: s64, thick: float32) {
    a, b, c := spot(0, row, 23, 18), spot(0, row, 23, 78), spot(0, row, 78, 78);
    compare(#code Raylib.DrawTriangleLinesEx(raylib(a), raylib(b), raylib(c), thick, INK),
            #code draw_triangle_lines(a, b, c, thick, WHITE));
    rec := frame_at(1, row, 16.375, 20.75, 68, 58);
    compare(#code Raylib.DrawRectangleLinesEx(raylib(rec), thick, INK), #code draw_rectangle_lines(rec, thick, WHITE));
    rec = frame_at(2, row, 16.25, 20.625, 68, 58);
    compare(#code Raylib.DrawRectangleRoundedLinesEx(raylib(rec), 0.6, 4, thick, INK),
            #code draw_rectangle_rounded_lines(rec, 0.6, 4, thick, WHITE));
    center := spot(3, row, 50, 50);
    compare(#code Raylib.DrawPolyLinesEx(raylib(center), 5, 33, 0, thick, INK), #code draw_poly_lines(center, 5, 33, 0, thick, WHITE));
    center = spot(4, row, 50.25, 50.25);
    compare(#code Raylib.DrawCircleSectorLinesEx(raylib(center), 32.25, 0, 270, 8, thick, INK),
            #code draw_circle_sector_lines(center, 32.25, 0, 270, 8, thick, WHITE));
    center = spot(5, row, 50.25, 49.875);
    compare(#code Raylib.DrawCircleSectorLinesEx(raylib(center), 34, 0, 360, 12, thick, INK),
            #code draw_circle_sector_lines(center, 34, 0, 360, 12, thick, WHITE));
    center = spot(6, row, 49.75, 49.875);
    compare(#code Raylib.DrawRingLinesEx(raylib(center), 12.25, 36, 0, 270, 8, thick, INK),
            #code draw_ring_lines(center, 12.25, 36, 0, 270, 8, thick, WHITE));
    center = spot(7, row, 50, 50);
    compare(#code Raylib.DrawEllipseLinesEx(raylib(center), 34, 25, thick, INK), #code draw_ellipse_lines(center, 34, 25, thick, WHITE));
    center = spot(8, row, 50, 50);
    compare(#code Raylib.DrawCircleSectorLinesEx(raylib(center), 34, 40, 240, 8, thick, INK),
            #code draw_circle_sector_lines(center, 34, 40, 240, 8, thick, WHITE));
}

draw_others :: (with_raylib: bool, row: s64) {
    rec := frame_at(0, row, 16, 21, 68, 58);
    compare(#code Raylib.DrawRectangleLines(xx rec.x, xx rec.y, 68, 58, INK), #code draw_rectangle_lines(xx rec.x, xx rec.y, 68, 58, WHITE));
    rec = frame_at(1, row, 16, 21, 68, 58);
    compare(#code Raylib.DrawRectangleRoundedLines(raylib(rec), 0, 4, INK), #code draw_rectangle_rounded_lines(rec, 0, 4, WHITE));
    rec = frame_at(2, row, 16, 21, 68, 58);
    compare(#code Raylib.DrawRectangleRoundedLinesEx(raylib(rec), 0.1, 6, 11, INK),
            #code draw_rectangle_rounded_lines(rec, 0.1, 6, 11, WHITE));
    curve := Vector2.[spot(3, row, 12, 69), spot(3, row, 25, 26), spot(3, row, 37, 56), spot(3, row, 50, 26),
                      spot(3, row, 64, 42), spot(3, row, 72, 69), spot(3, row, 88, 36)];
    compare(#code Raylib.DrawSplineBasis(cast(*Raylib.Vector2) curve.data, 7, 9, INK), #code draw_spline_basis(curve, 9, WHITE));
    for * curve it.x += CELL;
    compare(#code Raylib.DrawSplineCatmullRom(cast(*Raylib.Vector2) curve.data, 7, 9, INK),
            #code draw_spline_catmull_rom(curve, 9, WHITE));
    back := Vector2.[spot(5, row, 15, 25), spot(5, row, 80, 25), spot(5, row, 25, 25)];
    compare(#code Raylib.DrawSplineLinear(cast(*Raylib.Vector2) back.data, 3, 8, INK), #code draw_spline_linear(back, 8, WHITE));
    center := spot(6, row, 50, 50);
    compare(#code Raylib.DrawCircleSectorLinesEx(raylib(center), 32, 0, 30, 0, 8, INK),
            #code draw_circle_sector_lines(center, 32, 0, 30, 0, 8, WHITE));
    center = spot(7, row, 50, 50);
    compare(#code Raylib.DrawRingLinesEx(raylib(center), 14, 34, 350, 0, 8, -7, INK),
            #code draw_ring_lines(center, 14, 34, 350, 0, 8, -7, WHITE));
    center = spot(8, row, 49.875, 49.75);
    compare(#code Raylib.DrawCircleSectorLinesEx(raylib(center), 34.375, 0, 360, 30, 6, INK),
            #code draw_circle_sector_lines(center, 34.375, 0, 360, 30, 6, WHITE));
}

draw_shapes :: (with_raylib: bool) {
    draw_filled(with_raylib, 0);
    draw_outlines(with_raylib, 1, 6);
    draw_outlines(with_raylib, 2, -6);
    draw_outlines(with_raylib, 3, 40);
    draw_others(with_raylib, 4);
}

draw_with_raylib :: () {
    picture := PICTURE;
    image := Raylib.Image.{data = picture.data, width = 2, height = 2, mipmaps = 1,
                           format = xx Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
    texture := Raylib.LoadTextureFromImage(image);
    defer Raylib.UnloadTexture(texture);
    target := Raylib.LoadRenderTexture(WIDTH, HEIGHT);
    defer Raylib.UnloadRenderTexture(target);
    Raylib.SetShapesTexture(texture, .{0, 0, 2, 2});
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(.{0, 0, 0, 255});
    draw_shapes(with_raylib = true);
    Raylib.EndTextureMode();

    result := Raylib.LoadImageFromTexture(target.texture);
    defer Raylib.UnloadImage(result);
    check(result.data != null && result.width == WIDTH && result.height == HEIGHT, "read raylib's picture");
    expected = NewArray(WIDTH * HEIGHT, Color);
    for y: 0..HEIGHT - 1 {
        row := cast(*Color) result.data + (HEIGHT - 1 - y) * WIDTH;
        memcpy(*expected[y * WIDTH], row, WIDTH * size_of(Color));
    }
}

pixels :: (x: s64, y: s64) -> [3] u8 {
    color := expected[y * WIDTH + x];
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: shapes-raylib.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(WIDTH, HEIGHT, "raylib reference");
    check(Raylib.IsWindowReady(), "open raylib's hidden window");
    draw_with_raylib();

    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    texels := PICTURE;
    texture:, error = load_texture_from_image(.{data = .{size_of(type_of(texels)), cast(*u8) texels.data}, width = 2, height = 2});
    check(is_texture_valid(texture), error);
    ok, error = set_shapes_texture(texture, .{0, 0, 2, 2});
    check(ok, error);
    for 1..3 {
        begin_drawing();
        clear_background(BLACK);
        draw_shapes(with_raylib = false);
        ok, error = end_drawing();
        check(ok, error);
    }
    file := tprint("%/shapes-raylib.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, pixels), file);
    close_window();
    print("PASS shapes like raylib\n");
}
