#scope_module

is_live_texture: #type (texture: Texture2D) -> bool;
release_own_texture: #type (texture: Texture2D) -> bool, string;

let_fonts_use_textures :: () {
    fill_missing_texture = fill_font_texture;
    is_live_texture = is_texture_valid;
    release_own_texture = unload_texture;
}

fill_font_texture :: (texture_id: u64) -> filled: bool {
    if window.handle == null return false;
    loaded := font_with_texture(texture_id);
    if !loaded return false;
    error := upload_font_texture(loaded);
    if error logging.report_error("%", error);
    return !error;
}

font_with_texture :: (texture_id: u64) -> *Loaded_Font {
    if texture_id && texture_id == builtin_font().font.texture.id return builtin_font();
    for *loaded: fonts if texture_id && loaded.font.texture.id == texture_id return loaded;
    return null;
}

upload_font_texture :: (loaded: *Loaded_Font) -> error: string {
    using loaded.font.texture;
    pixels, error := font_pixels(loaded);
    if error return error;
    only_alpha := format == .UNCOMPRESSED_GRAY_ALPHA;
    drawable_width, drawable_height := drawable_size();
    window.stop_renderer = backend.shutdown;
    error = backend.fill_reserved_texture(id, window.handle, drawable_width, drawable_height, width, height, pixels, only_alpha);
    if only_alpha array_free(pixels);
    if error return error;

    loaded.release_texture = backend.release_texture;
    if loaded.has_mipmaps _, error = backend.generate_mipmaps(id);
    if !error backend.set_texture_sampling(id, loaded.sampling);
    return error;
}

keep_font_settings :: (texture_id: u64, has_mipmaps := false) {
    loaded := font_with_texture(texture_id);
    if !loaded return;
    loaded.sampling = backend.texture_sampling(texture_id);
    loaded.has_mipmaps |= has_mipmaps;
}

font_picture :: (loaded: *Loaded_Font) -> Image, error: string {
    using loaded.font.texture;
    if format != .UNCOMPRESSED_GRAY_ALPHA {
        image, error := image_copy(loaded.picture);
        return image, error;
    }
    alphas, error := font_pixels(loaded);
    if error return .{}, error;
    defer array_free(alphas);
    image:, error = white_with(alphas, .{width, height});
    return image, error;
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;

font_pixels :: (loaded: *Loaded_Font) -> [] u8, error: string {
    using loaded.font;
    if texture.format != .UNCOMPRESSED_GRAY_ALPHA return loaded.picture.data, "";
    if !loaded.picture.data {
        alphas, error := alpha_picture(glyphs, recs, .{texture.width, texture.height}, loaded.white_corner);
        return alphas, error;
    }
    texels := pixels_as(loaded.picture.data, White_Texel);
    alphas, error := allocate_bytes(texels.count);
    for * alphas it.* = texels[it_index].alpha;
    return alphas, error;
}
