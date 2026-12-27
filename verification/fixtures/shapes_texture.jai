#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

#load "renderer_check.jai";
#load "unusable_numbers.jai";

TITLE :: "mrknlib shapes texture";
WIDTH :: 320;
HEIGHT :: 200;
PANEL :: Color.{20, 30, 40, 255};
PICTURE :: Rectangle.{0, 0, 4, 4};
MIRRORED :: Rectangle.{4, 0, -4, 4};
RED_OVER_BLUE :: Rectangle.{0, 0, 2, 4};
GRAY_CELL :: Rectangle.{4, 0, 4, 4};
GRAY_LEVEL :: 51;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

use :: (texture: Texture2D, source: Rectangle) {
    ok, error := set_shapes_texture(texture, source);
    check(ok, error);
    kept, region := get_shapes_texture(), get_shapes_texture_rectangle();
    check(kept.id == texture.id && region.x == source.x && region.y == source.y &&
          region.width == source.width && region.height == source.height, "return the shapes texture that was set");
}

use_plain_shapes :: () {
    ok, error := set_shapes_texture(.{}, .{});
    check(ok, error);
    region := get_shapes_texture_rectangle();
    check(!get_shapes_texture().id && region.width == 1 && region.height == 1, "return raylib's plain texture rectangle");
}

create_atlas :: () -> Texture2D {
    gray := Color.{GRAY_LEVEL, GRAY_LEVEL, GRAY_LEVEL, 255};
    texels: [4 * 8] Color;
    for *texel, index: texels {
        x, y := index % 8, index / 8;
        texel.* = ifx x >= 4 then gray else quarter(xx x / 4.0, xx y / 4.0);
    }
    atlas, error := load_texture_from_image(.{data = .{size_of(type_of(texels)), cast(*u8) texels.data}, width = 8, height = 4});
    check(is_texture_valid(atlas), error);
    return atlas;
}

quarter :: (across: float64, down: float64) -> Color {
    if down < 0.5 return ifx across < 0.5 then RED else GREEN;
    return ifx across < 0.5 then BLUE else YELLOW;
}

draw_textured_shapes :: (atlas: Texture2D) {
    use(atlas, PICTURE);
    draw_rectangle(10, 10, 40, 40, WHITE);
    draw_triangle(.{60, 10}, .{60, 50}, .{99, 50}, WHITE);
    draw_rectangle(.{110, 10, 40, 40}, .{0, 40}, 90, WHITE);
    draw_circle_sector(.{230, 30}, 20.5, 0, 360, 4, WHITE);
    begin_mode_2d(.{offset = .{260, 10}, zoom = 40});
    draw_pixel(0, 0, WHITE);
    end_mode_2d();

    use(atlas, MIRRORED);
    draw_rectangle(10, 60, 40, 40, WHITE);
    use(atlas, RED_OVER_BLUE);
    draw_ring(.{85, 84}, 5.5, 25.5, 0, 360, 4, WHITE);
}

draw_gray_shapes :: (atlas: Texture2D) {
    use(atlas, GRAY_CELL);
    draw_circle(140, 90, 20, WHITE);
    draw_circle_lines(.{190, 90}, 20, 8, WHITE);
    draw_rectangle_gradient(.{220, 70, 40, 40}, GREEN, GREEN, GREEN, GREEN);
    draw_rectangle_lines(.{270, 70, 40, 40}, 10, WHITE);
}

draw_what_stays_plain :: (atlas: Texture2D) {
    draw_line(.{10, 125}, .{50, 125}, 10, WHITE);
    draw_line(10, 135, 50, 135, WHITE);
    draw_ellipse(80, 130, 20, 20, WHITE);
    draw_triangle_strip(.[.{110, 110}, .{110, 150}, .{150, 110}, .{150, 150}], WHITE);
    draw_circle_gradient(.{180, 130}, 20, WHITE, WHITE);
    draw_spline_linear(.[.{210, 130}, .{250, 130}], 40, WHITE);
    draw_text(get_font_default(), "_", .{260, 110}, 100, 0, WHITE);
    draw_texture(atlas, PICTURE, .{10, 160, 30, 30}, .{}, 0);
}

draw_with_other_textures :: () {
    pixels := Color.[RED];
    released, error := load_texture_from_image(.{data = .{4, cast(*u8) pixels.data}, width = 1, height = 1});
    check(is_texture_valid(released), error);
    use(released, .{0, 0, 1, 1});
    draw_rectangle(50, 160, 15, 30, WHITE);
    ok:, error = unload_texture(released);
    check(ok, error);
    draw_rectangle(65, 160, 15, 30, WHITE);
    check(!get_shapes_texture().id, "forget the released shapes texture");

    target:, error = load_render_texture(2, 2);
    check(is_render_texture_valid(target), error);
    ok, error = set_shapes_texture(target.texture, .{0, 0, 2, 2});
    check_rejected(ok, error, "This render texture has no contents. Draw into it after begin_texture_mode() first.");
    begin_texture_mode(target);
    clear_background(MAROON);
    ok, error = set_shapes_texture(target.texture, .{0, 0, 2, 2});
    check_rejected(ok, error, "Call end_texture_mode() before using this render texture for shapes.");
    end_texture_mode();
    use(target.texture, .{0, 0, 2, 2});
    ok, error = begin_texture_mode(target);
    check_rejected(ok, error, "Choose another texture with set_shapes_texture() before drawing into this one.");
    if DRAWING_RENDERER == .D3D12 {
        ok, error = set_shapes_texture(target.texture, .{1, 0, 2, 2});
        check_rejected(ok, error, "The source rectangle must lie inside the texture. Repeating a texture needs the Vulkan renderer.");
    }
    draw_rectangle(90, 160, 30, 30, WHITE);
    ok, error = unload_render_texture(target);
    check(ok, error);
    use_plain_shapes();
    draw_rectangle(130, 160, 30, 30, WHITE);
}

draw_nothing :: (atlas: Texture2D) {
    for textured: bool.[true, false] {
        if textured use(atlas, PICTURE);
        else use_plain_shapes();
        draw_with_unusable_numbers(WHITE);
        begin_mode_2d(.{offset = .{10, 10}, zoom = 2});
        draw_with_unusable_numbers(WHITE);
        end_mode_2d();
    }
}

check_scope_before_numbers :: (atlas: Texture2D) {
    use(atlas, PICTURE);
    ok, error := draw_circle(.{0, 0}, FLOAT32_NAN, WHITE);
    check_rejected(ok, error, "Call begin_drawing() before draw_circle().");
    ok, error = draw_circle_lines(.{0, 0}, FLOAT32_NAN, WHITE);
    check_rejected(ok, error, "Call begin_drawing() before draw_circle_lines().");
    ok, error = draw_circle_lines(.{0, 0}, 8, FLOAT32_NAN, WHITE);
    check_rejected(ok, error, "Call begin_drawing() before draw_circle_lines().");
}

in_circle_of_36_sides :: (x: float64, y: float64, radius: float64) -> bool {
    angle := atan2(y, x) * 180 / PI64 + 360;
    from_middle_of_side := (angle - 10 * floor(angle / 10) - 5) * PI64 / 180;
    return sqrt(x * x + y * y) * cos(from_middle_of_side) < radius * cos(PI64 / 36);
}

expected_color :: (column: s64, row: s64) -> Color {
    x, y := cast(float64) column + 0.5, cast(float64) row + 0.5;
    inside :: (left: float64, top: float64, width: float64, height: float64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    gray := Color.{GRAY_LEVEL, GRAY_LEVEL, GRAY_LEVEL, 255};
    if inside(10, 10, 40, 40) return quarter((x - 10) / 40, (y - 10) / 40);
    if inside(60, 10, 39, 40) return ifx (x - 60) / 39 < (y - 10) / 40 then quarter((x - 60) / 39, (y - 10) / 40) else PANEL;
    if inside(110, 10, 40, 40) return quarter((y - 10) / 40, (150 - x) / 40);
    if inside(200, 10, 60, 40) {
        across, down := x - 230, y - 30;
        if down < 0 across, down = -across, -down;
        if abs(across) + down >= 20.5 return PANEL;
        if across > 0 return quarter(down / 20.5, (across + down) / 20.5);
        return quarter((down - across) / 20.5, down / 20.5);
    }
    if inside(260, 10, 40, 40) return quarter((x - 260) / 40, (y - 10) / 40);
    if inside(10, 60, 40, 40) return quarter(1 - (x - 10) / 40, (y - 60) / 40);
    if inside(59, 58, 52, 52) {
        reach := abs(x - 85) + abs(y - 84);
        if reach < 5.5 || reach >= 25.5 return PANEL;
        return ifx reach < 15.5 then RED else BLUE;
    }
    if inside(120, 70, 40, 40) return ifx in_circle_of_36_sides(x - 140, y - 90, 20) then gray else PANEL;
    if inside(170, 70, 40, 40) {
        filled := in_circle_of_36_sides(x - 190, y - 90, 20) && !in_circle_of_36_sides(x - 190, y - 90, 12);
        return ifx filled then gray else PANEL;
    }
    if inside(220, 70, 40, 40) return .{0, 46, 10, 255};
    if inside(280, 80, 20, 20) return PANEL;
    if inside(270, 70, 40, 40) return gray;
    if inside(10, 120, 40, 10) || inside(10, 135, 40, 1) return WHITE;
    if inside(60, 110, 40, 40) return ifx in_circle_of_36_sides(x - 80, y - 130, 20) then WHITE else PANEL;
    if inside(110, 110, 40, 40) || inside(210, 110, 40, 40) return WHITE;
    if inside(160, 110, 40, 40) return ifx (x - 180) * (x - 180) + (y - 130) * (y - 130) < 400 then WHITE else PANEL;
    if inside(260, 180, 50, 10) return WHITE;
    if inside(10, 160, 30, 30) return quarter((x - 10) / 30, (y - 160) / 30);
    if inside(50, 160, 15, 30) return RED;
    if inside(65, 160, 15, 30) return WHITE;
    if inside(90, 160, 30, 30) return MAROON;
    if inside(130, 160, 30, 30) return WHITE;
    return PANEL;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := expected_color(x, y);
    return .[color.r, color.g, color.b];
}

share_one_draw_with_sprites :: (atlas: Texture2D) {
    use(atlas, GRAY_CELL);
    begin_drawing();
    draw_texture(atlas, PICTURE, .{0, 0, 40, 40}, .{}, 0);
    draw_rectangle(40, 0, 40, 40, WHITE);
    draw_circle(100, 20, 20, WHITE);
    draw_texture(atlas, PICTURE, .{120, 0, 40, 40}, .{}, 0);
    ok, error := end_drawing();
    check(ok, error);
    check(frame_stats().native_draws == 1, tprint("shapes must share the draw of sprites from the same atlas, got %", frame_stats()));
}

discard_the_only_picture_of_the_shapes_texture :: () {
    target, error := load_render_texture(2, 2);
    check(is_render_texture_valid(target), error);
    begin_drawing();
    begin_texture_mode(target);
    clear_background(MAROON);
    end_texture_mode();
    use(target.texture, .{0, 0, 2, 2});
    begin_mode_2d(.{});
    ok:, error = end_drawing();
    check_rejected(ok, error, "Frame discarded. Call end_mode_2d() before the frame ends.");
    check(!get_shapes_texture().id, "forget a shapes texture whose only picture was discarded");
    ok, error = begin_texture_mode(target);
    check(ok, error);
    clear_background(LIME);
    end_texture_mode();
    use(target.texture, .{0, 0, 2, 2});
    begin_drawing();
    begin_mode_2d(.{});
    end_drawing();
    check(!get_shapes_texture().id, "forget the second discarded picture as well");
    ok, error = unload_render_texture(target);
    check(ok, error);
}

keep_a_shapes_texture_through_a_discarded_frame :: (atlas: Texture2D) {
    use(atlas, PICTURE);
    begin_drawing();
    draw_rectangle(0, 0, 40, 40, WHITE);
    begin_mode_2d(.{});
    end_drawing();
    check(get_shapes_texture().id == atlas.id, "keep a loaded shapes texture through a discarded frame");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: shapes_texture.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    use_plain_shapes();
    atlas := create_atlas();
    share_one_draw_with_sprites(atlas);
    discard_the_only_picture_of_the_shapes_texture();
    keep_a_shapes_texture_through_a_discarded_frame(atlas);
    check_scope_before_numbers(atlas);
    for 1..3 {
        begin_drawing();
        clear_background(PANEL);
        draw_textured_shapes(atlas);
        draw_gray_shapes(atlas);
        draw_what_stays_plain(atlas);
        draw_with_other_textures();
        draw_nothing(atlas);
        ok, error = end_drawing();
        check(ok, error);
        use(atlas, PICTURE);
    }
    file := tprint("%/shapes_texture.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    check(!get_shapes_texture().id, "forget the shapes texture when the window closes");
    print("PASS shapes texture\n");
}
