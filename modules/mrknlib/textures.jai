Texture :: struct {
    id: u64;
    width, height: s32;
}

create_texture :: (width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture, string {
    if window.handle == null return .{}, "Open a window before creating a texture.";
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_texture(window.handle, drawable_width, drawable_height, width, height, pixels, stride);
    if error return .{}, error;
    return .{id, width, height}, "";
}

load_texture :: (path: string) -> Texture, string {
    if window.handle == null return .{}, "Open a window before loading a texture.";
    if !path return .{}, "Provide a BMP file path.";
    for byte: path if byte == 0 return .{}, "Texture path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    texture, error := upload_bmp(file);
    if error return .{}, tprint("Could not load %. %", path, error);
    return texture, "";
}

create_render_target :: (width: s32, height: s32) -> Texture, string {
    if window.handle == null return .{}, "Open a window before creating a render target.";
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_render_target(window.handle, drawable_width, drawable_height, width, height);
    if error return .{}, error;
    return .{id, width, height}, "";
}

resize_render_target :: (target: Texture, width: s32, height: s32) -> Texture, string {
    if !backend.is_render_target(target.id) return .{}, "Provide a live render target to resize.";
    if target.id == frame.output_id return .{}, "Call end_target() before resizing the active render target.";
    replacement, error := create_render_target(width, height);
    if error return .{}, error;
    backend.release_texture(target.id);
    return replacement, "";
}

release_texture :: (texture: Texture) -> bool {
    return window.handle != null && texture.id != frame.output_id && backend.release_texture(texture.id);
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

Math :: #import "Math";
Win :: #import "Windows";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;
platform :: #import "mrknlib/platform"(Button_State);
using platform;

upload_bmp :: (file: *SDL_IOStream) -> Texture, string {
    header: Win.BITMAPFILEHEADER;
    info: Win.BITMAPINFOHEADER;
    if SDL_ReadIO(file, *header, size_of(Win.BITMAPFILEHEADER)) != size_of(Win.BITMAPFILEHEADER) ||
       SDL_ReadIO(file, *info, size_of(Win.BITMAPINFOHEADER)) != size_of(Win.BITMAPINFOHEADER) {
        return .{}, "Incomplete BMP header.";
    }
    if header.bfType != 0x4d42 || info.biSize != size_of(Win.BITMAPINFOHEADER) ||
       info.biPlanes != 1 || info.biCompression != Win.BI_RGB || (info.biBitCount != 24 && info.biBitCount != 32) {
        return .{}, "Expected a 24-bit or 32-bit uncompressed BMP with a BITMAPINFOHEADER.";
    }
    width := info.biWidth;
    if width <= 0 || info.biHeight == 0 || info.biHeight == -2147483648 return .{}, "Invalid BMP dimensions.";
    height := Math.abs(info.biHeight);
    channels := cast(u64) info.biBitCount / 8;
    pitch := (cast(u64) width * channels + 3) / 4 * 4;
    bytes := pitch * cast(u64) height;
    if header.bfOffBits < size_of(Win.BITMAPFILEHEADER) + info.biSize ||
       header.bfSize != SDL_GetIOSize(file) || bytes + header.bfOffBits > header.bfSize ||
       (info.biSizeImage != 0 && info.biSizeImage != bytes) {
        return .{}, "Invalid BMP size or incomplete pixel data.";
    }
    if SDL_SeekIO(file, header.bfOffBits, SDL_IO_SEEK_SET) < 0 return .{}, "Could not seek to the BMP pixels.";

    count := cast(s64) width * height * 4;
    pixels: [] u8 = .{count, cast(*u8) SDL_malloc(cast(u64) count)};
    if !pixels.data return .{}, "Could not allocate memory for BMP pixels.";
    defer SDL_free(pixels.data);

    for y: 0..height-1 {
        row := y;
        if info.biHeight > 0 row = height - 1 - y;
        source := pixels.data + cast(s64) row * width * 4;
        if SDL_ReadIO(file, source, pitch) != pitch return .{}, "Incomplete BMP pixel row.";
        destination := cast(*Color) source;
        for < x: 0..width-1 {
            i := cast(u64) x * channels;
            color := Color.{red = source[i+2], green = source[i+1], blue = source[i]};
            if channels == 4 color.alpha = source[i+3];
            destination[x] = color;
        }
    }
    return create_texture(width, height, pixels);
}
