#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

#load "renderer_check.jai";

TITLE :: "mrknlib stretched patches";
WIDTH :: 320;
HEIGHT :: 120;
PANEL :: Color.{20, 30, 40, 255};
EDGE :: 16;
MARGIN :: 2;
ATLAS_EDGE :: EDGE + 2 * MARGIN;
SOURCE :: Rectangle.{MARGIN, MARGIN, EDGE, EDGE};
FRAME :: NPatchInfo.{source = SOURCE, left = 3, top = 4, right = 5, bottom = 2};
WIDE_BORDERS :: NPatchInfo.{source = SOURCE, left = 4, top = 6, right = 4, bottom = 2};

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

patch_color :: (column: float32, row: float32) -> Color {
    return .{xx (10 + 12 * column), xx (10 + 12 * row), 120, 255};
}

load_atlas :: () -> Texture2D {
    colors: [ATLAS_EDGE * ATLAS_EDGE] Color;
    for * colors {
        column, row := it_index % ATLAS_EDGE - MARGIN, it_index / ATLAS_EDGE - MARGIN;
        inside := column >= 0 && row >= 0 && column < EDGE && row < EDGE;
        it.* = ifx inside then patch_color(xx column, xx row) else RED;
    }
    texture, error := load_texture_from_image(.{width = ATLAS_EDGE, height = ATLAS_EDGE,
                                                pixels = .{colors.count * size_of(Color), cast(*u8) colors.data}});
    check(is_texture_valid(texture), error);
    return texture;
}

draw :: (atlas: Texture2D, info: NPatchInfo, dest: Rectangle, origin: Vector2 = .{}, rotation: float32 = 0) {
    ok, error := draw_texture_npatch(atlas, info, dest, origin, rotation);
    check(ok, error);
}

check_errors :: (atlas: Texture2D) {
    dest := Rectangle.{0, 0, 32, 32};
    ok, error := draw_texture_npatch(.{}, FRAME, dest, .{}, 0);
    check_rejected(ok, error, "Load a texture before drawing it. This one is empty or already unloaded.");
    info := FRAME;
    info.right = -1;
    ok, error = draw_texture_npatch(atlas, info, dest, .{}, 0);
    check_rejected(ok, error, "The borders of an NPatchInfo cannot be negative.");
    info = FRAME;
    info.layout = cast(NPatchLayout) 3;
    ok, error = draw_texture_npatch(atlas, info, dest, .{}, 0);
    check_rejected(ok, error, "Choose one of the NPatchLayout values.");
    ok, error = draw_texture_npatch(atlas, FRAME, .{0, 0, FLOAT32_NAN, 32}, .{}, 0);
    check_rejected(ok, error, "The position, size, origin and rotation of a texture must be finite.");
}

draw_scene :: (atlas: Texture2D) {
    ok, error := begin_drawing();
    check(ok, error);
    clear_background(PANEL);
    check_errors(atlas);
    draw(atlas, FRAME, .{0, 0, 16, 16});
    draw(atlas, FRAME, .{20, 0, 32, 36});
    draw(atlas, FRAME, .{60, 0, 88, 26});
    draw(atlas, WIDE_BORDERS, .{160, 0, 4, 4});
    draw(atlas, FRAME, .{200, 100, 0.5, 20});
    flipped := FRAME;
    flipped.source.width = -EDGE;
    draw(atlas, flipped, .{170, 0, 32, 36});
    three := FRAME;
    three.layout = .THREE_PATCH_HORIZONTAL;
    draw(atlas, three, .{210, 0, 32, 999});
    three.layout = .THREE_PATCH_VERTICAL;
    draw(atlas, three, .{250, 0, 999, 36});
    draw(atlas, FRAME, .{60, 60, 32, 36}, .{8, 4}, 90);
    if DRAWING_RENDERER == .VULKAN {
        set_texture_filter(atlas, .BILINEAR);
        draw(atlas, FRAME, .{270, 0, 24, 26});
        set_texture_filter(atlas, .POINT);
    }
    ok, error = end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

shown_texel :: (offset: s64, length: s64, before: s64, after: s64) -> float32 {
    if offset < before return xx offset;
    if offset >= length - after return xx (EDGE - (length - offset));
    return xx (before + ((offset - before) * (EDGE - before - after)) / (length - before - after));
}

smooth_texel :: (offset: s64, length: s64, before: s64, after: s64) -> float32 {
    if offset < before || offset >= length - after return shown_texel(offset, length, before, after);
    scale := cast(float32) (EDGE - before - after) / xx (length - before - after);
    return xx before + (xx (offset - before) + 0.5) * scale - 0.5;
}

frame_color :: (x: s64, y: s64, width: s64, height: s64) -> Color, bool {
    if x < 0 || y < 0 || x >= width || y >= height return .{}, false;
    return patch_color(shown_texel(x, width, 3, 5), shown_texel(y, height, 4, 2)), true;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    SMALL_COLUMNS :: float32.[0, 1, 14, 15];
    SMALL_ROWS :: float32.[0, 1, 2, 15];
    color, found := frame_color(x, y, 16, 16);
    if !found color, found = frame_color(x - 20, y, 32, 36);
    if !found color, found = frame_color(x - 60, y, 88, 26);
    if !found color, found = frame_color(201 - x, y, 32, 36);
    if !found color, found = frame_color(y - 52, 63 - x, 32, 36);
    if !found color = PANEL;
    if x >= 160 && x < 164 && y < 4 color = patch_color(SMALL_COLUMNS[x - 160], SMALL_ROWS[y]);
    if x >= 210 && x < 242 && y < 16 color = patch_color(shown_texel(x - 210, 32, 3, 5), xx y);
    if x >= 250 && x < 266 && y < 36 color = patch_color(xx (x - 250), shown_texel(y, 36, 4, 2));
    if DRAWING_RENDERER == .VULKAN && x >= 270 && x < 294 && y < 26 {
        color = patch_color(smooth_texel(x - 270, 24, 3, 5), smooth_texel(y, 26, 4, 2));
    }
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: npatch.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    atlas := load_atlas();
    ok, error = draw_texture_npatch(atlas, FRAME, .{0, 0, 32, 32}, .{}, 0);
    check_rejected(ok, error, "Call begin_drawing() before draw_texture_npatch().");
    for 1..3 draw_scene(atlas);
    file := tprint("%/npatch.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    print("PASS stretched patches\n");
}
