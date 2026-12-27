#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib texture sampling";
WIDTH :: 400;
HEIGHT :: 240;
PANEL :: Color.{20, 30, 40, 255};
TILE_EDGE :: 4;
LEVEL_COLORS :: Color.[.{100, 60, 40, 255}, .{160, 60, 100, 255}, .{220, 120, 40, 255}];
GLOW :: Color.{180, 30, 40, 255};
STRIPES :: u8.[200, 100, 100, 40, 200, 100, 100, 40];
STRIPE_AVERAGE :: 110;
OUTSIDE :: Rectangle.{-6, -1, 10, 10};
WRAPS :: TextureWrap.[.REPEAT, .CLAMP, .MIRROR_REPEAT, .MIRROR_CLAMP];
SHEET_WIDTH :: 32;
SHEET_HEIGHT :: 24;
AROUND_SHEET :: Rectangle.{-70, -55, 180, 110};
FAR_RIGHT :: Rectangle.{1.0e12, 1.0e12, 8, 8};
FAR_LEFT :: Rectangle.{-1.0e12, -1.0e12, 8, 8};
ENDLESS :: Rectangle.{0, 0, 1.0e30, 1.0e30};

COLUMNS :: [10] s64.[
    .[2, 3, 0, 1, 2, 3, 0, 1, 2, 3],
    .[0, 0, 0, 0, 0, 0, 0, 1, 2, 3],
    .[2, 3, 3, 2, 1, 0, 0, 1, 2, 3],
    .[3, 3, 3, 2, 1, 0, 0, 1, 2, 3]
];
ROWS :: [10] s64.[
    .[3, 0, 1, 2, 3, 0, 1, 2, 3, 0],
    .[0, 0, 1, 2, 3, 3, 3, 3, 3, 3],
    .[0, 0, 1, 2, 3, 3, 2, 1, 0, 0],
    .[0, 0, 1, 2, 3, 3, 3, 3, 3, 3]
];

Picture :: struct {
    x, y, scale: s64;
    columns, rows: [] s64;
    smooth: bool;
}

warning: string;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

load_pixels :: (width: s32, height: s32, colors: [] Color, mipmaps: s32 = 1) -> Texture2D {
    texture, error := load_texture_from_image(.{width = width, height = height, mipmaps = mipmaps,
                                                data = .{colors.count * size_of(Color), cast(*u8) colors.data}});
    check(is_texture_valid(texture), error);
    return texture;
}

ramp_color :: (column: float32, row: float32) -> Color {
    return .{xx (20 + 48 * column), xx (30 + 64 * row), 90, 255};
}

load_tile :: () -> Texture2D {
    colors: [TILE_EDGE * TILE_EDGE] Color;
    for * colors it.* = ramp_color(xx (it_index % TILE_EDGE), xx (it_index / TILE_EDGE));
    return load_pixels(TILE_EDGE, TILE_EDGE, colors);
}

sheet_color :: (column: s64, row: s64) -> Color {
    return .{xx (8 * column), xx (10 * row), 90, 255};
}

load_sheet :: () -> Texture2D {
    colors: [SHEET_WIDTH * SHEET_HEIGHT] Color;
    for * colors it.* = sheet_color(it_index % SHEET_WIDTH, it_index / SHEET_WIDTH);
    return load_pixels(SHEET_WIDTH, SHEET_HEIGHT, colors);
}

load_levels :: () -> Texture2D {
    colors: [64 + 16 + 4] Color;
    for * colors it.* = LEVEL_COLORS[ifx it_index < 64 then 0 else ifx it_index < 80 then 1 else 2];
    return load_pixels(8, 8, colors, mipmaps = 3);
}

load_generated_levels :: () -> Texture2D {
    below, full: [64] Color;
    for * below it.* = LEVEL_COLORS[2];
    for * full it.* = LEVEL_COLORS[0];
    texture := load_pixels(8, 8, below);
    ok, error := gen_texture_mipmaps(*texture);
    check(ok, error);
    ok, error = update_texture(texture, .{size_of(type_of(full)), cast(*u8) full.data});
    check(ok, error);
    return texture;
}

load_stripes :: () -> Texture2D {
    colors: [8] Color;
    for * colors it.* = .{STRIPES[it_index], 0, 0, 255};
    return load_pixels(8, 1, colors);
}

load_glow :: () -> RenderTexture2D {
    small, error := load_render_texture(1, 1);
    check(!error, error);
    use_filter(small.texture, .BILINEAR);
    target:, error = resize_render_texture(small, 2, 1);
    check(!error, error);
    begin_texture_mode(target);
    clear_background(BLANK);
    draw_pixel(0, 0, GLOW);
    end_texture_mode();
    return target;
}

use_filter :: (texture: Texture2D, filter: TextureFilter) {
    ok, error := set_texture_filter(texture, filter);
    check(ok, error);
}

use_wrap :: (texture: Texture2D, wrap: TextureWrap) {
    ok, error := set_texture_wrap(texture, wrap);
    check(ok, error);
}

draw :: (texture: Texture2D, source: Rectangle, x: float32, y: float32, width: float32, height: float32) {
    ok, error := draw_texture(texture, source, .{x, y, width, height}, .{}, 0);
    check(ok, error);
}

draw_tiles :: (tile: Texture2D) {
    use_filter(tile, .POINT);
    for WRAPS {
        use_wrap(tile, it);
        draw(tile, OUTSIDE, xx (it_index * 70), 0, 60, 60);
    }
    use_wrap(tile, .REPEAT);
    set_shapes_texture(tile, OUTSIDE);
    draw_rectangle(280, 0, 60, 60, WHITE);
    set_shapes_texture(.{}, .{});

    use_filter(tile, .BILINEAR);
    draw(tile, OUTSIDE, 0, 70, 80, 80);
    draw(tile, .{0, 0, 4, 4}, 180, 70, 32, 32);
    draw(tile, .{0, 0, -4, -4}, 220, 70, 32, 32);
    draw(tile, .{0.5, 0.5, 3, 3}, 260, 70, 24, 24);
    draw(tile, .{1.25, 2.25, 0.5, 0.5}, 290, 70, 32, 32);
    draw(tile, .{1, 1, 2, 2}, 330, 70, 16, 16);
    use_filter(tile, .TRILINEAR);
    draw(tile, .{0, 0, 4, 4}, 350, 70, 32, 32);
    use_filter(tile, .BILINEAR);
    use_wrap(tile, .MIRROR_REPEAT);
    draw(tile, OUTSIDE, 90, 70, 80, 80);
}

draw_level_sizes :: (texture: Texture2D, y: float32) {
    whole := Rectangle.{0, 0, 8, 8};
    draw(texture, whole, 0, y, 8, 8);
    draw(texture, whole, 12, y, 4, 4);
    draw(texture, whole, 24, y, 2, 2);
    draw(texture, whole, 36, y, 3, 3);
    draw(texture, whole, 48, y, 2, 8);
}

draw_scene :: (tile: Texture2D, generated: Texture2D, stripes: Texture2D, glow: RenderTexture2D) {
    leveled := load_levels();
    ok, error := begin_drawing();
    check(ok, error);
    clear_background(PANEL);
    draw_tiles(tile);
    draw_level_sizes(leveled, 160);
    for TextureFilter.[.POINT, .BILINEAR, .TRILINEAR, .ANISOTROPIC_4X] {
        use_filter(leveled, it);
        draw_level_sizes(leveled, xx (172 + it_index * 12));
    }
    draw_level_sizes(generated, 220);
    draw(glow.texture, .{0, 0, 2, 1}, 100, 160, 16, 8);
    use_filter(stripes, .ANISOTROPIC_4X);
    draw(stripes, .{0, 0, 8, 1}, 130, 160, 2, 1);
    use_filter(stripes, .BILINEAR);
    draw(stripes, .{0, 0, 8, 1}, 140, 160, 2, 1);
    unload_texture(leveled);
    ok, error = end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

draw_around_sheet :: (sheet: Texture2D) {
    ok, error := begin_drawing();
    check(ok, error);
    clear_background(PANEL);
    use_filter(sheet, .POINT);
    for WRAPS {
        use_wrap(sheet, it);
        draw(sheet, AROUND_SHEET, xx ((it_index % 2) * 200), xx (it_index / 2 * 120), AROUND_SHEET.width, AROUND_SHEET.height);
    }
    use_wrap(sheet, .CLAMP);
    draw(sheet, FAR_RIGHT, 185, 0, 8, 8);
    draw(sheet, FAR_LEFT, 185, 20, 8, 8);
    use_filter(sheet, .ANISOTROPIC_4X);
    draw(sheet, ENDLESS, 185, 40, 8, 8);
    ok, error = end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

wrapped_texel :: (position: s64, size: s64, wrap: TextureWrap) -> s64 {
    if wrap == .CLAMP return clamp(position, 0, size - 1);
    copy := cast(s64) floor(cast(float64) position / size);
    inside := position - copy * size;
    mirrored := size - 1 - inside;
    if wrap == .REPEAT return inside;
    if wrap == .MIRROR_REPEAT return ifx copy % 2 == 0 then inside else mirrored;
    if copy == 0 return inside;
    return ifx copy == -1 then mirrored else size - 1;
}

expected_around_sheet :: (x: s64, y: s64) -> [3] u8 {
    color := PANEL;
    left, top := x % 200, y % 120;
    if left < 180 && top < 110 {
        wrap := WRAPS[2 * (y / 120) + x / 200];
        color = sheet_color(wrapped_texel(left - 70, SHEET_WIDTH, wrap), wrapped_texel(top - 55, SHEET_HEIGHT, wrap));
    }
    if x >= 185 && x < 193 {
        if y < 8 || (y >= 40 && y < 48) color = sheet_color(SHEET_WIDTH - 1, SHEET_HEIGHT - 1);
        if y >= 20 && y < 28 color = sheet_color(0, 0);
    }
    return .[color.r, color.g, color.b];
}

shown_texel :: (texels: [] s64, offset: s64, scale: s64, smooth: bool) -> float32 {
    if !smooth return xx texels[offset / scale];
    position := (cast(float32) offset + 0.5) / xx scale - 0.5;
    if position <= 0 return xx texels[0];
    if position >= xx (texels.count - 1) return xx texels[texels.count - 1];
    before := cast(s64) position;
    part := position - xx before;
    return xx texels[before] * (1 - part) + xx texels[before + 1] * part;
}

tile_picture :: (x: s64, y: s64) -> Color, bool {
    whole, flipped := s64.[0, 1, 2, 3], s64.[3, 2, 1, 0];
    pictures := Picture.[
        .{0, 0, 6, COLUMNS[0], ROWS[0], false}, .{70, 0, 6, COLUMNS[1], ROWS[1], false},
        .{140, 0, 6, COLUMNS[2], ROWS[2], false}, .{210, 0, 6, COLUMNS[3], ROWS[3], false},
        .{280, 0, 6, COLUMNS[0], ROWS[0], false},
        .{0, 70, 8, COLUMNS[0], ROWS[0], true}, .{90, 70, 8, COLUMNS[2], ROWS[2], true},
        .{180, 70, 8, whole, whole, true}, .{220, 70, 8, flipped, flipped, true}, .{350, 70, 8, whole, whole, true},
        .{290, 70, 32, s64.[1], s64.[2], true}, .{330, 70, 8, s64.[1, 2], s64.[1, 2], true}
    ];
    for pictures {
        left, top := x - it.x, y - it.y;
        if left < 0 || top < 0 || left >= it.columns.count * it.scale || top >= it.rows.count * it.scale continue;
        return ramp_color(shown_texel(it.columns, left, it.scale, it.smooth), shown_texel(it.rows, top, it.scale, it.smooth)), true;
    }
    if x >= 260 && x < 284 && y >= 70 && y < 94 {
        return ramp_color((xx (x - 260) + 0.5) / 8, (xx (y - 70) + 0.5) / 8), true;
    }
    return .{}, false;
}

level_picture :: (x: s64, y: s64) -> Color, bool {
    row, column := (y - 160) / 12, x / 12;
    left, top := x % 12, (y - 160) % 12;
    if y < 160 || row > 5 || column > 4 return .{}, false;
    widths, heights := s64.[8, 4, 2, 3, 2], s64.[8, 4, 2, 3, 8];
    if left >= widths[column] || top >= heights[column] return .{}, false;
    if row == 5 return LEVEL_COLORS[0], true;
    if column == 3 && (row == 0 || row == 3 || row == 4) return .{185, 85, 75, 255}, true;
    if row == 4 && column == 4 return LEVEL_COLORS[0], true;
    levels := s64.[0, 1, 2, 1, 2];
    return LEVEL_COLORS[levels[column]], true;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color, found := tile_picture(x, y);
    if !found color, found = level_picture(x, y);
    if !found color = PANEL;
    if x >= 100 && x < 116 && y >= 160 && y < 168 {
        faded := clamp((cast(float32) (x - 100) + 0.5) / 8 - 0.5, 0, 1);
        color.r = xx (180 - 160 * faded);
    }
    if y == 160 && x >= 130 && x < 132 color = .{STRIPE_AVERAGE, 0, 0, 255};
    if y == 160 && x >= 140 && x < 142 color = .{100, 0, 0, 255};
    return .[color.r, color.g, color.b];
}

check_errors :: (tile: Texture2D) {
    NOT_LIVE :: "Provide a live texture. This one is empty or already unloaded.";
    ok, error := set_texture_filter(.{}, .BILINEAR);
    check_rejected(ok, error, NOT_LIVE);
    ok, error = set_texture_wrap(.{}, .CLAMP);
    check_rejected(ok, error, NOT_LIVE);
    ok, error = set_texture_filter(tile, cast(TextureFilter) 6);
    check_rejected(ok, error, "Choose one of the TextureFilter values.");
    ok, error = set_texture_wrap(tile, cast(TextureWrap) 4);
    check_rejected(ok, error, "Choose one of the TextureWrap values.");
    set_trace_log_callback((level: TraceLogLevel, message: string) { warning = copy_string(message); });
    use_filter(tile, .TRILINEAR);
    set_trace_log_callback(null);
    check(warning == "set_texture_filter() found no smaller levels for .TRILINEAR. The texture looks like with .BILINEAR.", warning);
    set_trace_log_level(.ERROR);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: texture_sampling.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := set_texture_filter(.{}, .POINT);
    check(!ok && error, "a filter needs a window");
    ok, error = init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    tile, generated, stripes := load_tile(), load_generated_levels(), load_stripes();
    glow := load_glow();
    check_errors(tile);
    for 1..3 draw_scene(tile, generated, stripes, glow);
    file := tprint("%/texture_sampling.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    sheet := load_sheet();
    for 1..3 draw_around_sheet(sheet);
    file = tprint("%/around_sheet.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected_around_sheet), file);
    close_window();
    print("PASS texture sampling\n");
}
