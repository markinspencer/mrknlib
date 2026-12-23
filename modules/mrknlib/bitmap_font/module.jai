MAX_GLYPHS :: 8192;
#load "layout.jai";

Face :: struct {
    ascent, descent, line_gap: s64;
    glyphs: [] Glyph;
}

Box :: struct {
    width, height, x_offset, y_offset: s64;
}

Glyph :: struct {
    codepoint: u32;
    advance: s64;
    using box: Box;
    rows: [64] u64;
    coverage: *u8;
}

load :: (path: string) -> Face, string {
    if !path return .{}, "Provide a BDF file path.";
    for byte: path if !byte return .{}, "Font path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    size := SDL_GetIOSize(file);
    if size <= 0 || size > 4*1024*1024 return .{}, "Expected a nonempty BDF file up to 4 MiB.";
    bytes := cast(u64) size;
    data := cast(*u8) SDL_malloc(bytes);
    if !data return .{}, "Could not allocate memory for the BDF file.";
    defer SDL_free(data);
    if SDL_ReadIO(file, data, bytes) != bytes return .{}, "Incomplete BDF file.";

    face: Face;
    error := decode(.{size, data}, *face);
    if error {
        release(*face);
        return .{}, tprint("Could not load %. %", path, error);
    }
    return face, "";
}

release :: (face: *Face) {
    for *glyph: face.glyphs if glyph.coverage SDL_free(glyph.coverage);
    SDL_free(face.glyphs.data);
    face.* = .{};
}

lookup :: (face: *Face, codepoint: u32) -> *Glyph {
    first := 0;
    end := face.glyphs.count;
    while first < end {
        middle := (first + end) / 2;
        glyph := *face.glyphs[middle];
        if glyph.codepoint == codepoint return glyph;
        if glyph.codepoint < codepoint first = middle + 1;
        else end = middle;
    }
    return null;
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
Str :: #import "String";

decode :: (contents: string, face: *Face) -> string {
    source := contents;
    if next_line(*source, false) != "STARTFONT 2.1" return "Expected a BDF 2.1 header.";
    font := Str.trim_right(next_line(*source));
    if !Str.starts_with(font, "FONT ") return "Missing BDF font name.";

    points, dpi_x, dpi_y: s64;
    if !numbers(next_line(*source), "SIZE", *points, *dpi_x, *dpi_y) ||
       points <= 0 || dpi_x <= 0 || dpi_y <= 0 return "Invalid BDF font size or resolution.";

    bounds: Box;
    if !read_box(next_line(*source), "FONTBOUNDINGBOX", *bounds) return "Invalid BDF font bounds.";
    if !read_properties(*source, face) return "Expected BDF properties with an ascent and descent totaling 1 to 64 pixels.";
    if bounds.y_offset < -face.descent || bounds.y_offset + bounds.height > face.ascent {
        return "BDF font bounds exceed the line height.";
    }

    count: s64;
    if !numbers(next_line(*source), "CHARS", *count) || count < 2 || count > MAX_GLYPHS {
        return "Expected 2 to 8192 BDF glyphs.";
    }
    data := cast(*Glyph) SDL_calloc(cast(u64) count, size_of(Glyph));
    if !data return "Could not allocate memory for the glyphs.";
    face.glyphs = .{count, data};
    for *glyph, i: face.glyphs {
        error := read_glyph(*source, glyph, bounds);
        if error return tprint("Glyph %. %", i + 1, error);
        if i && glyph.codepoint <= face.glyphs[i-1].codepoint return "Expected strictly increasing BDF encodings.";
    }
    if next_line(*source) != "ENDFONT" || source return "Expected ENDFONT after the declared glyphs and no further data.";
    if !lookup(face, 32) || !lookup(face, 63) return "The BDF must include space and question mark.";
    return "";
}

read_properties :: (source: *string, face: *Face) -> bool {
    count: s64;
    if !numbers(next_line(source), "STARTPROPERTIES", *count) || count < 2 || count > 256 return false;
    face.descent = -1;
    for 0..count-1 {
        line := next_line(source);
        found, name, value := Str.split_from_left(line, #char " ");
        if !found || !name return false;
        value = Str.trim(value);
        if name == "FONT_ASCENT" {
            if face.ascent || !numbers(line, name, *face.ascent) || face.ascent < 1 return false;
        } else if name == "FONT_DESCENT" {
            if face.descent >= 0 || !numbers(line, name, *face.descent) || face.descent < 0 return false;
        } else if name == "CHARSET_REGISTRY" {
            if value != "\"ISO10646\"" return false;
        } else if name == "CHARSET_ENCODING" {
            if value != "\"1\"" return false;
        } else if value.count < 2 || value[0] != #char "\"" || value[value.count-1] != #char "\"" {
            ignored: s64;
            if !numbers(line, name, *ignored) return false;
        }
    }
    return next_line(source) == "ENDPROPERTIES" && face.ascent > 0 && face.descent >= 0 &&
           face.ascent + face.descent <= 64;
}

read_glyph :: (source: *string, glyph: *Glyph, bounds: Box) -> string {
    line := next_line(source);
    key, _ := Str.parse_token(*line, "");
    _, named := Str.parse_token(*line, "");
    if key != "STARTCHAR" || !named || Str.trim(line) return "Expected STARTCHAR and one glyph name.";

    code: s64;
    if !numbers(next_line(source), "ENCODING", *code) || code < 0 || code > 0x10ffff ||
       (code >= 0xd800 && code <= 0xdfff) return "Expected a Unicode scalar encoding.";
    glyph.codepoint = cast(u32) code;

    scalable, vertical: s64;
    if !numbers(next_line(source), "SWIDTH", *scalable, *vertical) || scalable < 0 || vertical ||
       !numbers(next_line(source), "DWIDTH", *glyph.advance, *vertical) || vertical ||
       glyph.advance < 1 || glyph.advance > 64 return "Expected a horizontal advance of 1 to 64 pixels.";
    if !read_box(next_line(source), "BBX", *glyph.box) ||
       glyph.x_offset < bounds.x_offset || glyph.x_offset + glyph.width > bounds.x_offset + bounds.width ||
       glyph.y_offset < bounds.y_offset || glyph.y_offset + glyph.height > bounds.y_offset + bounds.height {
        return "Invalid glyph bounds.";
    }

    if next_line(source) != "BITMAP" return "Expected BITMAP after glyph bounds.";
    bits := (glyph.width + 7) / 8 * 8;
    for y: 0..glyph.height-1 {
        row := next_line(source);
        if row.count != bits / 4 || row[0] == #char "+" || row[0] == #char " " return "Invalid bitmap row.";
        word, ok, rest := string_to_int(row, 16, u64);
        if !ok || rest || (word & ((1 << (bits - glyph.width)) - 1)) return "Invalid bitmap digits or padding.";
        glyph.rows[y] = word << (64 - bits);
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
