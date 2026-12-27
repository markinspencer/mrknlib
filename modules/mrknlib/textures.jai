Texture2D :: struct {
    id: u64;
    width, height: s32;
    mipmaps: s32 = 1;
    format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
}

RenderTexture2D :: struct {
    id: u64;
    texture: Texture2D;
    depth: Texture2D;
}

TextureFilter :: renderer_types.TextureFilter;
TextureWrap :: renderer_types.TextureWrap;

load_texture :: (file_name: string) -> Texture2D, string {
    if window.handle == null return .{}, reported(NO_WINDOW);
    image, unusable := load_image(file_name);
    if unusable return .{}, unusable;
    defer unload_image(image);

    texture, error := upload_image(image);
    if error return .{}, reported(tprint("Could not load %. %", file_name, error));
    return texture, "";
}

load_texture_from_image :: (image: Image) -> Texture2D, string {
    texture, error := upload_image(image);
    if error logging.report_error("%", error);
    return texture, error;
}

load_image_from_texture :: (texture: Texture2D) -> Image, string {
    image, error := download_image(texture);
    if error logging.report_error("%", error);
    return image, error;
}

update_texture :: (texture: Texture2D, pixels: [] u8) -> bool, string {
    width, height := backend.texture_size(texture.id);
    ok, error := update_texture(texture, .{0, 0, xx width, xx height}, pixels);
    return ok, error;
}

update_texture :: (texture: Texture2D, rec: Rectangle, pixels: [] u8) -> bool, string {
    #if D3D12 {
        return false, refused_without_vulkan("update_texture");
    } else {
        area, error := changed_area(texture, rec, pixels);
        if error return false, error;
        if !area.width || !area.height return true, "";
        format := stored_format(texture.id);
        changed := array_view(pixels, 0, cast(s64) area.width * area.height * bytes_per_pixel(format));
        if !backend.is_render_target(texture.id) {
            ok:, error = backend.update_texture(texture.id, area, changed);
            return ok, error;
        }
        width, height, has_contents := backend.texture_size(texture.id);
        if !has_contents && (area.width < width || area.height < height) return false, NO_CONTENTS;
        error = make_changeable(texture.id);
        if error return false, error;
        stored := array_copy(changed);
        defer array_free(stored);
        multiply_by_alpha(stored, format);
        ok:, error = backend.update_texture(texture.id, area, stored);
        return ok, error;
    }
}

gen_texture_mipmaps :: (texture: *Texture2D) -> bool, string {
    #if D3D12 {
        return false, refused_without_vulkan("gen_texture_mipmaps");
    } else {
        if window.handle == null return false, NO_WINDOW;
        if !texture return false, NOT_LIVE;
        if is_target_depth(texture.id) return false, ONLY_DRAWN;
        if !backend.texture_size(texture.id) return false, not_a_flat_texture(texture.id, NOT_LIVE);
        if texture.id == frame.output_id return false, STILL_DRAWN;
        error: string;
        if backend.is_render_target(texture.id) {
            _, _, has_contents := backend.texture_size(texture.id);
            if !has_contents return false, NO_CONTENTS;
            error = make_changeable(texture.id);
            if error return false, error;
        }
        levels:, error = backend.generate_mipmaps(texture.id);
        if error return false, error;
        texture.mipmaps = levels;
        return true, "";
    }
}

set_texture_filter :: (texture: Texture2D, filter: TextureFilter) -> bool, string {
    error := ifx is_cubemap(texture.id) then "" else setting_error(texture);
    if error return false, error;
    if filter > .ANISOTROPIC_16X return false, "Choose one of the TextureFilter values.";
    if D3D12 && filter > .TRILINEAR return false, refused_without_vulkan("set_texture_filter", " with an anisotropic filter");
    close_batch();
    has_smaller_levels := backend.set_texture_filter(texture.id, filter);
    #if D3D12 { if filter != .POINT warn_about_filtered_pictures(); }
    if filter == .TRILINEAR && !has_smaller_levels {
        logging.warn("set_texture_filter() found no smaller levels for .TRILINEAR. The texture looks like with .BILINEAR.");
    }
    return true, "";
}

set_texture_wrap :: (texture: Texture2D, wrap: TextureWrap) -> bool, string {
    error := setting_error(texture);
    if error return false, error;
    if wrap > .MIRROR_CLAMP return false, "Choose one of the TextureWrap values.";
    if D3D12 && wrap > .CLAMP return false, refused_without_vulkan("set_texture_wrap", " with a mirrored texture");
    close_batch();
    backend.set_texture_wrap(texture.id, wrap);
    return true, "";
}

load_render_texture :: (width: int, height: int) -> RenderTexture2D, string {
    target, error := load_render_texture(width, height, .UNCOMPRESSED_R8G8B8A8);
    return target, error;
}

load_render_texture :: (width: int, height: int, format: PixelFormat) -> RenderTexture2D, string {
    target, error := create_render_texture(width, height, format);
    if error logging.report_error("%", error);
    return target, error;
}

resize_render_texture :: (target: RenderTexture2D, width: int, height: int) -> RenderTexture2D, string {
    if !is_render_texture_valid(target) return .{}, reported("Provide a live render texture to resize_render_texture().");
    if target.id == frame.output_id return .{}, reported("Call end_texture_mode() before resizing the active render texture.");
    replacement, error := create_render_texture(width, height, stored_format(target.id));
    if error return .{}, reported(error);
    sampling := backend.texture_sampling(target.id);
    backend.set_texture_filter(replacement.id, sampling.filter);
    backend.set_texture_wrap(replacement.id, sampling.wrap);
    unload_render_texture(target);
    return replacement, "";
}

is_texture_valid :: (texture: Texture2D) -> bool {
    width := backend.texture_size(texture.id);
    return window.handle != null && (width > 0 || is_target_depth(texture.id) || is_cubemap(texture.id));
}

is_render_texture_valid :: (target: RenderTexture2D) -> bool {
    return window.handle != null && backend.is_render_target(target.id);
}

unload_texture :: (texture: Texture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if texture.id && texture.id == frame.output_id return false, "Call end_texture_mode() before unloading the active render texture.";
    if is_target_depth(texture.id) return false, "The depth belongs to its render texture. unload_render_texture() frees both.";
    if !backend.release_texture(texture.id) return false, NOT_LIVE;
    return true, "";
}

unload_render_texture :: (target: RenderTexture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if !backend.is_render_target(target.id) return false, "Provide a live render texture. This one is empty, already unloaded or an ordinary texture.";
    ok, error := unload_texture(.{id = target.id});
    return ok, error;
}

draw_texture :: (texture: Texture2D, x: int, y: int) -> bool, string {
    ok, error := draw_texture(texture, x, y, WHITE);
    return ok, error;
}

draw_texture :: (texture: Texture2D, x: int, y: int, tint: Color) -> bool, string {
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
    return ok, warned_about_texture(error);
}

#scope_module

upload_image :: (image: Image) -> Texture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    valid, error := is_image_valid(image);
    if !valid return .{}, error;
    source:, copied:, error = with_rgba8_pixels(image);
    if error return .{}, error;
    defer if copied unload_image(source);

    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id: u64;
    id, error = backend.create_texture(window.handle, drawable_width, drawable_height, image.width, image.height,
                                       source.data, supplied_levels = image.mipmaps);
    if error return .{}, error;
    if image.mipmaps > 1 backend.set_texture_filter(id, .TRILINEAR);
    return .{id = id, width = image.width, height = image.height, mipmaps = image.mipmaps}, "";
}

with_rgba8_pixels :: (image: Image) -> Image, copied: bool, error: string {
    if !bytes_per_pixel(image.format) return .{}, false, "Compressed images cannot become textures yet. Use an uncompressed PixelFormat.";
    if image.format == .UNCOMPRESSED_R8G8B8A8 return image, false, "";
    copy, error := image_copy(image);
    if error return .{}, false, error;
    converted:, error = image_format(*copy, .UNCOMPRESSED_R8G8B8A8);
    if converted return copy, true, "";
    unload_image(copy);
    return .{}, false, error;
}

#scope_file

#import "Basic";

Math :: #import "Math";
Half :: #import "Float16";
renderer_types :: #import "mrknlib/renderer_types";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;

NOT_LIVE :: "Provide a live texture. This one is empty or already unloaded.";
ONLY_DRAWN :: "This is the depth of a render texture. It can be drawn, but not changed or loaded as an image.";
NO_CONTENTS :: "This render texture has no contents. Draw into it after begin_texture_mode() first.";

download_image :: (texture: Texture2D) -> Image, string {
    if window.handle == null return .{}, NO_WINDOW;
    if is_target_depth(texture.id) return .{}, ONLY_DRAWN;
    width, height, has_contents := backend.texture_size(texture.id);
    if !width return .{}, not_a_flat_texture(texture.id, NOT_LIVE);
    if texture.id == frame.output_id return .{}, "Call end_texture_mode() before reading this render texture.";
    if !has_contents return .{}, NO_CONTENTS;

    format := stored_format(texture.id);
    image, error := blank_image(width, height, format);
    if error return .{}, error;
    ok: bool;
    error = finish_drawings_into(texture.id);
    if !error ok, error = backend.read_texture(texture.id, image.data);
    if !ok {
        unload_image(image);
        return .{}, error;
    }
    if backend.is_render_target(texture.id) divide_by_alpha(image.data, format);
    return image, "";
}

stored_format :: (texture_id: u64) -> PixelFormat {
    return ifx backend.is_float_texture(texture_id) then .UNCOMPRESSED_R16G16B16A16 else .UNCOMPRESSED_R8G8B8A8;
}

pixels_as :: (bytes: [] u8, $Pixel: Type) -> [] Pixel {
    return .{bytes.count / size_of(Pixel), cast(*Pixel) bytes.data};
}

setting_error :: (texture: Texture2D) -> string {
    if window.handle == null return NO_WINDOW;
    error := prepare_depth(texture.id);
    if error return error;
    return ifx backend.texture_size(texture.id) then "" else not_a_flat_texture(texture.id, NOT_LIVE);
}

#if !D3D12 {
    make_changeable :: (render_texture_id: u64) -> error: string {
        if window_shows(render_texture_id) return "The window already shows this render texture in the current frame. Change it after end_drawing().";
        return finish_drawings_with(render_texture_id);
    }

    changed_area :: (texture: Texture2D, rec: Rectangle, pixels: [] u8) -> backend.Pixel_Area, error: string {
        if window.handle == null return .{}, NO_WINDOW;
        if is_target_depth(texture.id) return .{}, ONLY_DRAWN;
        width, height := backend.texture_size(texture.id);
        if !width return .{}, not_a_flat_texture(texture.id, NOT_LIVE);
        if texture.id == frame.output_id return .{}, STILL_DRAWN;
        edges := float64.[rec.x, rec.y, rec.width, rec.height];
        for edges if !(it >= 0) || it > 0x7fff_ffff return .{}, OUTSIDE;
        area := backend.Pixel_Area.{cast(s32) rec.x, cast(s32) rec.y, cast(s32) rec.width, cast(s32) rec.height};
        if area.x > width - area.width || area.y > height - area.height return .{}, OUTSIDE;
        format := stored_format(texture.id);
        bytes := cast(s64) area.width * area.height * bytes_per_pixel(format);
        if pixels.count >= bytes && (!bytes || pixels.data) return area, "";
        return .{}, ifx format == .UNCOMPRESSED_R16G16B16A16 then "The changed part needs 8 bytes for each pixel." else
            "The changed part needs 4 bytes for each pixel.";
    }

    multiply_by_alpha :: (bytes: [] u8, format: PixelFormat) {
        if format == .UNCOMPRESSED_R16G16B16A16 {
            for * color: pixels_as(bytes, Half_Color) {
                alpha := counted_alpha(color.*);
                for 0..2 color.*[it] = Half.float32_to_float16(color.*[it] * alpha);
                color.*[3] = Half.float32_to_float16(alpha);
            }
            return;
        }
        for * color: pixels_as(bytes, Color) {
            alpha: s64 = color.a;
            color.r = cast(u8) ((color.r * alpha + 127) / 255);
            color.g = cast(u8) ((color.g * alpha + 127) / 255);
            color.b = cast(u8) ((color.b * alpha + 127) / 255);
        }
    }

    STILL_DRAWN :: "Call end_texture_mode() before changing this render texture.";
    OUTSIDE :: "The changed part must lie inside the texture.";
}

Half_Color :: [4] Half.Float16;

counted_alpha :: (color: Half_Color) -> float32 {
    return clamp(cast(float32) color[3], 0, 1);
}

divide_by_alpha :: (bytes: [] u8, format: PixelFormat) {
    if format == .UNCOMPRESSED_R16G16B16A16 {
        for * color: pixels_as(bytes, Half_Color) {
            alpha := counted_alpha(color.*);
            for 0..2 color.*[it] = Half.float32_to_float16(ifx alpha > 0 then color.*[it] / alpha else 0);
            color.*[3] = Half.float32_to_float16(alpha);
        }
        return;
    }
    for * color: pixels_as(bytes, Color) {
        alpha: s64 = color.a;
        straight :: (value: s64) -> u8 #expand {
            return cast(u8) min((value * 255 + alpha / 2) / alpha, 255);
        }
        color.* = ifx alpha then .{straight(color.r), straight(color.g), straight(color.b), color.a} else BLANK;
    }
}

create_render_texture :: (wanted_width: s64, wanted_height: s64, format: PixelFormat) -> RenderTexture2D, string {
    if window.handle == null return .{}, NO_WINDOW;
    width, height := to_s32(wanted_width), to_s32(wanted_height);
    float := format == .UNCOMPRESSED_R16G16B16A16;
    if !float && format != .UNCOMPRESSED_R8G8B8A8 {
        return .{}, "A render texture needs the format UNCOMPRESSED_R8G8B8A8 or UNCOMPRESSED_R16G16B16A16.";
    }
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, error := backend.create_render_target(window.handle, drawable_width, drawable_height, width, height, float);
    if error return .{}, error;
    return .{
        id = id,
        texture = .{id = id, width = width, height = height, format = format},
        depth = .{id = renderer_types.depth_id(id), width = width, height = height, format = .UNCOMPRESSED_R32}
    }, "";
}
