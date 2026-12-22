Font :: struct {
    id: u64;
}

Text_Metrics :: struct {
    width, height: s64;
    first_baseline, line_height: s64;
    line_count, fallback_count: s64;
}

load_font :: (path: string) -> Font, string {
    if last_font_id == 0xffffffffffffffff return .{}, "No more font IDs are available.";
    face, error := bitmap.load(path);
    if error return .{}, error;

    if !fonts.data fonts.allocator = context.default_allocator;
    last_font_id += 1;
    array_add(*fonts, Loaded_Font.{last_font_id, face});
    return .{last_font_id}, "";
}

release_font :: (font: Font) -> bool {
    index := font_index(font);
    if index < 0 return false;

    bitmap.release(*fonts[index].face);
    array_unordered_remove_by_index(*fonts, index);
    if !fonts.count array_reset(*fonts);
    return true;
}

measure_text :: (font: Font, text: string, scale: s32 = 1) -> Text_Metrics, string {
    index := font_index(font);
    if index < 0 return .{}, "Provide a live font to measure text.";
    if scale <= 0 return .{}, "Text scale must be positive.";

    face := *fonts[index].face;
    line_height := (face.ascent + face.descent) * scale;
    metrics := Text_Metrics.{first_baseline = face.ascent * scale, line_height = line_height,
                             height = line_height, line_count = 1};
    line_width: s64;
    offset: s64;
    MAX_METRIC :: 0x7fffffffffffffff;

    while offset < text.count {
        code, size, status := Unicode.character_utf8_to_utf32(text.data + offset, text.count - offset, true);
        valid := status == .CONVERSION_OK;
        offset += ifx valid then size else 1;

        if valid && (code == #char "\r" || code == #char "\n") {
            if code == #char "\r" && offset < text.count && text[offset] == #char "\n" offset += 1;
            if metrics.height > MAX_METRIC - line_height return .{}, "Text height exceeds the s64 range.";
            metrics.height += line_height;
            metrics.line_count += 1;
            line_width = 0;
            continue;
        }

        glyph: *bitmap.Glyph;
        if valid glyph = bitmap.lookup(face, code);
        if !glyph {
            glyph = bitmap.lookup(face, #char "?");
            metrics.fallback_count += 1;
        }

        advance := glyph.advance * scale;
        if line_width > MAX_METRIC - advance return .{}, "Line width exceeds the s64 range.";
        line_width += advance;
        metrics.width = max(metrics.width, line_width);
    }
    return metrics, "";
}

#scope_file

#import "Basic";
Unicode :: #import "Unicode";
bitmap :: #import "mrknlib/bitmap_font";

Loaded_Font :: struct {
    id: u64;
    face: bitmap.Face;
}

fonts: [..] Loaded_Font;
last_font_id: u64;

font_index :: (font: Font) -> s64 {
    for *entry, index: fonts if entry.id == font.id return index;
    return -1;
}
