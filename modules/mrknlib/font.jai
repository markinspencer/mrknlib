GlyphInfo :: struct {
    value: s32;
    offset_x, offset_y: s32;
    advance_x: s32;
    image: Image;
}

Font :: struct {
    id: u64;
    base_size: s32;
    glyph_padding: s32;
    texture: Texture2D;
    recs: [] Rectangle;
    glyphs: [] GlyphInfo;
}

FontType :: enum {
    DEFAULT;
    BITMAP;
    SDF;
}

get_font_default :: () -> Font {
    return builtin_font().font;
}

load_font :: (file_name: string) -> Font, string {
    font, error := load_font(file_name, DEFAULT_FILE_FONT_SIZE, .[]);
    return font, error;
}

load_font :: (file_name: string, font_size: int) -> Font, string {
    font, error := load_font(file_name, font_size, .[]);
    return font, error;
}

load_font :: (file_name: string, font_size: int, codepoints: [] s32) -> Font, string {
    loaded: Loaded_Font;
    font, error := keep_font(*loaded, read_font_file(file_name, font_size, codepoints, *loaded));
    return font, error;
}

load_font_from_image :: (image: Image, key: Color, first_char: int) -> Font, string {
    loaded: Loaded_Font;
    font, error := keep_font(*loaded, read_picture_font(image, key, first_char, .[], *loaded));
    return font, error;
}

load_font_from_memory :: (file_type: string, file_data: [] u8, font_size: int, codepoints: [] s32 = .[]) -> Font, string {
    loaded: Loaded_Font;
    error: string;
    if is_file_extension(tprint("font.%", String.trim_left(file_type, ".")), "ttf;otf;bdf") {
        error = read_font(file_data, font_size, codepoints, *loaded);
    } else {
        error = tprint("Cannot read \"%\" fonts from memory. Use ttf, otf or bdf.", file_type);
    }
    font:, error = keep_font(*loaded, error);
    return font, error;
}

load_font_data :: (file_data: [] u8, font_size: int, codepoints: [] s32, type: FontType) -> [] GlyphInfo, string {
    if type < .DEFAULT || type > .SDF return .[], "Choose one of the FontType values.";
    glyphs, _, error := read_outlines(file_data, font_size, codepoints, type, .UNCOMPRESSED_GRAYSCALE);
    return glyphs, error;
}

unload_font_data :: (glyphs: [] GlyphInfo) {
    for glyphs unload_image(it.image);
    array_free(glyphs);
}

is_font_valid :: (font: Font) -> bool {
    return find_font(font) != null;
}

unload_font :: (font: Font) -> bool, string {
    if font.id == BUILTIN_FONT_ID return false, "The default font belongs to the library and stays loaded.";
    if !font.id {
        unloaded, error := unload_own_font(font);
        return unloaded, error;
    }
    for *loaded, index: fonts if loaded.font.id == font.id {
        if loaded.release_texture loaded.release_texture(loaded.font.texture.id);
        release_font_data(loaded);
        array_unordered_remove_by_index(*fonts, index);
        if !fonts.count array_reset(*fonts);
        return true, "";
    }
    return false, NO_FONT;
}

get_glyph_index :: (font: Font, codepoint: s32) -> s32 {
    loaded := find_font(font);
    if !loaded return 0;
    number := glyph_number(loaded, codepoint);
    return xx ifx number >= 0 then number else fallback_number(loaded);
}

get_glyph_info :: (font: Font, codepoint: s32) -> GlyphInfo {
    loaded := find_font(font);
    if !loaded return .{};
    return loaded.font.glyphs[get_glyph_index(font, codepoint)];
}

get_glyph_atlas_rec :: (font: Font, codepoint: s32) -> Rectangle {
    loaded := find_font(font);
    if !loaded return .{};
    return loaded.font.recs[get_glyph_index(font, codepoint)];
}

#scope_module

NO_FONT :: "Provide a live font. This one is empty or already unloaded.";
MOST_CHARACTERS :: 65536;
LAST_CODEPOINT :: 0x10ffff;
LARGEST_FONT_TEXTURE :: 16384;
FILE_FONT_PADDING :: 4;
NO_WANTED_CHARACTER :: "The font has none of the wanted characters.";
NO_GLYPH_MEMORY :: "Could not allocate memory for the glyphs.";

Character :: struct {
    codepoint, glyph: s32;
}

Loaded_Font :: struct {
    font: Font;
    first_baseline: s32;
    characters: [] Character;
    picture: Image;
    white_corner: bool;
    sampling: backend.Sampling;
    has_mipmaps: bool;
    release_texture: #type (texture_id: u64) -> bool;
}

fonts: [..] Loaded_Font;

find_font :: (font: Font) -> *Loaded_Font {
    if font.id == BUILTIN_FONT_ID return builtin_font();
    if !font.id return find_own_font(font);
    for *loaded: fonts if loaded.font.id == font.id return loaded;
    return null;
}

glyph_number :: (loaded: *Loaded_Font, codepoint: s32) -> s64 {
    glyphs := loaded.font.glyphs;
    direct := cast(s64) codepoint - glyphs[0].value;
    if direct >= 0 && direct < glyphs.count && glyphs[direct].value == codepoint return direct;
    if !loaded.characters {
        for glyphs if it.value == codepoint return it_index;
        return -1;
    }
    first, end := 0, loaded.characters.count;
    while first < end {
        middle := (first + end) / 2;
        character := loaded.characters[middle];
        if character.codepoint == codepoint return character.glyph;
        if character.codepoint < codepoint first = middle + 1;
        else end = middle;
    }
    return -1;
}

fallback_number :: (loaded: *Loaded_Font) -> s64 {
    return max(glyph_number(loaded, #char "?"), 0);
}

unique_characters :: (codepoints: [] s32) -> [..] s32 {
    BITS :: 64;
    seen := NewArray((LAST_CODEPOINT + BITS) / BITS, u64);
    defer array_free(seen);
    unique: [..] s32;
    array_reserve(*unique, codepoints.count);
    for codepoints {
        if it < 0 || it > LAST_CODEPOINT continue;
        word, bit := it / BITS, (cast(u64) 1) << (it % BITS);
        if !(seen[word] & bit) array_add(*unique, it);
        seen[word] |= bit;
    }
    return unique;
}

report_missing :: (found: s64, wanted: s64) {
    if found < wanted logging.warn("The font has % of the % wanted characters. The others are left out.", found, wanted);
}

list_characters :: (loaded: *Loaded_Font) {
    array_free(loaded.characters);
    glyphs := loaded.font.glyphs;
    loaded.characters = NewArray(glyphs.count, Character);
    ascending := true;
    for glyphs {
        loaded.characters[it_index] = .{it.value, xx it_index};
        if it_index && it.value <= glyphs[it_index - 1].value ascending = false;
    }
    if !ascending Sort.quick_sort(loaded.characters, (a, b) => ifx a.codepoint != b.codepoint then a.codepoint - b.codepoint else a.glyph - b.glyph);
}

choose_characters :: (loaded: *Loaded_Font, codepoints: [] s32) -> error: string {
    list_characters(loaded);
    if !codepoints return "";
    wanted := unique_characters(codepoints);
    defer array_free(wanted);
    chosen: [..] Character;
    defer array_free(chosen);
    for wanted {
        number := glyph_number(loaded, it);
        if number >= 0 array_add(*chosen, .{it, xx number});
    }
    if !chosen return NO_WANTED_CHARACTER;
    report_missing(chosen.count, wanted.count);

    using loaded.font;
    chosen_glyphs := NewArray(chosen.count, GlyphInfo);
    chosen_recs := NewArray(ifx recs then chosen.count else 0, Rectangle);
    for chosen {
        chosen_glyphs[it_index] = glyphs[it.glyph];
        glyphs[it.glyph].image = .{};
        if recs chosen_recs[it_index] = recs[it.glyph];
    }
    unload_font_data(glyphs);
    array_free(recs);
    glyphs, recs = chosen_glyphs, chosen_recs;
    list_characters(loaded);
    return "";
}

cut_glyph_images :: (loaded: *Loaded_Font) -> error: string {
    using loaded.font;
    for * glyphs {
        it.image.format = loaded.picture.format;
        if !recs[it_index].width || !recs[it_index].height continue;
        error: string;
        it.image, error = image_from_image(loaded.picture, recs[it_index]);
        if error return error;
    }
    return "";
}

#scope_file

#import "Basic";
Sort :: #import "Sort";
String :: #import "String";
renderer_types :: #import "mrknlib/renderer_types";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

DEFAULT_FILE_FONT_SIZE :: 32;
BDF_START :: "STARTFONT";

own_font: Loaded_Font;
last_font_id: u64;

find_own_font :: (font: Font) -> *Loaded_Font {
    if font.base_size <= 0 || !font.glyphs || font.recs.count < font.glyphs.count return null;
    if font.texture.id && !(is_live_texture && is_live_texture(font.texture)) return null;
    own_font = .{font = font, first_baseline = font.base_size};
    return *own_font;
}

read_font_file :: (file_name: string, font_size: s64, codepoints: [] s32, loaded: *Loaded_Font) -> error: string {
    bytes, unreadable := read_file_data(file_name);
    if unreadable return unreadable;
    defer array_free(bytes);

    error: string;
    if is_fnt_file(file_name, bytes)          error = read_fnt(file_name, cast(string) bytes, codepoints, loaded);
    else if is_picture_file(file_name, bytes) error = read_picture_file(file_name, bytes, codepoints, loaded);
    else                                      error = read_font(bytes, font_size, codepoints, loaded);
    return ifx error then tprint("Could not load %. %", file_name, error) else "";
}

read_font :: (bytes: [] u8, font_size: s64, codepoints: [] s32, loaded: *Loaded_Font) -> error: string {
    push_allocator(context.default_allocator);
    using loaded.font;
    error: string;
    if String.begins_with(cast(string) bytes, BDF_START) {
        error = read_bdf(cast(string) bytes, loaded);
        if !error error = choose_characters(loaded, codepoints);
    } else {
        glyphs, loaded.first_baseline, error = read_outlines(bytes, font_size, codepoints, .DEFAULT, .UNCOMPRESSED_GRAY_ALPHA);
        base_size = to_s32(font_size);
        list_characters(loaded);
    }
    if error return error;
    glyph_padding = FILE_FONT_PADDING;
    return place_font_glyphs(loaded);
}

keep_font :: (loaded: *Loaded_Font, failure: string) -> Font, string {
    if failure {
        release_font_data(loaded);
        logging.report_error("%", failure);
        return get_font_default(), failure;
    }
    if !fonts.data fonts.allocator = context.default_allocator;
    last_font_id += 1;
    loaded.font.id = last_font_id;
    loaded.font.texture.id = renderer_types.take_ids();
    array_add(*fonts, loaded.*);
    return loaded.font, "";
}

release_font_data :: (loaded: *Loaded_Font) {
    push_allocator(context.default_allocator);
    unload_font_data(loaded.font.glyphs);
    array_free(loaded.font.recs);
    array_free(loaded.characters);
    unload_image(loaded.picture);
}

unload_own_font :: (font: Font) -> bool, string {
    if !font.glyphs return false, NO_FONT;
    if font.texture.id {
        released, error := false, "This font is already unloaded.";
        if release_own_texture released, error = release_own_texture(font.texture);
        if !released && !renderer_types.is_lost(font.texture.id) return false, error;
    }
    unload_font_data(font.glyphs);
    array_free(font.recs);
    return true, "";
}
