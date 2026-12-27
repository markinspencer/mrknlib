#import "Basic";
#import "File";
#import "String";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "texture_readback.jai";
#load "../../examples/external/images/scene.jai";

EXPECTED_ALPHA :: u8.[241,25,52,255, 31,223,104,0, 60,171,231,85,
                      21,72,249,170, 227,179,43,255, 180,57,126,85];
LEFT_ALPHA_RGB :: [3] u8.[.[241,25,52], .[18,36,54], .[32,81,113],
                          .[20,60,184], .[227,179,43], .[72,43,78]];
RIGHT_ALPHA_RGB :: [3] u8.[.[241,25,52], .[222,210,198], .[168,197,209],
                           .[88,118,232], .[227,179,43], .[208,159,174]];
JPEG_WIDTH :: 48;
JPEG_HEIGHT :: 32;
JPEG_BYTES :: JPEG_WIDTH * JPEG_HEIGHT * 4;
JPEG_MAX_ERROR :: 3;
JPEG_MEAN_ERROR :: 1.0;

jpeg_pixels: [JPEG_BYTES] u8;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

check_alpha :: (texture: m.Texture2D) {
    check(texture.id != 0 && texture.width == 3 && texture.height == 2, "PNG dimensions");
    pixels: [24] u8;
    ok, error := backend.read_texture(texture.id, pixels);
    check(ok && !error, tprint("PNG readback %", error));
    check(memcmp(pixels.data, EXPECTED_ALPHA.data, pixels.count) == 0, tprint("PNG RGBA mismatch %", pixels));
    print("PNG 3x2 exact RGBA %\n", pixels);
}

check_jpeg :: (texture: m.Texture2D, reference_path: string) {
    check(texture.id != 0 && texture.width == JPEG_WIDTH && texture.height == JPEG_HEIGHT, "JPEG dimensions");
    reference, read := read_entire_file(reference_path);
    check(read && reference.count == JPEG_BYTES, tprint("Read independent JPEG RGBA reference %", reference_path));
    defer free(reference);

    ok, error := backend.read_texture(texture.id, jpeg_pixels);
    check(ok && !error, tprint("JPEG readback %", error));
    maximum, sum: s64;
    for pixel: 0..JPEG_WIDTH * JPEG_HEIGHT - 1 {
        first := pixel * 4;
        if jpeg_pixels[first + 3] != 255 || reference[first + 3] != 255 {
            check(false, tprint("JPEG pixel % has nonopaque alpha", pixel));
        }
        for channel: first..first + 2 {
            difference := cast(s64) jpeg_pixels[channel] - cast(s64) reference[channel];
            if difference < 0 difference = -difference;
            if difference > maximum maximum = difference;
            sum += difference;
        }
    }
    mean := cast(float64) sum / (JPEG_WIDTH * JPEG_HEIGHT * 3);
    print("JPEG 48x32 all alpha 255; RGB max error % mean error % across % channels\n",
          maximum, mean, JPEG_WIDTH * JPEG_HEIGHT * 3);
    check(maximum <= JPEG_MAX_ERROR && mean <= JPEG_MEAN_ERROR, "JPEG RGB exceeds declared bounds");
}

pixel_at :: (x: s64, y: s64) -> [3] u8 {
    left := x < 200;
    local_x := x % 200 - 28;
    if local_x >= 0 && local_x < 144 {
        if y >= 20 && y < 116 {
            pixel := ((y - 20) / 48) * 3 + local_x / 48;
            return ifx left then LEFT_ALPHA_RGB[pixel] else RIGHT_ALPHA_RGB[pixel];
        }
        if y >= 128 && y < 224 {
            first := (((y - 128) / 3) * JPEG_WIDTH + local_x / 3) * 4;
            return .[jpeg_pixels[first], jpeg_pixels[first + 1], jpeg_pixels[first + 2]];
        }
    }
    if left return .[18,36,54];
    return .[222,210,198];
}

reject :: (path: string, diagnostic: string) {
    texture, error := m.load_texture(path);
    check(texture.id == 0 && texture.width == 0 && texture.height == 0 &&
          contains(error, path) && contains(error, diagnostic) && !m.unload_texture(texture),
          tprint("Expected zero texture and % for %, got % %", diagnostic, path, texture, error));
    print("Rejected %\n", error);
}

check_large :: (path: string) {
    WIDTH :: 4097;
    HEIGHT :: 4096;
    texture, error := m.load_texture(path);
    check(!error && texture.width == WIDTH && texture.height == HEIGHT, tprint("Load % % %", path, texture, error));
    pixels := NewArray(WIDTH * HEIGHT * 4, u8);
    defer array_free(pixels);
    ok, reason := backend.read_texture(texture.id, pixels);
    check(ok && !reason, tprint("Large PNG readback %", reason));
    first := array_view(pixels, 0, 4);
    last := array_view(pixels, pixels.count - 4, 4);
    check(memcmp(first.data, u8.[0, 0, 0, 255].data, 4) == 0 && memcmp(last.data, u8.[200, 200, 200, 255].data, 4) == 0,
          tprint("Large PNG corners % %", first, last));
    check(m.unload_texture(texture), "Release large PNG");
    print("PNG %x% first % last %\n", WIDTH, HEIGHT, first, last);
}

copy_asset :: (source: string, destination: string) {
    data, read := read_entire_file(source);
    check(read, tprint("Read %", source));
    defer free(data);
    check(write_entire_file(destination, data), tprint("Write %", destination));
}

exercise_files :: (inputs: string, output: string) {
    reject(tprint("%/missing.png", inputs), "does not exist");
    reject(tprint("%/invalid.png", inputs), "do not start like a known image file");
    reject(tprint("%/truncated.png", inputs), "truncated PNG");
    reject(tprint("%/truncated.jpg", inputs), "cut short");
    reject(tprint("%/no-end.jpg", inputs), "cut short");
    reject(tprint("%/bad-header.png", inputs), "PNG chunk checksum mismatch");
    reject(tprint("%/bad-header.jpg", inputs), "bad frame header");
    reject(tprint("%/wide.png", inputs), "device limits");
    reject(tprint("%/wide.jpg", inputs), "device limits");
    check_large(tprint("%/large.png", inputs));

    path := tprint("%/reload.png", output);
    copy_asset(tprint("%/truncated.png", inputs), path);
    reject(path, "truncated PNG");
    original, path_error := m.package_asset_path("alpha.png");
    check(!path_error, path_error);
    copy_asset(original, path);
    repaired, error := m.load_texture(path);
    check(!error, error);
    check(file_delete(path), "Delete corrected asset after it loads");
    check_alpha(repaired);
    check(m.unload_texture(repaired), "Release corrected PNG");
    print("Reloaded corrected PNG in the same window\n");
}

exercise_override :: () {
    scene, error := load_image_scene("override/alpha.png");
    check(!error, error);

    pixels: [24] u8;
    ok, reason := backend.read_texture(scene.alpha.id, pixels);
    check(ok && !reason, tprint("Read explicit PNG override %", reason));
    for offset: 0..5 {
        first := offset * 4;
        check(pixels[first] == 211 && pixels[first + 1] == 44 &&
              pixels[first + 2] == 199 && pixels[first + 3] == 255, "Explicit override pixel mismatch");
    }
    check(release_image_scene(scene), "Release override scene");
    missing_path := "override/missing/alpha.png";
    missing, detail := load_image_scene(missing_path);
    check(!missing.alpha.id && !missing.patches.id &&
          contains(detail, missing_path) && contains(detail, "does not exist"),
          tprint("Missing explicit override must report its path, got %", detail));
    print("Explicit override pixels and missing override path matched\n");
}

open :: (title: string) {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(IMAGE_WINDOW_WIDTH, IMAGE_WINDOW_HEIGHT, title);
    check(ok && !error, tprint("Open window %", error));
    m.poll_input_events();
}

close :: (scene: Image_Scene) {
    m.close_window();
    width, height := m.get_render_width(), m.get_render_height();
    check(m.window_should_close() && width == 0 && height == 0, "Window closed with no drawable");
    for texture: m.Texture2D.[scene.alpha, scene.patches] {
        pixels: [JPEG_BYTES] u8;
        ok, error := backend.read_texture(texture.id, pixels);
        check(!ok && error && !m.unload_texture(texture), "Reject closed-window texture ID");
    }
}

exercise_scene :: (title: string, output: string, reference: string, stale: Image_Scene = .{}) -> Image_Scene {
    scene, error := load_image_scene();
    check(!error, error);
    check_alpha(scene.alpha);
    check_jpeg(scene.patches, reference);

    owner, begin_error := m.begin_frame(IMAGE_BACKGROUND_LEFT);
    check(owner.status == .READY && !begin_error, tprint("Begin frame %", begin_error));
    for texture: m.Texture2D.[stale.alpha, stale.patches] {
        if !texture.id continue;
        drawn, diagnostic := m.draw_texture(texture, .{});
        check(!drawn && diagnostic && !m.unload_texture(texture), "Reject stale image after reopen");
    }
    error = draw_image_scene(scene);
    check(!error, error);
    check(release_image_scene(scene), "Release images with sprites queued");
    for texture: m.Texture2D.[scene.alpha, scene.patches] {
        drawn, diagnostic := m.draw_texture(texture, .{});
        check(!drawn && diagnostic && !m.unload_texture(texture), "Reject newly released image");
    }
    ok: bool;
    _, error, ok = m.end_frame(owner);
    check(ok && !error, tprint("End frame %", error));
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    check(capture.check_image(title, output, IMAGE_WINDOW_WIDTH, IMAGE_WINDOW_HEIGHT, pixel_at),
          tprint("Capture released sprites %", output));
    return scene;
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 3, "usage: image_formats.exe INPUTS_DIRECTORY OUTPUT_DIRECTORY");
    inputs := args[1];
    output := args[2];
    reference := tprint("%/jpeg-reference.rgba", inputs);
    title := sprint("mrknlib images %", Win.GetCurrentProcessId());
    defer free(title);

    open(title);
    exercise_files(inputs, output);
    exercise_override();
    stale := exercise_scene(title, tprint("%/queued.bmp", output), reference);
    close(stale);

    open(title);
    reopened := exercise_scene(title, tprint("%/reopened.bmp", output), reference, stale);
    close(reopened);
    print("PASS % PNG and JPEG textures\n", DRAWING_RENDERER);
}
