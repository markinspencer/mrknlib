#scope_module

BUILTIN_FONT_ID :: cast(u64) 0xffffffffffffffff;
BUILTIN_FONT_SIZE :: ASCENT + DESCENT;

builtin_font :: () -> *Loaded_Font {
    if !loaded.font.id prepare_font();
    return *loaded;
}

#scope_file

ASCENT :: 8;
DESCENT :: 2;
GAP :: 1;
TEXTURE_SIZE :: 128;

loaded: Loaded_Font;
glyphs: [BUILTIN_MASKS.count] GlyphInfo;
recs: [BUILTIN_MASKS.count] Rectangle;
characters: [BUILTIN_MASKS.count] Character;
pixels: [#run count_pixels()] White_Texel;

count_pixels :: () -> s64 {
    count := 0;
    for BUILTIN_MASKS count += it.width * BUILTIN_FONT_SIZE;
    return count;
}

prepare_font :: () {
    x, y, used := GAP, GAP, 0;
    for mask, index: BUILTIN_MASKS {
        if x + mask.width + GAP >= TEXTURE_SIZE x, y = GAP, y + BUILTIN_FONT_SIZE + GAP;
        recs[index] = .{xx x, xx y, xx mask.width, BUILTIN_FONT_SIZE};
        x += mask.width + GAP;

        texels := array_view(pixels, used, mask.width * BUILTIN_FONT_SIZE);
        used += texels.count;
        for * texels {
            row, column := it_index / mask.width, it_index % mask.width;
            if mask.rows[row] & (0x8000 >> column) it.alpha = 255;
        }
        glyphs[index] = .{value = mask.codepoint, image = .{
            data = .{texels.count * size_of(White_Texel), xx texels.data},
            width = xx mask.width, height = BUILTIN_FONT_SIZE, format = .UNCOMPRESSED_GRAY_ALPHA
        }};
        characters[index] = .{mask.codepoint, xx index};
    }
    texture := Texture2D.{
        id = renderer_types.take_ids(), width = TEXTURE_SIZE, height = TEXTURE_SIZE, format = .UNCOMPRESSED_GRAY_ALPHA
    };
    loaded = .{
        font = .{id = BUILTIN_FONT_ID, base_size = BUILTIN_FONT_SIZE, texture = texture, recs = recs, glyphs = glyphs},
        first_baseline = ASCENT, characters = characters
    };
}

#import "Basic";
renderer_types :: #import "mrknlib/renderer_types";
