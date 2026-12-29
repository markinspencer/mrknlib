set_text_line_spacing :: (spacing: int) {
    line_spacing = spacing;
}

#scope_module

Placed_Glyph :: struct {
    number: s64;
    left, top, right, bottom: float64;
}

Layout :: struct {
    font: *Loaded_Font;
    scale, spacing, line_step: float64;
    line, column, pen, measured: s64;
    width: float64;
    longest_line, widest_line: s64;
    fallback_count: s64;
}

text_layout :: (font: *Loaded_Font, font_size: float32, spacing: float32) -> Layout {
    return .{
        font = font,
        scale = cast(float64) font_size / font.font.base_size,
        spacing = spacing,
        line_step = cast(float64) font_size + cast(float64) line_spacing,
    };
}

next_glyph :: (layout: *Layout, remaining: *$Characters) -> Placed_Glyph, bool {
    while remaining.count {
        placed, visible := place_character(layout, next_character(remaining));
        if visible return placed, true;
    }
    layout.widest_line = max(layout.widest_line, layout.measured);
    return .{}, false;
}

place_character :: (using layout: *Layout, codepoint: s32) -> Placed_Glyph, visible: bool {
    if codepoint == #char "\n" {
        widest_line = max(widest_line, measured);
        line += 1;
        column, pen, measured = 0, 0, 0;
        return .{}, false;
    }
    is_tab := codepoint == #char "\t";
    number := -1;
    if !is_tab number = glyph_number(font, codepoint);
    if number < 0 {
        number = fallback_number(font);
        if !is_tab fallback_count += 1;
    }

    placed, has_pixels := place_glyph(layout, number);
    glyph := *font.font.glyphs[number];
    glyph_width := cast(s64) font.font.recs[number].width;
    pen += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width;
    measured += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width + glyph.offset_x;
    width = max(width, cast(float64) pen * scale + cast(float64) column * spacing);
    column += 1;
    longest_line = max(longest_line, column);
    return placed, has_pixels && !is_tab && glyph.value != #char " ";
}

place_glyph :: (using layout: *Layout, number: s64) -> Placed_Glyph, has_pixels: bool {
    glyph, rec := *font.font.glyphs[number], *font.font.recs[number];
    left := cast(float64) (pen + glyph.offset_x) * scale + cast(float64) column * spacing;
    top := cast(float64) line * line_step + cast(float64) glyph.offset_y * scale;
    right, bottom := left + cast(float64) rec.width * scale, top + cast(float64) rec.height * scale;
    return .{number, left, top, right, bottom}, rec.width > 0 && rec.height > 0;
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";

MALFORMED : s32 : -1;

line_spacing := 2;

next_character :: (remaining: *string) -> s32 {
    code, size, status := Unicode.character_utf8_to_utf32(remaining.data, remaining.count, true);
    if status != .CONVERSION_OK {
        skip(remaining, 1);
        return MALFORMED;
    }
    skip(remaining, size);
    return whole_line_end(xx code, remaining);
}

next_character :: (remaining: *[] s32) -> s32 {
    code := remaining.*[0];
    skip(remaining, 1);
    return whole_line_end(code, remaining);
}

whole_line_end :: inline (code: s32, remaining: *$Characters) -> s32 {
    if code != #char "\r" return code;
    if remaining.count && remaining.*[0] == #char "\n" skip(remaining, 1);
    return #char "\n";
}

skip :: inline (characters: *$Characters, count: s64) {
    characters.data += count;
    characters.count -= count;
}
