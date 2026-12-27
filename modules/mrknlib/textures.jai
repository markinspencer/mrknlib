Texture2D :: struct {
    id: u64;
    width, height: s32;
    mipmaps: s32 = 1;
    format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
}

RenderTexture2D :: struct {
    id: u64;
    texture: Texture2D;
}

TextureFilter :: renderer_types.TextureFilter;

create_texture :: (width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_texture(window.handle, drawable_width, drawable_height, width, height, pixels, stride);
    if error return .{}, error;
    return .{id = id, width = width, height = height}, "";
}

create_texture_with_mipmaps :: (width: s32, height: s32, pixels: [] u8, stride: s64 = 0) -> Texture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_texture(window.handle, drawable_width, drawable_height,
                                        width, height, pixels, stride, mipmaps = true);
    if error return .{}, error;
    return .{id = id, width = width, height = height, mipmaps = full_mip_levels(width, height)}, "";
}

load_texture :: (file_name: string) -> Texture2D, string {
    texture, error := open_texture_file(file_name);
    if error log_error("%", error);
    return texture, error;
}

load_render_texture :: (width: s32, height: s32) -> RenderTexture2D, string {
    target, error := create_render_texture(width, height);
    if error log_error("%", error);
    return target, error;
}

resize_render_texture :: (target: RenderTexture2D, width: s32, height: s32) -> RenderTexture2D, string {
    if !is_render_texture_valid(target) return .{}, "Provide a live render texture to resize_render_texture().";
    if target.id == frame.output_id return .{}, "Call end_texture_mode() before resizing the active render texture.";
    replacement, error := create_render_texture(width, height);
    if error return .{}, error;
    unload_render_texture(target);
    return replacement, "";
}

is_texture_valid :: (texture: Texture2D) -> bool {
    width := backend.texture_size(texture.id);
    return window.handle != null && width > 0;
}

is_render_texture_valid :: (target: RenderTexture2D) -> bool {
    return window.handle != null && backend.is_render_target(target.id);
}

unload_texture :: (texture: Texture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if texture.id && texture.id == frame.output_id return false, "Call end_texture_mode() before unloading the active render texture.";
    if !backend.release_texture(texture.id) return false, "Provide a live texture. This one is empty or already unloaded.";
    return true, "";
}

unload_render_texture :: (target: RenderTexture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if !backend.is_render_target(target.id) return false, "Provide a live render texture. This one is empty, already unloaded or an ordinary texture.";
    ok, error := unload_texture(.{id = target.id});
    return ok, error;
}

draw_texture :: (texture: Texture2D, x: s32, y: s32, tint: Color = WHITE) -> bool, string {
    ok, error := draw_texture(texture, .{xx x, xx y}, tint);
    return ok, error;
}

draw_texture :: (texture: Texture2D, position: Vector2, tint: Color = WHITE) -> bool, string {
    ok, error := draw_texture(texture, position, 0, 1, tint);
    return ok, error;
}

draw_texture :: (texture: Texture2D, position: Vector2, rotation: float32, scale: float32, tint: Color = WHITE) -> bool, string {
    source := Rectangle.{0, 0, xx texture.width, xx texture.height};
    ok, error := draw_texture(texture, source, .{position.x, position.y, source.width * scale, source.height * scale}, .{}, rotation, tint);
    return ok, error;
}

draw_texture :: (texture: Texture2D, source: Rectangle, position: Vector2, tint: Color = WHITE) -> bool, string {
    ok, error := draw_texture(texture, source, .{position.x, position.y, source.width, source.height}, .{}, 0, tint);
    return ok, error;
}

draw_texture :: (texture: Texture2D, source: Rectangle, dest: Rectangle, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string {
    scope_error := draw_2d_scope_error("draw_texture");
    if scope_error return false, scope_error;
    region := Source_Region.{source.x, source.y, source.x + source.width, source.y + source.height};
    if source.width < 0 region.left, region.right = source.x - source.width, source.x;
    if source.height < 0 region.top, region.bottom = source.y - source.height, source.y;
    placed := Placed_Rectangle.{dest.x, dest.y, Math.abs(dest.width), Math.abs(dest.height), origin, rotation};
    ok, error := append_texture(texture, region, placed, tint);
    return ok, error;
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

Math :: #import "Math";
Win :: #import "Windows";
renderer_types :: #import "mrknlib/renderer_types";
Image_Codec :: #import "Extensions/Image";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;

MAX_TEXTURE_FILE_BYTES :: 128 * 1024 * 1024;
MAX_TEXTURE_FILE_EDGE :: 16384;
MAX_TEXTURE_FILE_PIXELS :: 16777216;

open_texture_file :: (file_name: string) -> Texture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    if !file_name return .{}, "Provide a BMP, PNG, or JPEG file path.";
    for byte: file_name if byte == 0 return .{}, "The texture path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(file_name), "rb");
    if !file return .{}, tprint("Could not open % (%).", file_name, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    texture, error := upload_texture_file(file);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    return texture, "";
}

create_render_texture :: (width: s32, height: s32) -> RenderTexture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_render_target(window.handle, drawable_width, drawable_height, width, height);
    if error return .{}, error;
    return .{id, .{id = id, width = width, height = height}}, "";
}

upload_texture_file :: (file: *SDL_IOStream) -> Texture2D, string {
    signature: [8] u8;
    count := SDL_ReadIO(file, signature.data, signature.count);
    format := Image_Codec.Image_File_Format.UNKNOWN;
    if count >= 2 {
        if memcmp(signature.data, "BM".data, 2) == 0 format = .BMP;
        if memcmp(signature.data, "\xff\xd8".data, 2) == 0 format = .JPEG;
    }
    if count == 8 && memcmp(signature.data, "\x89PNG\r\n\x1a\n".data, 8) == 0 format = .PNG;
    if format == .UNKNOWN return .{}, "Unrecognized image signature. Use a BMP, PNG, or JPEG file.";
    if SDL_SeekIO(file, 0, SDL_IO_SEEK_SET) < 0 return .{}, "Could not seek to the start of the texture file.";
    if format == .BMP return upload_bmp(file);
    return upload_compressed_image(file, format);
}

upload_compressed_image :: (file: *SDL_IOStream, format: Image_Codec.Image_File_Format) -> Texture2D, string {
    size := SDL_GetIOSize(file);
    if size <= 0 return .{}, "Could not determine the size of the image file.";
    if size > MAX_TEXTURE_FILE_BYTES return .{}, "PNG and JPEG texture files must be at most 128 MiB.";

    bytes := cast(u64) size;
    data: [] u8 = .{size, cast(*u8) SDL_malloc(bytes)};
    if !data.data return .{}, "Could not allocate memory for the image file.";
    defer SDL_free(data.data);
    if SDL_ReadIO(file, data.data, bytes) != bytes return .{}, "Incomplete image file.";
    if format == .JPEG && (size < 4 || data[size - 2] != 0xff || data[size - 1] != 0xd9) {
        return .{}, "Incomplete JPEG: expected an end-of-image marker at the end of the file.";
    }

    options := Image_Codec.Decode_Options.{max_pixels = MAX_TEXTURE_FILE_PIXELS, format = format};
    info, header_error := Image_Codec.read_image_info(data, options);
    if header_error.kind == .TOO_LARGE ||
       info.width > MAX_TEXTURE_FILE_EDGE || info.height > MAX_TEXTURE_FILE_EDGE {
        return .{}, "PNG and JPEG textures must be at most 16384 pixels on each edge and 16777216 pixels in total.";
    }
    if header_error.kind != .NONE return .{}, tprint("Invalid % header: %.", format, header_error.message);

    image, decode_error := Image_Codec.decode_image_as(data, .RGBA8, options);
    if decode_error.kind != .NONE return .{}, tprint("Could not decode % pixels: %.", format, decode_error.message);
    defer Image_Codec.free(*image);
    return create_texture(image.width, image.height, image.pixels);
}

upload_bmp :: (file: *SDL_IOStream) -> Texture2D, string {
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
            color := Color.{source[i+2], source[i+1], source[i], 255};
            if channels == 4 color.a = source[i+3];
            destination[x] = color;
        }
    }
    return create_texture(width, height, pixels);
}
