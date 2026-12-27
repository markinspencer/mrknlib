#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "mesh_shared.jai";

TITLE :: "mrknlib float render textures";
WIDTH :: 240;
HEIGHT :: 120;
EDGE :: 40;
PANEL :: Color.{20, 30, 40, 255};
LAMP :: Color.{153, 102, 51, 255};
THIRD :: Color.{85, 85, 85, 255};
FLOAT :: PixelFormat.UNCOMPRESSED_R16G16B16A16;

Pixel :: [4] float16;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

pixel :: (r: float32, g: float32, b: float32, a: float32) -> Pixel {
    return .[cast(float16) r, cast(float16) g, cast(float16) b, cast(float16) a];
}

bytes_of :: (pixels: [] Pixel) -> [] u8 {
    return .{pixels.count * size_of(Pixel), cast(*u8) pixels.data};
}

load_target :: (width: s32, height: s32, format: PixelFormat) -> RenderTexture2D {
    target, error := load_render_texture(width, height, format);
    check(is_render_texture_valid(target) && target.texture.format == format, error);
    return target;
}

check_pixels :: (target: RenderTexture2D, expected: [] Pixel, tolerance: float32, name: string) {
    image, error := load_image_from_texture(target.texture);
    check(!error && image.format == FLOAT && image.data.count == expected.count * size_of(Pixel), error);
    defer unload_image(image);
    pixels := cast(*Pixel) image.data.data;
    for wanted, index: expected for channel: 0..3 {
        actual: float32 = pixels[index][channel];
        check(abs(actual - wanted[channel]) <= tolerance, tprint("% pixel % is %, expected %", name, index, pixels[index], wanted));
    }
}

add_lamps :: (count: s64) {
    begin_blend_mode(.ADDITIVE);
    for 1..count draw_rectangle(0, 0, EDGE, EDGE / 2, LAMP);
    end_blend_mode();
}

draw_three_lamps :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
    clear_background(BLANK);
    draw_rectangle(0, 0, EDGE / 2, EDGE, BLACK);
    add_lamps(3);
    end_texture_mode();
}

check_reading :: () {
    target := load_target(2, 1, FLOAT);
    defer unload_render_texture(target);
    begin_texture_mode(target);
    clear_background(BLANK);
    faint := Color.{200, 100, 50, 3};
    draw_pixel(1, 0, faint);
    end_texture_mode();
    image, error := load_image_from_texture(target.texture);
    check(!error, error);
    defer unload_image(image);
    ok:, error = image_format(*image, .UNCOMPRESSED_R8G8B8A8);
    check(ok, error);
    colors := cast(*Color) image.data.data;
    check(!colors[0].r && !colors[0].a && memcmp(*colors[1], *faint, size_of(Color)) == 0,
          tprint("a faint color comes back as % beside %", colors[1], colors[0]));

    lamps := load_target(EDGE, EDGE, FLOAT);
    defer unload_render_texture(lamps);
    draw_three_lamps(lamps);
    expected: [EDGE * EDGE] Pixel;
    for * expected {
        it.* = pixel(0, 0, 0, ifx it_index % EDGE < EDGE / 2 then 1 else 0);
        if it_index < EDGE * EDGE / 2 it.* = pixel(1.8, 1.2, 0.6, 1);
    }
    check_pixels(lamps, expected, 0.003, "added lights");
}

check_updates :: () {
    target := load_target(2, 2, FLOAT);
    pixels := Pixel.[pixel(4, 0.5, 0.25, 0.5), pixel(0.5, 0.25, 1, 2), pixel(0, 0, 0, 0), pixel(16, 8, 0, 0.25)];
    ok, error := update_texture(target.texture, array_view(bytes_of(pixels), 0, 31));
    check_rejected(ok, error, "The changed part needs 8 bytes for each pixel.");
    ok, error = update_texture(target.texture, bytes_of(pixels));
    check(ok, error);
    pixels[1] = pixel(0.5, 0.25, 1, 1);
    check_pixels(target, pixels, 0, "whole update");
    changed := Pixel.[pixel(0.5, 0, 32, 1)];
    ok, error = update_texture(target.texture, .{1, 0, 1, 1}, bytes_of(changed));
    check(ok, error);
    pixels[1] = changed[0];
    check_pixels(target, pixels, 0, "partial update");

    target, error = resize_render_texture(target, 1, 1);
    check(!error && target.texture.format == FLOAT, error);
    ok, error = update_texture(target.texture, bytes_of(changed));
    check(ok, error);
    check_pixels(target, changed, 0, "resized render texture");
    unload_render_texture(target);
}

draw_shrunken :: (quad: Mesh, target: RenderTexture2D, x: float32, y: float32, size: float32) {
    half := size / 2;
    begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    ok, error := draw_mesh(quad, showing(target.texture), matrix_of(.{
        x_axis = .{half, 0, 0}, y_axis = .{0, half, 0}, offset = .{x + half - WIDTH / 2, HEIGHT / 2 - y - half, -HEIGHT / 2}}));
    check(ok, error);
    end_mode_3d();
}

load_checkers :: () -> RenderTexture2D {
    target := load_target(8, 8, FLOAT);
    pixels: [64] Pixel;
    for * pixels {
        value: float32 = ifx (it_index % 8 + it_index / 8) % 2 then 1.2 else 0;
        it.* = pixel(value, value, value, 1);
    }
    ok, error := update_texture(target.texture, bytes_of(pixels));
    check(ok, error);
    ok, error = gen_texture_mipmaps(*target.texture);
    check(ok && target.texture.mipmaps == 4, error);
    ok, error = set_texture_filter(target.texture, .TRILINEAR);
    check(ok, error);
    ok, error = set_texture_wrap(target.texture, .CLAMP);
    check(ok, error);
    return target;
}

draw_scene :: (byte_target: RenderTexture2D, float_target: RenderTexture2D, copy: RenderTexture2D, quad: Mesh, checkers: RenderTexture2D) {
    begin_drawing();
    clear_background(PANEL);
    draw_shrunken(quad, checkers, 100, 50, 2);
    draw_three_lamps(byte_target);
    draw_three_lamps(float_target);
    draw_texture(byte_target.texture, 0, 0);
    draw_texture(byte_target.texture, 50, 0, THIRD);
    draw_texture(float_target.texture, 100, 0);
    draw_texture(float_target.texture, 150, 0, THIRD);
    begin_texture_mode(float_target);
    add_lamps(1);
    end_texture_mode();
    draw_texture(float_target.texture, 0, 50, THIRD);
    begin_texture_mode(copy);
    clear_background(BLANK);
    draw_texture(float_target.texture, 0, 0);
    end_texture_mode();
    draw_texture(copy.texture, 50, 50, THIRD);
    ok, error := end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := PANEL;
    column, row := x / 50, y / 50;
    left, top := x % 50, y % 50;
    pictures := ifx row == 0 then 4 else ifx row == 1 then 2 else 0;
    if column < pictures && left < EDGE && top < EDGE {
        if left < EDGE / 2 color = BLACK;
        if top < EDGE / 2 {
            color = ifx column % 2 then LAMP else .{255, 255, 153, 255};
            if row == 0 && column == 1 color = .{85, 85, 51, 255};
            if row == 1 color = .{204, 136, 68, 255};
        }
    }
    if x >= 100 && x < 102 && y >= 50 && y < 52 color = .{153, 153, 153, 255};
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: float_targets.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    check(set_clip_planes(0.1, 1000), "set clip planes");
    unsupported:, error = load_render_texture(4, 4, .UNCOMPRESSED_R32G32B32A32);
    check_rejected(unsupported.id != 0, error, "A render texture needs the format UNCOMPRESSED_R8G8B8A8 or UNCOMPRESSED_R16G16B16A16.");
    check_reading();
    check_updates();

    quad:, error = mesh_from(WIDE_QUAD, QUAD_INDICES);
    check(!error, error);
    load_byte_target: (width: int, height: int) -> RenderTexture2D, string = load_render_texture;
    byte_target:, error = load_byte_target(EDGE, EDGE);
    check(byte_target.texture.format == .UNCOMPRESSED_R8G8B8A8, error);
    float_target, copy := load_target(EDGE, EDGE, FLOAT), load_target(EDGE, EDGE, FLOAT);
    checkers := load_checkers();
    for 1..3 draw_scene(byte_target, float_target, copy, quad, checkers);
    file := tprint("%/float_targets.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    print("PASS float render textures\n");
}
