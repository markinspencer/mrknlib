#scope_module

find_own_font :: (font: Font) -> *Loaded_Font {
    if font.base_size <= 0 || !font.glyphs || font.recs.count < font.glyphs.count return null;
    if font.texture.id && !has_live_texture(font) return null;
    own_font = .{font = font, first_baseline = font.base_size};
    return *own_font;
}

unload_own_font :: (font: Font) -> bool, string {
    if !font.glyphs return false, NO_FONT;
    if has_live_texture(font) {
        released, error := release_own_texture(font.texture);
        if !released return false, error;
    } else if is_unloaded(font) return false, "This font is already unloaded.";

    if font.texture.id {
        if !unloaded_fonts.data unloaded_fonts.allocator = context.default_allocator;
        array_add(*unloaded_fonts, .{font.texture.id, font.glyphs.data});
    }
    unload_font_data(font.glyphs);
    array_free(font.recs);
    return true, "";
}

#scope_file

#import "Basic";

Unloaded_Font :: struct {
    texture_id: u64;
    glyphs: *GlyphInfo;
}

own_font: Loaded_Font;
unloaded_fonts: [..] Unloaded_Font;

has_live_texture :: (font: Font) -> bool {
    return font.texture.id && is_live_texture && is_live_texture(font.texture);
}

is_unloaded :: (font: Font) -> bool {
    for unloaded_fonts if it.texture_id == font.texture.id && it.glyphs == font.glyphs.data return true;
    return false;
}
