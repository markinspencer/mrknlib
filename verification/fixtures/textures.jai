#import "Basic";
#import "File";
#import "String";
files :: #import "File_Utilities";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "texture_readback.jai";
#load "present_clear.jai";

BITMAP :: "verification/fixtures/texture.bmp";
FILE_RGBA :: u8.[255, 17, 3, 255, 13, 61, 203, 0, 4, 117, 57, 128,
                 31, 47, 233, 64, 221, 101, 6, 199, 2, 5, 9, 254];
RAW_RGBA :: u8.[19, 41, 201, 0, 78, 97, 109, 7, 207, 52, 21, 255,
                3, 113, 87, 184, 128, 132, 249, 225, 251, 229, 17, 63];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

check_pixels :: (name: string, texture: mrknlib.Texture2D, expected: [24] u8) {
    check(texture.id != 0 && texture.width == 3 && texture.height == 2, tprint("% texture %", name, texture));
    actual: [24] u8;
    memset(actual.data, 0xcd, actual.count);
    ok, error := backend.read_texture(texture.id, actual);
    check(ok && !error, tprint("% readback %", name, error));
    check(memcmp(actual.data, expected.data, actual.count) == 0,
          tprint("% expected RGBA %, got %", name, expected, actual));
    print("% id % RGBA %\n", name, texture.id, actual);
}

check_stale :: (texture: mrknlib.Texture2D) {
    pixels: [24] u8;
    ok, error := backend.read_texture(texture.id, pixels);
    check(!ok && error.count > 0, tprint("read invalid id %", texture.id));
    check(!mrknlib.unload_texture(texture), tprint("released invalid id %", texture.id));
    print("Rejected stale id %\n", texture.id);
}

check_rejected :: (name: string, texture: mrknlib.Texture2D, error: string) {
    check(!texture.id && !texture.width && !texture.height && error.count > 0,
          tprint("% returned % %", name, texture, error));
    print("Rejected % (%)\n", name, error);
}

reject_raw :: (name: string, width: s32, height: s32, pixels: [] u8, stride: s64 = 0) {
    texture, error := mrknlib.create_texture(width, height, pixels, stride);
    check_rejected(name, texture, error);
}

reject_file :: (name: string, path: string) {
    texture, error := mrknlib.load_texture(path);
    check_rejected(name, texture, error);
}

check_variant :: (name: string, path: string, data: string, expected: [24] u8) {
    check(write_entire_file(path, data), tprint("write %", name));
    texture, error := mrknlib.load_texture(path);
    check(!error, error);
    check(file_delete(path), tprint("delete %", name));
    check_pixels(name, texture, expected);
    check(mrknlib.unload_texture(texture), tprint("release %", name));
}

check_file_variants :: (directory: string) {
    data, ok := read_entire_file(BITMAP);
    check(ok && data.count == 78, "read 78-byte fixture");
    defer free(data);
    path := tprint("%/variant.bmp", directory);
    check(!files.file_exists(path), "use a fresh output directory");
    reject_file("missing file", path);
    reject_file("empty path", "");
    reject_file("embedded null", tprint("%\0extra", BITMAP));

    check(write_entire_file(path, data.data, 77), "truncate final pixel");
    reject_file("truncated pixel", path);
    check(file_delete(path), "delete truncated file");

    data.data[0] = 0;
    check(write_entire_file(path, data), "write malformed header");
    reject_file("invalid BMP signature", path);
    check(file_delete(path), "delete malformed file");

    data.data[0] = #char "B";
    for offset: s64.[57, 61, 65, 69, 73, 77] data.data[offset] = 0;
    check_variant("Transparent BMP", path, data, .[255, 17, 3, 0, 13, 61, 203, 0, 4, 117, 57, 0,
                                                  31, 47, 233, 0, 221, 101, 6, 0, 2, 5, 9, 0]);

    height: s32 = -2;
    memcpy(data.data + 22, *height, size_of(s32));
    data.data[28] = 24;
    bgr := u8.[3, 17, 255, 203, 61, 13, 57, 117, 4, 10, 20, 30,
               233, 47, 31, 6, 101, 221, 9, 5, 2, 40, 50, 60];
    memcpy(data.data + 54, bgr.data, bgr.count);
    check_variant("Top-down BMP", path, data, .[255, 17, 3, 255, 13, 61, 203, 255, 4, 117, 57, 255,
                                               31, 47, 233, 255, 221, 101, 6, 255, 2, 5, 9, 255]);
}

present :: (title: string, file: string, rgb: [3] u8) {
    mrknlib.poll_input_events();
    ok, error := present_clear(.{rgb[0], rgb[1], rgb[2], 255});
    check(ok && !error, tprint("present_clear %", error));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_clear(title, file, rgb), file);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: textures.exe OUTPUT_DIRECTORY");
    directory := args[1];
    title := sprint("mrknlib textures %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    reject_raw("no window", 3, 2, RAW_RGBA);
    reject_file("no window", BITMAP);
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    mrknlib.poll_input_events();
    check_stale(.{});
    reject_raw("zero width", 0, 2, RAW_RGBA);
    reject_raw("negative height", 3, -1, RAW_RGBA);
    reject_raw("negative stride", 3, 2, RAW_RGBA, -1);
    reject_raw("short stride", 3, 2, RAW_RGBA, 11);
    reject_raw("short packed data", 3, 2, array_view(RAW_RGBA, 0, 23));
    reject_raw("stride overflow", 3, 3, RAW_RGBA, 0x7fffffffffffffff);
    reject_raw("size overflow", 0x7fffffff, 0x7fffffff, RAW_RGBA);

    source := u8.[19, 41, 201, 0, 78, 97, 109, 7, 207, 52, 21, 255, 10, 20, 30,
                  3, 113, 87, 184, 128, 132, 249, 225, 251, 229, 17, 63];
    reject_raw("short padded data", 3, 2, array_view(source, 0, 26), 15);
    raw, image: mrknlib.Texture2D;
    {
        push_allocator(temp);
        raw, error = mrknlib.create_texture(3, 2, source, stride = 15);
        check(!error, error);
        memset(source.data, 0, source.count);
        image, error = mrknlib.load_texture(BITMAP);
        check(!error, error);
    }
    reset_temporary_storage();
    bytes := context.temporary_storage.size;
    memset(talloc(bytes), 0, bytes);
    print("Reused % temporary bytes\n", bytes);
    small: [23] u8;
    ok, error = backend.read_texture(raw.id, small);
    check(!ok && error.count > 0, "reject short readback buffer");
    check_pixels("Padded raw", raw, RAW_RGBA);
    check_pixels("BMP", image, FILE_RGBA);
    check_file_variants(directory);
    present(title, tprint("%/uploaded.bmp", directory), .[17, 83, 211]);

    print("BEGIN pending upload\n");
    pending, reason := mrknlib.create_texture(3, 2, FILE_RGBA);
    check(pending.id != 0 && !reason, reason);
    check(mrknlib.unload_texture(pending), "release pending upload");
    print("Released pending id %\n", pending.id);
    check_stale(pending);
    check_stale(.{});
    print("BEGIN replacement\n");
    replacement, detail := mrknlib.create_texture(3, 2, RAW_RGBA);
    check(replacement.id != 0 && !detail, detail);
    check_stale(pending);
    check_pixels("Packed replacement", replacement, RAW_RGBA);

    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    window := windows[0];
    SDL.SDL_free(windows);
    check(SDL.SDL_SetWindowSize(window, 520, 320) && SDL.SDL_SyncWindow(window), "resize");
    present(title, tprint("%/resized.bmp", directory), .[229, 121, 34]);
    w, h := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(w == 520 && h == 320, "resized drawable");
    check_pixels("BMP after resize", image, FILE_RGBA);
    check_pixels("Replacement after resize", replacement, RAW_RGBA);
    check_stale(pending);
    check(mrknlib.unload_texture(replacement) && mrknlib.unload_texture(image), "release live textures");
    check_stale(replacement);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close with live texture");
    check_stale(raw);

    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error = mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("reopen %", error));
    fresh, message := mrknlib.load_texture(BITMAP);
    check(!message, message);
    check_stale(raw);
    check_stale(pending);
    check_pixels("BMP after reopen", fresh, FILE_RGBA);
    check(mrknlib.unload_texture(fresh), "release after reopen");
    present(title, tprint("%/reopened.bmp", directory), .[40, 179, 102]);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close after reopen");
    print("PASS % textures\n", renderer_protocol_backend(DRAWING_RENDERER));
}
