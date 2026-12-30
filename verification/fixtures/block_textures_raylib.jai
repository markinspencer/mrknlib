#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
Raylib :: #import "Extensions/Raylib";

MOST_DIFFERENCE :: 8;
FORMATS :: PixelFormat.[
    .COMPRESSED_DXT1_RGB, .COMPRESSED_DXT1_RGBA, .COMPRESSED_DXT3_RGBA, .COMPRESSED_DXT5_RGBA, .COMPRESSED_ETC1_RGB,
    .COMPRESSED_ETC2_RGB, .COMPRESSED_ETC2_EAC_RGBA, .COMPRESSED_PVRT_RGB, .COMPRESSED_PVRT_RGBA, .COMPRESSED_ASTC_4x4_RGBA,
    .COMPRESSED_ASTC_8x8_RGBA,
];
SIZES :: [2] s32.[.[64, 64], .[13, 7]];

Drawing :: struct {
    blocks: Image;
    expected: [] Color;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

patterned_blocks :: (format: PixelFormat, width: s32, height: s32) -> Image {
    size, error := get_pixel_data_size(width, height, format);
    check(!error, error);
    image := Image.{NewArray(size, u8), width, height, 1, format, context.allocator};
    state: u32 = 0x2545_f491;
    for * image.data {
        state ^= state << 13;
        state ^= state >> 17;
        state ^= state << 5;
        it.* = cast(u8) (state >> 24);
    }
    return image;
}

drawn_by_raylib :: (image: Image) -> [] Color {
    texture := Raylib.LoadTextureFromImage(.{image.data.data, image.width, image.height, 1, xx image.format});
    defer Raylib.UnloadTexture(texture);
    if !texture.id return .[];
    target := Raylib.LoadRenderTexture(image.width, image.height);
    defer Raylib.UnloadRenderTexture(target);
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(Raylib.BLACK);
    Raylib.DrawTexture(texture, 0, 0, Raylib.WHITE);
    Raylib.EndTextureMode();
    picture := Raylib.LoadImageFromTexture(target.texture);
    defer Raylib.UnloadImage(picture);
    Raylib.ImageFlipVertical(*picture);
    colors := NewArray(cast(s64) image.width * image.height, Color);
    memcpy(colors.data, picture.data, colors.count * size_of(Color));
    return colors;
}

drawn_by_mrknlib :: (texture: Texture2D) -> Image {
    target, error := load_render_texture(texture.width, texture.height);
    check(!error, error);
    defer unload_render_texture(target);
    ok:, error = begin_texture_mode(target);
    check(ok, error);
    clear_background(BLACK);
    ok, error = draw_texture(texture, 0, 0, WHITE);
    check(ok, error);
    ok, error = end_texture_mode();
    check(ok, error);
    picture:, error = load_image_from_texture(target.texture);
    check(!error, error);
    return picture;
}

compare :: (drawing: Drawing) {
    format := drawing.blocks.format;
    name := tprint("% with % by % pixels", format, drawing.blocks.width, drawing.blocks.height);
    texture, error := load_texture_from_image(drawing.blocks);
    if !texture.id {
        check(!drawing.expected, tprint("% is drawn by raylib and not by mrknlib: %", name, error));
        print("%: raylib gives no texture, mrknlib says \"%\"\n", name, error);
        return;
    }
    defer unload_texture(texture);
    if !drawing.expected {
        print("%: raylib gives no texture, mrknlib draws it as %\n", name, texture.format);
        return;
    }
    picture := drawn_by_mrknlib(texture);
    defer unload_image(picture);
    worst, different: s64;
    for expected: drawing.expected {
        shown := (cast(*Color) picture.data.data)[it_index];
        difference := max(abs(cast(s64) shown.r - expected.r), abs(cast(s64) shown.g - expected.g), abs(cast(s64) shown.b - expected.b));
        if difference different += 1;
        worst = max(worst, difference);
    }
    print("%: % of % pixels differ, by at most % of 255\n", name, different, drawing.expected.count, worst);
    check(worst <= MOST_DIFFERENCE, tprint("% differs from raylib", name));
}

main :: () {
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    Raylib.SetTraceLogLevel(xx Raylib.LOG_NONE);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(64, 64, "raylib reference");
    check(Raylib.IsWindowReady(), "open raylib's hidden window");
    drawings: [FORMATS.count * SIZES.count] Drawing;
    for * drawings {
        size := SIZES[it_index % SIZES.count];
        it.blocks = patterned_blocks(FORMATS[it_index / SIZES.count], size[0], size[1]);
        it.expected = drawn_by_raylib(it.blocks);
    }
    Raylib.CloseWindow();

    ok, error := init_window(160, 100, "mrknlib block textures like raylib");
    check(ok, error);
    for drawings compare(it);
    begin_drawing();
    ok, error = end_drawing();
    check(ok, error);
    print("PASS block textures like raylib on %\n", renderer_info().device_name);
    close_window();
}
