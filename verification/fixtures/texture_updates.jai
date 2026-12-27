#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "mesh_shared.jai";

TITLE :: "mrknlib texture updates";
WIDTH :: 320;
HEIGHT :: 200;
PANEL :: Color.{20, 30, 40, 255};
EDGE :: 8;
CHANGED :: Rectangle.{3, 2, 2, 5};
OUTSIDE :: "The changed part must lie inside the texture.";

Tile :: [EDGE * EDGE] Color;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

bytes_of :: (colors: [] Color) -> [] u8 {
    return .{colors.count * size_of(Color), cast(*u8) colors.data};
}

blue_tile :: () -> Tile {
    tile: Tile;
    for * tile it.* = .{xx (10 * (it_index % EDGE)), xx (10 * (it_index / EDGE)), 200, 255};
    return tile;
}

in_changed_part :: (x: s64, y: s64) -> bool {
    return x >= 3 && x < 5 && y >= 2 && y < 7;
}

tile_with_red :: () -> Tile {
    tile := blue_tile();
    for * tile if in_changed_part(it_index % EDGE, it_index / EDGE) it.* = RED;
    return tile;
}

red_part :: () -> [10] Color {
    colors: [10] Color;
    for * colors it.* = RED;
    return colors;
}

load_tile :: (tile: Tile) -> Texture2D {
    tile := tile;
    texture, error := load_texture_from_image(.{width = EDGE, height = EDGE, data = bytes_of(tile)});
    check(is_texture_valid(texture), error);
    return texture;
}

change :: (texture: Texture2D, rec: Rectangle, pixels: [] Color) {
    ok, error := update_texture(texture, rec, bytes_of(pixels));
    check(ok, error);
}

check_picture :: (texture: Texture2D, expected: [] Color, name: string) {
    image, error := load_image_from_texture(texture);
    check(!error && image.data.count == expected.count * size_of(Color), error);
    defer unload_image(image);
    colors := cast(*Color) image.data.data;
    for expected {
        actual := colors[it_index];
        check(memcmp(*actual, *it, size_of(Color)) == 0, tprint("% pixel % is %, expected %", name, it_index, actual, it));
    }
}

check_rejections :: (texture: Texture2D) {
    red := red_part();
    for Rectangle.[.{7, 0, 2, 1}, .{0, 7, 1, 2}, .{-1, 0, 2, 1}, .{0, 0, -1, 1}, .{0, 0, 9, 1},
                   .{FLOAT32_NAN, 0, 1, 1}, .{0, 0, 1, FLOAT32_INFINITY}, .{2147483648, 0, 1, 1}] {
        ok, error := update_texture(texture, it, bytes_of(red));
        check_rejected(ok, error, OUTSIDE);
    }
    ok, error := update_texture(texture, CHANGED, array_view(bytes_of(red), 0, 39));
    check_rejected(ok, error, "The changed part needs 4 bytes for each pixel.");
    ok, error = update_texture(texture, .[]);
    check_rejected(ok, error, "The changed part needs 4 bytes for each pixel.");
    ok, error = update_texture(texture, .{8, 8, 0, 0}, .[]);
    check(ok, error);
    ok, error = update_texture(.{}, bytes_of(red));
    check_rejected(ok, error, "Provide a live texture. This one is empty or already unloaded.");
}

check_texture_pixels :: () {
    texture := load_tile(blue_tile());
    check_rejections(texture);
    check_picture(texture, blue_tile(), "texture after rejected updates");
    change(texture, CHANGED, red_part());
    check_picture(texture, tile_with_red(), "texture with a changed part");
    blue := blue_tile();
    ok, error := update_texture(texture, bytes_of(blue));
    check(ok, error);
    check_picture(texture, blue_tile(), "wholly changed texture");
    unload_texture(texture);
    ok, error = update_texture(texture, bytes_of(blue));
    check_rejected(ok, error, "Provide a live texture. This one is empty or already unloaded.");
}

check_target_pixels :: () {
    target, error := load_render_texture(2, 2);
    check(!error, error);
    glass := Color.[.{250, 130, 10, 51}];
    ok:, error = update_texture(target.texture, .{1, 1, 1, 1}, bytes_of(glass));
    check_rejected(ok, error, "This render texture has no contents. Draw into it after begin_texture_mode() first.");
    whole := Color.[LIME, LIME, LIME, .{0, 0, 0, 0}];
    ok, error = update_texture(target.texture, bytes_of(whole));
    check(ok, error);
    check_picture(target.texture, whole, "new render texture after an update");

    begin_texture_mode(target);
    draw_rectangle(0, 0, 2, 2, MAROON);
    ok, error = update_texture(target.texture, .{1, 1, 1, 1}, bytes_of(glass));
    check_rejected(ok, error, "Call end_texture_mode() before changing this render texture.");
    end_texture_mode();
    change(target.texture, .{1, 0, 1, 1}, glass);
    check_picture(target.texture, Color.[MAROON, glass[0], MAROON, MAROON], "render texture changed after a drawing");

    begin_drawing();
    draw_texture(target.texture, 0, 0);
    ok, error = update_texture(target.texture, .{0, 0, 1, 1}, bytes_of(glass));
    check_rejected(ok, error, "The window already shows this render texture in the current frame. Change it after end_drawing().");
    ok, error = end_drawing();
    check(ok, error);
    change(target.texture, .{0, 1, 1, 1}, glass);
    check_picture(target.texture, Color.[MAROON, glass[0], glass[0], MAROON], "render texture changed after a frame");
    unload_render_texture(target);
}

LEVEL_COLORS :: Color.[.{140, 60, 40, 255}, .{80, 120, 40, 255}];
NEW_LEVEL_COLOR :: Color.{90, 70, 90, 255};

load_two_levels :: () -> Texture2D {
    colors: [EDGE * EDGE + EDGE * EDGE / 4] Color;
    for * colors it.* = LEVEL_COLORS[ifx it_index < EDGE * EDGE then 0 else 1];
    texture, error := load_texture_from_image(.{width = EDGE, height = EDGE, mipmaps = 2, data = bytes_of(colors)});
    check(is_texture_valid(texture), error);
    return texture;
}

set_sampling :: (texture: Texture2D, filter: TextureFilter, wrap: TextureWrap) {
    ok, error := set_texture_filter(texture, filter);
    check(ok, error);
    ok, error = set_texture_wrap(texture, wrap);
    check(ok, error);
}

draw_level :: (quad: Mesh, texture: Texture2D, x: float32, size: float32, y: float32 = 0) {
    set_sampling(texture, .TRILINEAR, .CLAMP);
    half := size / 2;
    ok, error := draw_mesh(quad, showing(texture), matrix_of(.{
        x_axis = .{half, 0, 0}, y_axis = .{0, half, 0}, offset = .{x + half - WIDTH / 2, HEIGHT / 2 - 100 - y - half, -HEIGHT / 2}}));
    check(ok, error);
    set_sampling(texture, .POINT, .REPEAT);
}

draw_scene :: (quad: Mesh, tile: Texture2D, leveled: Texture2D) {
    blue := blue_tile();
    ok, error := begin_drawing();
    check(ok, error);
    clear_background(PANEL);

    new_colors: Tile;
    for * new_colors it.* = NEW_LEVEL_COLOR;
    begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    draw_level(quad, leveled, 0, EDGE);
    ok, error = update_texture(leveled, bytes_of(new_colors));
    check(ok, error);
    draw_level(quad, leveled, 20, EDGE);
    draw_level(quad, leveled, 40, EDGE / 2);
    end_mode_3d();

    draw_texture(tile, .{0, 0}, 0, 8);
    change(tile, CHANGED, red_part());
    draw_texture(tile, .{70, 0}, 0, 8);
    set_shapes_texture(tile, .{0, 0, EDGE, EDGE});
    draw_rectangle(140, 0, 64, 64, WHITE);
    ok, error = update_texture(tile, bytes_of(blue));
    check(ok, error);
    draw_rectangle(210, 0, 64, 64, WHITE);
    set_shapes_texture(.{}, .{});
    ok, error = end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := PANEL;
    if y < 64 && (x % 70) < 64 && x < 280 {
        tile := ifx x / 70 == 1 || x / 70 == 2 then tile_with_red() else blue_tile();
        color = tile[(y / 8) * EDGE + (x % 70) / 8];
    }
    if y >= 100 && y < 108 && x < 8 color = LEVEL_COLORS[0];
    if y >= 100 && y < 108 && x >= 20 && x < 28 color = NEW_LEVEL_COLOR;
    if y >= 100 && y < 104 && x >= 40 && x < 44 color = LEVEL_COLORS[1];
    return .[color.r, color.g, color.b];
}

check_scene :: (directory: string) {
    quad, error := mesh_from(WIDE_QUAD, QUAD_INDICES);
    check(!error, error);
    tile := load_tile(blue_tile());
    leveled := load_two_levels();
    first: Tile;
    for * first it.* = LEVEL_COLORS[0];
    for 1..5 {
        ok:, error = update_texture(leveled, bytes_of(first));
        check(ok, error);
        draw_scene(quad, tile, leveled);
    }
    green: Tile;
    for * green it.* = GREEN;
    ok:, error = update_texture(tile, bytes_of(green));
    check(ok, error);
    file := tprint("%/updates.bmp", directory);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
}

LIGHT :: Color.{140, 100, 80, 255};
DARK :: Color.{100, 60, 40, 255};
MIDDLE :: Color.{120, 80, 60, 255};
QUARTERS :: Color.[.{100, 60, 40, 255}, .{140, 60, 40, 255}, .{100, 100, 40, 255}, .{140, 100, 80, 255}];
AVERAGE_OF_QUARTERS :: Color.{120, 80, 50, 255};

checkers :: () -> Tile {
    tile: Tile;
    for * tile it.* = ifx (it_index % EDGE + it_index / EDGE) % 2 then LIGHT else DARK;
    return tile;
}

quarters :: () -> Tile {
    tile: Tile;
    for * tile it.* = QUARTERS[(ifx it_index % EDGE >= EDGE / 2 then 1 else 0) + (ifx it_index / EDGE >= EDGE / 2 then 2 else 0)];
    return tile;
}

generate :: (texture: *Texture2D) {
    ok, error := gen_texture_mipmaps(texture);
    check(ok && texture.mipmaps == 4, tprint("% %", error, texture.*));
}

draw_shrunken :: (quad: Mesh, texture: Texture2D, y: float32) {
    x: float32;
    for level: 0..3 {
        draw_level(quad, texture, x, cast(float32) (EDGE >> level), y);
        x += 20;
    }
}

draw_checkers_into :: (target: RenderTexture2D) {
    begin_texture_mode(target);
    clear_background(DARK);
    for y: 0..EDGE - 1 for x: 0..EDGE - 1 if (x + y) % 2 draw_pixel(xx x, xx y, LIGHT);
    end_texture_mode();
}

check_mipmaps :: (directory: string) {
    quad, error := mesh_from(WIDE_QUAD, QUAD_INDICES);
    check(!error, error);
    ok:, error = gen_texture_mipmaps(null);
    check_rejected(ok, error, "Provide a live texture. This one is empty or already unloaded.");
    checked := load_tile(checkers());
    generate(*checked);
    tile := load_tile(checkers());
    generate(*tile);
    target:, error = load_render_texture(EDGE, EDGE);
    check(!error, error);
    ok, error = gen_texture_mipmaps(*target.texture);
    check_rejected(ok, error, "This render texture has no contents. Draw into it after begin_texture_mode() first.");
    draw_checkers_into(target);
    generate(*target.texture);
    check_picture(target.texture, checkers(), "render texture with mip levels");

    for 1..3 {
        change(tile, .{0, 0, EDGE, EDGE}, quarters());
        begin_drawing();
        clear_background(PANEL);
        begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
        draw_shrunken(quad, checked, 0);
        draw_shrunken(quad, tile, 20);
        generate(*tile);
        draw_shrunken(quad, tile, 40);
        draw_shrunken(quad, target.texture, 60);
        end_mode_3d();
        draw_texture(tile, .{0, 0}, 0, 8);
        change(tile, .{0, 0, EDGE, EDGE}, checkers());
        generate(*tile);
        ok, error = end_drawing();
        check(ok, error);
        reset_temporary_storage();
    }
    file := tprint("%/mipmaps.bmp", directory);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected_mipmaps), file);

    begin_texture_mode(target);
    draw_pixel(0, 0, GOLD);
    end_texture_mode();
    changed := checkers();
    changed[0] = GOLD;
    check_picture(target.texture, changed, "render texture drawn again after its mip levels");
}

expected_mipmaps :: (x: s64, y: s64) -> [3] u8 {
    color := PANEL;
    if x < 64 && y < 64 color = quarters()[(y / 8) * EDGE + x / 8];
    level, row := x / 20, (y - 100) / 20;
    size := EDGE >> level;
    column, line := x % 20, (y - 100) % 20;
    if y >= 100 && row < 4 && level < 4 && column < size && line < size {
        shows_quarters := (row == 1 && level == 0) || row == 2;
        if shows_quarters {
            color = ifx level == 3 then AVERAGE_OF_QUARTERS else quarters()[(line << level) * EDGE + (column << level)];
        } else {
            color = ifx level == 0 then checkers()[line * EDGE + column] else MIDDLE;
        }
    }
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: texture_updates.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := update_texture(.{}, .[]);
    check(!ok && error, "an update needs a window");
    ok, error = init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    check(set_clip_planes(0.1, 1000), "set clip planes");
    check_texture_pixels();
    check_target_pixels();
    check_scene(args[1]);
    check_mipmaps(args[1]);
    close_window();
    print("PASS texture updates\n");
}
