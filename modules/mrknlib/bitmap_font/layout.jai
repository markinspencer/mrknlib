Text_Metrics :: struct {
    width, height: s64;
    first_baseline, line_height: s64;
    line_count, fallback_count: s64;
}

Layout :: struct {
    face: *Face;
    text: string;
    scale: s64;
    offset, line_width: s64;
    metrics: Text_Metrics;
}

layout :: (face: *Face, text: string, scale: s32) -> Layout {
    line_height := (face.ascent + face.descent + face.line_gap) * scale;
    metrics := Text_Metrics.{first_baseline = face.ascent * scale, line_height = line_height,
                             height = line_height, line_count = 1};
    return .{face = face, text = text, scale = scale, metrics = metrics};
}

next_glyph :: (using cursor: *Layout) -> *Glyph, s64, string {
    MAX_METRIC :: 0x7fffffffffffffff;

    while offset < text.count {
        code, size, status := Unicode.character_utf8_to_utf32(text.data + offset, text.count - offset, true);
        valid := status == .CONVERSION_OK;
        offset += ifx valid then size else 1;

        if valid && (code == #char "\r" || code == #char "\n") {
            if code == #char "\r" && offset < text.count && text[offset] == #char "\n" offset += 1;
            if metrics.height > MAX_METRIC - metrics.line_height return null, 0, "Text height exceeds the s64 range.";
            metrics.height += metrics.line_height;
            metrics.line_count += 1;
            line_width = 0;
            continue;
        }

        glyph: *Glyph;
        if valid glyph = lookup(face, code);
        if !glyph {
            glyph = lookup(face, #char "?");
            metrics.fallback_count += 1;
        }

        advance := glyph.advance * scale;
        if line_width > MAX_METRIC - advance return null, 0, "Line width exceeds the s64 range.";
        pen := line_width;
        line_width += advance;
        metrics.width = max(metrics.width, line_width);
        return glyph, pen, "";
    }
    return null, 0, "";
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";
