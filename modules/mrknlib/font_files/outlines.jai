#scope_module

read_outlines :: (bytes: [] u8, font_size: s64, codepoints: [] s32, type: FontType, format: PixelFormat)
                 -> [] GlyphInfo, first_baseline: s32, error: string {
    if font_size < 1 || font_size > MOST_PIXELS return .[], 0, "TrueType size must be 1 to 1024 pixels.";
    if bytes.count < 12 || bytes.count > MOST_FILE_BYTES return .[], 0, "Invalid font file size. Expected 12 bytes to 64 MiB.";
    kind := outline_kind(string.{4, bytes.data});
    if !kind return .[], 0, "Expected a BDF, OpenType or standalone TrueType font.";

    library: ft.FT_Library;
    status := ft.FT_Init_FreeType(*library);
    if status return .[], 0, tprint("FreeType did not start (error %).", status);
    defer ft.FT_Done_FreeType(library);
    if type == .SDF {
        spread: s32 = SDF_SPREAD;
        status = FT_Property_Set(library, "sdf".data, "spread".data, *spread);
        if status return .[], 0, tprint("FreeType cannot make SDF glyphs (error %).", status);
    }

    native: ft.FT_Face;
    status = ft.FT_New_Memory_Face(library, bytes.data, cast(ft.FT_Long) bytes.count, 0, *native);
    if status return .[], 0, tprint("Invalid % file (FreeType error %).", kind, status);
    defer ft.FT_Done_Face(native);

    drawing := Drawing.{native = native, size = font_size, type = type, format = format};
    defer array_free(drawing.sums);
    baseline, error := set_size(*drawing);
    if error return .[], 0, error;
    characters, unusable := wanted_characters(native, codepoints);
    defer array_free(characters);
    if unusable return .[], 0, unusable;

    glyphs := NewArray(characters.count, GlyphInfo);
    for * glyphs {
        character := characters[it_index];
        error = draw_glyph(*drawing, character, it);
        if !error continue;
        unload_font_data(glyphs);
        return .[], 0, tprint("% glyph for scalar %: %", kind, character.codepoint, error);
    }
    return glyphs, baseline, "";
}

#scope_file

#import "Basic";
ft :: #import "freetype";

libfreetype :: #library,system "freetype";
FT_Property_Set :: (library: ft.FT_Library, module_name: *u8, property_name: *u8, value: *void) -> ft.FT_Error #c_call #foreign libfreetype;

MOST_PIXELS :: 1024;
MOST_FILE_BYTES :: 64 * 1024 * 1024;
SHARPER_UP_TO :: 64;
FREETYPE_SCALE :: 64 * 65536;
SDF_SPREAD :: 2;
SDF_PADDING :: 4;
BITMAP_THRESHOLD :: 80;
GLYF : ft.FT_ULong : 0x676c7966;
CFF  : ft.FT_ULong : 0x43464620;
CFF2 : ft.FT_ULong : 0x43464632;
HMTX : ft.FT_ULong : 0x686d7478;
BYTES_OF_A_WIDTH :: 4;
SPACES :: s32.[0x20, 0xa0, 0x1680, 0x2000, 0x2001, 0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a,
               0x202f, 0x205f, 0x3000];
OUTLINE_FLAGS :: ft.FT_LOAD_NO_HINTING | ft.FT_LOAD_NO_AUTOHINT | ft.FT_LOAD_NO_BITMAP |
                 ft.FT_LOAD_NO_SVG | ft.FT_LOAD_PEDANTIC | ft.FT_LOAD_LINEAR_DESIGN;

Drawing :: struct {
    native: ft.FT_Face;
    size: s64;
    type: FontType;
    format: PixelFormat;
    font_scale: float32;
    shift: s64;
    longest_edge: s64;
    pixels: s64;
    sums: [..] u32;
}

outline_kind :: (magic: string) -> string {
    if magic == "\x00\x01\x00\x00" || magic == "true" return "TrueType";
    return ifx magic == "OTTO" then "OpenType" else "";
}

set_size :: (using drawing: *Drawing) -> first_baseline: s32, error: string {
    needed_flags :: ft.FT_FACE_FLAG_SCALABLE | ft.FT_FACE_FLAG_SFNT | ft.FT_FACE_FLAG_HORIZONTAL;
    if native.face_flags & needed_flags != needed_flags || !native.units_per_EM {
        return 0, "Expected scalable outlines and horizontal metrics.";
    }
    if !has_outline_table(native) return 0, "Expected a glyf or CFF table with outlines.";
    if ft.FT_Select_Charmap(native, .UNICODE) return 0, "Expected a Unicode character map.";
    lines := cast(*ft.TT_HoriHeader) ft.FT_Get_Sfnt_Table(native, .HHEA);
    if !lines || lines.Ascender <= 0 || lines.Descender > 0 return 0, "Expected a horizontal header with an ascent and a descent.";
    if table_bytes(native, HMTX) < cast(s64) lines.number_Of_HMetrics * BYTES_OF_A_WIDTH return 0, "The file ends before the widths of its characters.";

    font_scale = cast(float32) size / (cast(float32) lines.Ascender - cast(float32) lines.Descender);
    shift = ifx type != .SDF && size <= SHARPER_UP_TO then 2 else 0;
    longest_edge = clamp(16 * size, 256, 4096);
    raster_scale := cast(ft.FT_Long) (cast(float64) font_scale * (1 << shift) * FREETYPE_SCALE + 0.5);
    request := ft.FT_Size_RequestRec.{type = .SCALES, width = raster_scale, height = raster_scale};
    status := ft.FT_Request_Size(native, *request);
    if status return 0, tprint("Could not set font size % (FreeType error %).", size, status);
    return xx whole_pixels(lines.Ascender, font_scale), "";
}

has_outline_table :: (native: ft.FT_Face) -> bool {
    return table_bytes(native, GLYF) || table_bytes(native, CFF) || table_bytes(native, CFF2);
}

table_bytes :: (native: ft.FT_Face, tag: ft.FT_ULong) -> s64 {
    bytes: ft.FT_ULong;
    return ifx ft.FT_Load_Sfnt_Table(native, tag, 0, null, *bytes) then 0 else cast(s64) bytes;
}

wanted_characters :: (native: ft.FT_Face, codepoints: [] s32) -> [..] Character, error: string {
    characters: [..] Character;
    if codepoints {
        wanted := unique_characters(codepoints);
        defer array_free(wanted);
        if wanted.count > MOST_CHARACTERS return characters, TOO_MANY;
        for wanted {
            index := ft.FT_Get_Char_Index(native, xx it);
            if index array_add(*characters, .{it, xx index});
        }
        report_missing(characters.count, wanted.count);
        return characters, ifx characters then "" else NO_WANTED_CHARACTER;
    }
    index: ft.FT_UInt;
    codepoint := ft.FT_Get_First_Char(native, *index);
    while index && codepoint <= LAST_CODEPOINT {
        if codepoint < 0xd800 || codepoint > 0xdfff array_add(*characters, .{xx codepoint, xx index});
        if characters.count > MOST_CHARACTERS return characters, TOO_MANY;
        codepoint = ft.FT_Get_Next_Char(native, codepoint, *index);
    }
    return characters, ifx characters then "" else "The font has no characters.";
}

TOO_MANY :: "A font can have at most 65536 characters. Choose fewer with a list of codepoints.";

whole_pixels :: (font_units: s64, font_scale: float32) -> s64 {
    return cast(s64) (cast(float32) font_units * font_scale);
}

draw_glyph :: (using drawing: *Drawing, character: Character, glyph: *GlyphInfo) -> error: string {
    status := ft.FT_Load_Glyph(native, xx character.glyph, OUTLINE_FLAGS);
    if status return tprint("Could not load outline (FreeType error %).", status);
    slot := native.glyph;
    if slot.format != .OUTLINE return "Expected an outline.";
    advance_units := cast(s64) slot.linearHoriAdvance;
    if advance_units < 0 return "Expected a nonnegative advance.";
    glyph.value = character.codepoint;
    glyph.advance_x = to_s32(whole_pixels(advance_units, font_scale));
    glyph.image.format = format;
    if array_find(SPACES, character.codepoint) {
        error := allocate_glyph(drawing, glyph, glyph.advance_x, size);
        return error;
    }

    most_units := longest_edge * 64 << shift;
    if slot.metrics.width > most_units || slot.metrics.height > most_units return too_large(longest_edge);
    if !slot.outline.n_points return "";
    status = ft.FT_Render_Glyph(slot, ifx type == .SDF then .SDF else .NORMAL);
    if status return tprint("Could not draw outline (FreeType error %).", status);
    error := copy_drawing(drawing, slot, glyph);
    return error;
}

too_large :: (longest_edge: s64) -> error: string {
    return tprint("Glyph dimensions exceed % pixels.", longest_edge);
}

allocate_glyph :: (using drawing: *Drawing, glyph: *GlyphInfo, width: s64, height: s64) -> error: string {
    if !width || !height return "";
    if width > longest_edge || height > longest_edge return too_large(longest_edge);
    pixels += width * height;
    if pixels > MOST_GLYPH_PIXELS return TOO_MANY_GLYPH_PIXELS;
    error: string;
    glyph.image, error = blank_image(width, height, format);
    if !error && format == .UNCOMPRESSED_GRAY_ALPHA {
        for * pixels_as(glyph.image.data, White_Texel) it.* = .{};
    }
    return error;
}

copy_drawing :: (using drawing: *Drawing, slot: ft.FT_GlyphSlot, glyph: *GlyphInfo) -> error: string {
    raster := slot.bitmap;
    raster_width, raster_height, pitch: s64 = raster.width, raster.rows, raster.pitch;
    if !raster_width || !raster_height return "";
    if raster.pixel_mode != cast(u8) ft.FT_Pixel_Mode.GRAY || !raster.buffer || (pitch > -raster_width && pitch < raster_width) {
        return "Expected one byte for each pixel of a glyph.";
    }

    margin := ifx type == .SDF then SDF_PADDING - SDF_SPREAD else 0;
    round_up := (1 << shift) - 1;
    raster_left, raster_top: s64 = slot.bitmap_left, slot.bitmap_top;
    left := (raster_left >> shift) - margin;
    top := ((raster_top + round_up) >> shift) + margin;
    width := ((raster_left + raster_width + round_up) >> shift) + margin - left;
    height := top - ((raster_top - raster_height) >> shift) + margin;
    error := allocate_glyph(drawing, glyph, width, height);
    if error return error;
    glyph.offset_x = to_s32(left);
    glyph.offset_y = to_s32(whole_pixels((cast(*ft.TT_HoriHeader) ft.FT_Get_Sfnt_Table(native, .HHEA)).Ascender, font_scale) - top);

    first_row := raster.buffer;
    if pitch < 0 first_row -= pitch * (raster_height - 1);
    pad_left, pad_top := raster_left - (left << shift), (top << shift) - raster_top;
    bytes := bytes_per_pixel(format);
    if sums.count < width array_resize(*sums, width);
    for y: 0..height - 1 {
        memset(sums.data, 0, width * size_of(u32));
        source_y := (y << shift) - pad_top;
        for row: max(source_y, 0)..min(source_y + round_up, raster_height - 1) {
            samples := string.{raster_width, first_row + row * pitch};
            if shift == 2 add_blocks_of_four(sums.data, samples, pad_left);
            else for sample: samples sums[it_index + pad_left] = sample;
        }
        target := glyph.image.data.data + y * width * bytes + bytes - 1;
        half, both := (1 << (2 * shift)) >> 1, 2 * shift;
        for x: 0..width - 1 target[x * bytes] = final_value(xx ((sums[x] + half) >> both), type);
    }
    return "";
}

add_blocks_of_four :: (sums: *u32, samples: string, pad_left: s64) {
    PAIRS : u32 : 0x00ff_00ff;
    column := 0;
    while column < samples.count && (column + pad_left) & 3 {
        sums[(column + pad_left) >> 2] += samples[column];
        column += 1;
    }
    target := sums + ((column + pad_left) >> 2);
    while column + 4 <= samples.count {
        four := (cast(*u32) (samples.data + column)).*;
        pairs := (four & PAIRS) + ((four >> 8) & PAIRS);
        target.* += (pairs & 0xffff) + (pairs >> 16);
        target += 1;
        column += 4;
    }
    for column..samples.count - 1 target.* += samples[it];
}

final_value :: inline (coverage: u32, type: FontType) -> u8 {
    if type == .BITMAP return ifx coverage < BITMAP_THRESHOLD then 0 else 255;
    return xx coverage;
}
