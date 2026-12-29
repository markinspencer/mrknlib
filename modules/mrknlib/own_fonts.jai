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
    } else if font.texture.id && table_contains(*unloaded_fonts, name_of(font)) return false, "This font is already unloaded.";

    if font.texture.id {
        if !unloaded_fonts.allocated unloaded_fonts.allocator = context.default_allocator;
        table_add(*unloaded_fonts, name_of(font), true);
    }
    unload_font_data(font.glyphs);
    array_free(font.recs);
    return true, "";
}

#scope_file

#import "Basic";
#import "Hash";
#import "Hash_Table";

Font_Name :: struct {
    texture_id: u64;
    glyphs: *GlyphInfo;
}

own_font: Loaded_Font;
unloaded_fonts: Table(Font_Name, bool, hash_of, is_same);

has_live_texture :: (font: Font) -> bool {
    return font.texture.id && is_live_texture && is_live_texture(font.texture);
}

name_of :: (font: Font) -> Font_Name {
    return .{font.texture.id, font.glyphs.data};
}

hash_of :: (name: Font_Name) -> u32 {
    return get_hash(name.glyphs, get_hash(name.texture_id));
}

is_same :: (a: Font_Name, b: Font_Name) -> bool {
    return a.texture_id == b.texture_id && a.glyphs == b.glyphs;
}
