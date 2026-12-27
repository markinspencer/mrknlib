load :: (path: string, pixel_size: s32) -> bitmap.Face, string {
    if pixel_size < 1 || pixel_size > MAX_PIXEL_SIZE return .{}, "TrueType size must be 1 to 64 pixels.";
    if !path return .{}, "Provide a TrueType file path.";
    for byte: path if !byte return .{}, "Font path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    size := SDL_GetIOSize(file);
    if size < 12 || size > MAX_FILE_BYTES return .{}, tprint("Invalid TrueType file size for %. Expected 12 bytes to 16 MiB.", path);
    bytes := cast(u64) size;
    data := cast(*u8) SDL_malloc(bytes);
    if !data return .{}, "Could not allocate memory for the TrueType file.";
    defer SDL_free(data);
    if SDL_ReadIO(file, data, bytes) != bytes return .{}, tprint("Incomplete TrueType file %.", path);
    if memcmp(data, "\x00\x01\x00\x00".data, 4) != 0 {
        return .{}, tprint("Expected a BDF or standalone TrueType font at %.", path);
    }

    library: ft.FT_Library;
    status := ft.FT_Init_FreeType(*library);
    if status return .{}, tprint("Could not initialize FreeType (error %).", status);
    defer ft.FT_Done_FreeType(library);

    native: ft.FT_Face;
    status = ft.FT_New_Memory_Face(library, data, cast(ft.FT_Long) size, 0, *native);
    if status return .{}, tprint("Invalid TrueType file % (FreeType error %).", path, status);
    defer ft.FT_Done_Face(native);

    face: bitmap.Face;
    error := rasterize(native, pixel_size, *face);
    if error {
        bitmap.release(*face);
        return .{}, tprint("Could not load %. %", path, error);
    }
    return face, "";
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
bitmap :: #import "mrknlib/bitmap_font";
ft :: #import "freetype";

MAX_PIXEL_SIZE :: 64;
MAX_FILE_BYTES :: 16 * 1024 * 1024;
MAX_GLYPH_EDGE :: 256;
RASTER_SHIFT :: 2;
RASTER_SCALE :: 1 << RASTER_SHIFT;
RASTER_AREA :: RASTER_SCALE * RASTER_SCALE;
FREETYPE_SCALE :: 64 * 65536;
MAX_COVERAGE_BYTES :: 32 * 1024 * 1024;
OUTLINE_FLAGS :: ft.FT_LOAD_NO_HINTING | ft.FT_LOAD_NO_AUTOHINT | ft.FT_LOAD_NO_BITMAP |
                 ft.FT_LOAD_NO_SVG | ft.FT_LOAD_PEDANTIC | ft.FT_LOAD_LINEAR_DESIGN;

rasterize :: (native: ft.FT_Face, pixel_size: s32, face: *bitmap.Face) -> string {
    required_flags :: ft.FT_FACE_FLAG_SCALABLE | ft.FT_FACE_FLAG_SFNT | ft.FT_FACE_FLAG_HORIZONTAL;
    if native.face_flags & required_flags != required_flags || !native.units_per_EM {
        return "Expected scalable TrueType outlines and horizontal metrics.";
    }

    glyf_tag :: 0x676c7966;
    outline_bytes: ft.FT_ULong;
    if ft.FT_Load_Sfnt_Table(native, glyf_tag, 0, null, *outline_bytes) || !outline_bytes {
        return "Expected a TrueType glyf table.";
    }

    if ft.FT_Select_Charmap(native, .UNICODE) return "Expected a Unicode character map.";
    if !ft.FT_Get_Char_Index(native, #char " ") || !ft.FT_Get_Char_Index(native, #char "?") {
        return "The TrueType font must include space and question mark.";
    }
    lines := cast(*ft.TT_HoriHeader) ft.FT_Get_Sfnt_Table(native, .HHEA);
    if !lines || lines.Ascender <= 0 || lines.Descender > 0 return "Expected a horizontal header with an ascent and a descent.";
    font_scale := cast(float32) pixel_size / (cast(float32) lines.Ascender - cast(float32) lines.Descender);
    raster_scale := cast(ft.FT_Long) (cast(float64) font_scale * RASTER_SCALE * FREETYPE_SCALE + 0.5);
    request := ft.FT_Size_RequestRec.{type = .SCALES, width = raster_scale, height = raster_scale};
    error := ft.FT_Request_Size(native, *request);
    if error return tprint("Could not set TrueType size % (FreeType error %).", pixel_size, error);
    face.ascent = whole_pixels(lines.Ascender, font_scale);
    face.descent = pixel_size - face.ascent;

    count: s64;
    index: ft.FT_UInt;
    codepoint := ft.FT_Get_First_Char(native, *index);
    while index {
        if unicode_scalar(codepoint) count += 1;
        if count > bitmap.MAX_GLYPHS return "TrueType fonts may include at most 8192 mapped Unicode scalars.";
        codepoint = ft.FT_Get_Next_Char(native, codepoint, *index);
    }
    glyphs := cast(*bitmap.Glyph) SDL_calloc(cast(u64) count, size_of(bitmap.Glyph));
    if !glyphs return "Could not allocate memory for the TrueType glyphs.";
    face.glyphs = .{count, glyphs};

    coverage_bytes := cast(s64) MAX_COVERAGE_BYTES;
    codepoint = ft.FT_Get_First_Char(native, *index);
    for *glyph: face.glyphs {
        while !unicode_scalar(codepoint) codepoint = ft.FT_Get_Next_Char(native, codepoint, *index);
        reason := rasterize_glyph(native, index, font_scale, glyph, *coverage_bytes);
        if reason return tprint("TrueType glyph for scalar %: %", codepoint, reason);
        glyph.codepoint = codepoint;
        codepoint = ft.FT_Get_Next_Char(native, codepoint, *index);
    }
    return "";
}

whole_pixels :: (font_units: s64, font_scale: float32) -> s64 {
    return cast(s64) (cast(float32) font_units * font_scale);
}

unicode_scalar :: (value: u32) -> bool {
    return value <= 0x10ffff && (value < 0xd800 || value > 0xdfff);
}

rasterize_glyph :: (native: ft.FT_Face, index: ft.FT_UInt, font_scale: float32, glyph: *bitmap.Glyph, budget: *s64) -> string {
    error := ft.FT_Load_Glyph(native, index, OUTLINE_FLAGS);
    if error return tprint("Could not load outline (FreeType error %).", error);
    slot := native.glyph;
    if slot.format != .OUTLINE return "Expected a TrueType outline.";
    advance_units := cast(s64) slot.linearHoriAdvance;
    if advance_units < 0 return "Expected a nonnegative advance.";
    glyph.advance = whole_pixels(advance_units, font_scale);
    raster_limit :: MAX_GLYPH_EDGE * 64 * RASTER_SCALE;
    if slot.metrics.width > raster_limit || slot.metrics.height > raster_limit {
        return "Glyph dimensions exceed 256 pixels.";
    }

    error = ft.FT_Render_Glyph(slot, .NORMAL);
    if error return tprint("Could not rasterize outline (FreeType error %).", error);
    raster_width := cast(s64) slot.bitmap.width;
    raster_height := cast(s64) slot.bitmap.rows;
    if !raster_width || !raster_height return "";
    raster_left := cast(s64) slot.bitmap_left;
    raster_top := cast(s64) slot.bitmap_top;
    left := raster_left >> RASTER_SHIFT;
    right := (raster_left + raster_width + RASTER_SCALE - 1) >> RASTER_SHIFT;
    top := (raster_top + RASTER_SCALE - 1) >> RASTER_SHIFT;
    bottom := (raster_top - raster_height) >> RASTER_SHIFT;
    width := right - left;
    height := top - bottom;
    if width > MAX_GLYPH_EDGE || height > MAX_GLYPH_EDGE return "Glyph dimensions exceed 256 pixels.";
    pitch := cast(s64) slot.bitmap.pitch;
    if slot.bitmap.pixel_mode != cast(u8) ft.FT_Pixel_Mode.GRAY || slot.bitmap.num_grays != 256 ||
       !slot.bitmap.buffer || (pitch > -raster_width && pitch < raster_width) {
        return "Expected 8-bit glyph coverage.";
    }

    count := width * height;
    if count > budget.* return "TrueType glyph coverage exceeds 32 MiB.";
    glyph.coverage = cast(*u8) SDL_malloc(cast(u64) count);
    if !glyph.coverage return "Could not allocate memory for TrueType glyph coverage.";
    budget.* -= count;
    glyph.box = .{width, height, left, bottom};
    raster := slot.bitmap.buffer;
    if pitch < 0 raster -= pitch * (raster_height - 1);
    pad_left := raster_left - left * RASTER_SCALE;
    pad_top := top * RASTER_SCALE - raster_top;
    for y: 0..height-1 {
        source_y := y * RASTER_SCALE - pad_top;
        row_start := max(0, source_y);
        row_end := min(raster_height, source_y + RASTER_SCALE);
        for x: 0..width-1 {
            source_x := x * RASTER_SCALE - pad_left;
            column_start := max(0, source_x);
            column_end := min(raster_width, source_x + RASTER_SCALE);
            sum: s64;
            for row: row_start..row_end-1 {
                samples := raster + row * pitch;
                for column: column_start..column_end-1 sum += samples[column];
            }
            glyph.coverage[y * width + x] = cast(u8) ((sum + RASTER_AREA / 2) / RASTER_AREA);
        }
    }
    return "";
}
