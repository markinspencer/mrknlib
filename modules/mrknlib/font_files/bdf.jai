#scope_module

read_bdf :: (contents: string, loaded: *Loaded_Font) -> error: string {
    if !contents || contents.count > MOST_FILE_BYTES return "Expected a nonempty BDF file up to 32 MiB.";
    source := contents;
    if next_line(*source, false) != "STARTFONT 2.1" return "Expected a BDF 2.1 header.";
    font := Str.trim_right(next_line(*source));
    if !Str.starts_with(font, "FONT ") return "Missing BDF font name.";

    points, dpi_x, dpi_y: s64;
    if !numbers(next_line(*source), "SIZE", *points, *dpi_x, *dpi_y) ||
       points <= 0 || dpi_x <= 0 || dpi_y <= 0 return "Invalid BDF font size or resolution.";

    bounds: Box;
    if !read_box(next_line(*source), "FONTBOUNDINGBOX", *bounds) return "Invalid BDF font bounds.";
    ascent, descent, complete := read_properties(*source);
    if !complete return "Expected BDF properties with an ascent and descent totaling 1 to 64 pixels.";
    if bounds.y_offset < -descent || bounds.y_offset + bounds.height > ascent return "BDF font bounds exceed the line height.";

    count: s64;
    if !numbers(next_line(*source), "CHARS", *count) || count < 1 || count > MOST_CHARACTERS {
        return "Expected 1 to 65536 BDF glyphs.";
    }
    using loaded.font;
    glyphs = NewArray(count, GlyphInfo);
    for * glyphs {
        error := read_glyph(*source, it, bounds, ascent);
        if error return tprint("Glyph %. %", it_index + 1, error);
        if it_index && it.value <= glyphs[it_index - 1].value return "Expected strictly increasing BDF encodings.";
    }
    if next_line(*source) != "ENDFONT" || source return "Expected ENDFONT after the declared glyphs and no further data.";
    base_size = xx (ascent + descent);
    loaded.first_baseline = xx ascent;
    return "";
}

#scope_file

#import "Basic";
Str :: #import "String";

MOST_FILE_BYTES :: 32 * 1024 * 1024;
MOST_ROWS :: 64;

Box :: struct {
    width, height, x_offset, y_offset: s64;
}

read_properties :: (source: *string) -> ascent: s64, descent: s64, ok: bool {
    count: s64;
    if !numbers(next_line(source), "STARTPROPERTIES", *count) || count < 2 || count > 256 return 0, 0, false;
    ascent, descent := 0, -1;
    for 0..count-1 {
        line := next_line(source);
        found, name, value := Str.split_from_left(line, #char " ");
        if !found || !name return 0, 0, false;
        value = Str.trim(value);
        if name == "FONT_ASCENT" {
            if ascent || !numbers(line, name, *ascent) || ascent < 1 return 0, 0, false;
        } else if name == "FONT_DESCENT" {
            if descent >= 0 || !numbers(line, name, *descent) || descent < 0 return 0, 0, false;
        } else if name == "CHARSET_REGISTRY" {
            if value != "\"ISO10646\"" return 0, 0, false;
        } else if name == "CHARSET_ENCODING" {
            if value != "\"1\"" return 0, 0, false;
        } else if value.count < 2 || value[0] != #char "\"" || value[value.count-1] != #char "\"" {
            ignored: s64;
            if !numbers(line, name, *ignored) return 0, 0, false;
        }
    }
    return ascent, descent, next_line(source) == "ENDPROPERTIES" && ascent > 0 && descent >= 0 && ascent + descent <= MOST_ROWS;
}

read_glyph :: (source: *string, glyph: *GlyphInfo, bounds: Box, ascent: s64) -> string {
    line := next_line(source);
    key, _ := Str.parse_token(*line, "");
    _, named := Str.parse_token(*line, "");
    if key != "STARTCHAR" || !named || Str.trim(line) return "Expected STARTCHAR and one glyph name.";

    code: s64;
    if !numbers(next_line(source), "ENCODING", *code) || code < 0 || code > LAST_CODEPOINT ||
       (code >= 0xd800 && code <= 0xdfff) return "Expected a Unicode scalar encoding.";
    glyph.value = xx code;

    scalable, vertical, advance: s64;
    if !numbers(next_line(source), "SWIDTH", *scalable, *vertical) || scalable < 0 || vertical ||
       !numbers(next_line(source), "DWIDTH", *advance, *vertical) || vertical ||
       advance < 1 || advance > 64 return "Expected a horizontal advance of 1 to 64 pixels.";
    glyph.advance_x = xx advance;
    box: Box;
    if !read_box(next_line(source), "BBX", *box) ||
       box.x_offset < bounds.x_offset || box.x_offset + box.width > bounds.x_offset + bounds.width ||
       box.y_offset < bounds.y_offset || box.y_offset + box.height > bounds.y_offset + bounds.height {
        return "Invalid glyph bounds.";
    }
    glyph.offset_x = xx box.x_offset;
    glyph.offset_y = xx (ascent - box.y_offset - box.height);

    if next_line(source) != "BITMAP" return "Expected BITMAP after glyph bounds.";
    error: string;
    glyph.image, error = blank_image(box.width, box.height, .UNCOMPRESSED_GRAY_ALPHA);
    if error return error;
    texels := pixels_as(glyph.image.data, White_Texel);
    bits := (box.width + 7) / 8 * 8;
    for y: 0..box.height - 1 {
        row := next_line(source);
        if row.count != bits / 4 || row[0] == #char "+" || row[0] == #char " " return "Invalid bitmap row.";
        word, ok, rest := string_to_int(row, 16, u64);
        if !ok || rest || (word & ((1 << (bits - box.width)) - 1)) return "Invalid bitmap digits or padding.";
        for x: 0..box.width - 1 texels[y * box.width + x] = .{alpha = ifx word & (cast(u64) 1 << (bits - 1 - x)) then 255 else 0};
    }
    if next_line(source) != "ENDCHAR" return "Expected ENDCHAR after the bitmap.";
    return "";
}

read_box :: (line: string, name: string, box: *Box) -> bool {
    return numbers(line, name, *box.width, *box.height, *box.x_offset, *box.y_offset) &&
           box.width > 0 && box.width <= 64 && box.height > 0 && box.height <= 64 &&
           box.x_offset >= -64 && box.x_offset <= 64;
}

numbers :: (line: string, name: string, values: ..*s64) -> bool {
    rest := line;
    key, found := Str.parse_token(*rest, "");
    if !found || key != name return false;
    for value: values {
        number, ok := Str.parse_int(*rest, s32, delimiters = "");
        if !ok return false;
        value.* = number;
    }
    return !Str.trim(rest);
}

next_line :: (source: *string, skip_comments := true) -> string {
    while source.count {
        found, line, tail := Str.split_from_left(source.*, #char "\n");
        source.* = tail;
        if !found return "";
        if line.count && line[line.count-1] == #char "\r" line.count -= 1;
        for byte: line if byte < 32 || byte > 126 return "";
        if skip_comments && (line == "COMMENT" || Str.starts_with(line, "COMMENT ")) continue;
        return line;
    }
    return "";
}
