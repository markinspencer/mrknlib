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

    return place_glyph(layout, number, is_blank = is_tab || font.font.glyphs[number].value == #char " ");
}

place_glyph :: (using layout: *Layout, number: s64, is_blank := false) -> Placed_Glyph, visible: bool {
    glyph, rec := *font.font.glyphs[number], *font.font.recs[number];
    glyph_width := cast(s64) rec.width;
    spaced := cast(float64) column * spacing;
    left := cast(float64) (pen + glyph.offset_x) * scale + spaced;
    top := cast(float64) line * line_step + cast(float64) glyph.offset_y * scale;
    pen += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width;
    measured += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width + glyph.offset_x;
    width = max(width, cast(float64) pen * scale + spaced);
    column += 1;
    longest_line = max(longest_line, column);
    right, bottom := left + cast(float64) rec.width * scale, top + cast(float64) rec.height * scale;
    return .{number, left, top, right, bottom}, !is_blank && rec.width > 0 && rec.height > 0;
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";

MALFORMED : s32 : -1;

line_spacing := 2;

next_character :: (remaining: *$Characters) -> s32 {
    code, size := MALFORMED, 1;
    #if Characters == string {
        decoded, length, status := Unicode.character_utf8_to_utf32(remaining.data, remaining.count, true);
        if status == .CONVERSION_OK code, size = xx decoded, length;
    } else {
        code = remaining.*[0];
    }
    skip(remaining, size);
    if code != #char "\r" return code;
    if remaining.count && remaining.*[0] == #char "\n" skip(remaining, 1);
    return #char "\n";
}

skip :: (characters: *$Characters, count: s64) #expand {
    characters.data += count;
    characters.count -= count;
}
