#scope_module

find_own_font :: (font: Font) -> *Loaded_Font {
    if font.base_size <= 0 || !font.glyphs || font.recs.count < font.glyphs.count return null;
    usable := ifx font.texture.id then has_live_texture(font) else !is_unloaded(font);
    if !usable return null;
    own_font = .{font = font, first_baseline = font.base_size};
    return *own_font;
}

unload_own_font :: (font: Font) -> bool, string {
    if !font.glyphs return false, NO_FONT;
    if has_live_texture(font) {
        released, error := release_own_texture(font.texture);
        if !released return false, error;
    } else if is_unloaded(font) return false, "This font is already unloaded.";

    if font.texture.id || is_made(font.glyphs) {
        if !unloaded_fonts.data unloaded_fonts.allocator = context.default_allocator;
        array_add(*unloaded_fonts, .{font.texture.id, font.glyphs.data});
    }
    unload_font_data(font.glyphs);
    array_free(font.recs);
    return true, "";
}

remember_made_glyphs :: (glyphs: [] GlyphInfo) {
    if !made_glyphs.data made_glyphs.allocator = context.default_allocator;
    array_add(*made_glyphs, glyphs.data);
    for unloaded_fonts if !it.texture_id && it.glyphs == glyphs.data {
        array_unordered_remove_by_index(*unloaded_fonts, it_index);
        break;
    }
}

forget_made_glyphs :: (glyphs: [] GlyphInfo) {
    if !is_made(glyphs) return;
    array_unordered_remove_by_value(*made_glyphs, glyphs.data);
    if !made_glyphs.count array_reset(*made_glyphs);
}

#scope_file

#import "Basic";

Unloaded_Font :: struct {
    texture_id: u64;
    glyphs: *GlyphInfo;
}

own_font: Loaded_Font;
unloaded_fonts: [..] Unloaded_Font;
made_glyphs: [..] *GlyphInfo;

has_live_texture :: (font: Font) -> bool {
    return font.texture.id && is_live_texture && is_live_texture(font.texture);
}

is_unloaded :: (font: Font) -> bool {
    for unloaded_fonts if it.texture_id == font.texture.id && it.glyphs == font.glyphs.data return true;
    return false;
}

is_made :: (glyphs: [] GlyphInfo) -> bool {
    return array_find(made_glyphs, glyphs.data);
}
