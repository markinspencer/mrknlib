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
        line_step = cast(float64) font_size + LINE_SPACING,
    };
}

next_glyph :: (layout: *Layout, remaining: *string) -> Placed_Glyph, bool {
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

    glyph, rec := *font.font.glyphs[number], *font.font.recs[number];
    glyph_width := cast(s64) rec.width;
    spaced := cast(float64) column * spacing;
    left := cast(float64) (pen + glyph.offset_x) * scale + spaced;
    top := cast(float64) line * line_step + cast(float64) glyph.offset_y * scale;
    pen += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width;
    measured += ifx glyph.advance_x then cast(s64) glyph.advance_x else glyph_width + glyph.offset_x;
    column += 1;
    width = max(width, cast(float64) pen * scale + spaced);
    longest_line = max(longest_line, column);
    visible := !is_tab && glyph.value != #char " " && rec.width > 0 && rec.height > 0;
    return .{number, left, top, left + cast(float64) rec.width * scale, top + cast(float64) rec.height * scale}, visible;
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";

LINE_SPACING :: 2;
MALFORMED : s32 : -1;

next_character :: (remaining: *string) -> s32 {
    code, size, status := Unicode.character_utf8_to_utf32(remaining.data, remaining.count, true);
    if status != .CONVERSION_OK {
        advance(remaining, 1);
        return MALFORMED;
    }
    advance(remaining, size);
    if code != #char "\r" return xx code;
    if remaining.count && remaining.*[0] == #char "\n" advance(remaining, 1);
    return #char "\n";
}
