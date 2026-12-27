Placed_Glyph :: struct {
    glyph: *Glyph;
    left, top, right, bottom: float64;
}

Layout :: struct {
    face: *Face;
    text: string;
    scale, spacing, line_step: float64;
    offset: s64;
    line, column, pen, measured: s64;
    width: float64;
    longest_line, widest_line: s64;
    fallback_count: s64;
}

next_glyph :: (using cursor: *Layout) -> Placed_Glyph, bool {
    while offset < text.count {
        code, size, status := Unicode.character_utf8_to_utf32(text.data + offset, text.count - offset, true);
        valid := status == .CONVERSION_OK;
        offset += ifx valid then size else 1;

        if valid && (code == #char "\r" || code == #char "\n") {
            if code == #char "\r" && offset < text.count && text[offset] == #char "\n" offset += 1;
            widest_line = max(widest_line, measured);
            line += 1;
            column = 0;
            pen = 0;
            measured = 0;
            continue;
        }

        is_tab := valid && code == #char "\t";
        glyph: *Glyph;
        if valid && !is_tab glyph = lookup(face, code);
        if !glyph {
            glyph = lookup(face, #char "?");
            if !is_tab fallback_count += 1;
        }

        spaced := cast(float64) column * spacing;
        left := cast(float64) (pen + glyph.x_offset) * scale + spaced;
        top := cast(float64) line * line_step + cast(float64) (face.ascent - glyph.y_offset - glyph.height) * scale;
        pen += ifx glyph.advance then glyph.advance else glyph.width;
        measured += ifx glyph.advance then glyph.advance else glyph.width + glyph.x_offset;
        column += 1;
        width = max(width, cast(float64) pen * scale + spaced);
        longest_line = max(longest_line, column);
        if is_tab continue;
        return .{glyph, left, top, left + cast(float64) glyph.width * scale, top + cast(float64) glyph.height * scale}, true;
    }
    widest_line = max(widest_line, measured);
    return .{}, false;
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";
