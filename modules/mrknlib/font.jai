Font :: struct {
    id: u64;
    base_size: s32;
}

TextMetrics :: struct {
    width, height: float32;
    first_baseline, line_height: float32;
    line_count, fallback_count: s64;
}

get_font_default :: () -> Font {
    return .{DEFAULT_FONT_ID, DEFAULT_FONT_SIZE};
}

load_font :: (file_name: string) -> Font, string {
    return load_font(file_name, DEFAULT_TRUETYPE_SIZE);
}

load_font :: (file_name: string, font_size: int) -> Font, string {
    face, base_size, error := load_face(file_name, font_size);
    if error {
        log_error("%", error);
        return get_font_default(), error;
    }
    if !fonts.data fonts.allocator = context.default_allocator;
    last_font_id += 1;
    font := Font.{last_font_id, base_size};
    array_add(*fonts, Loaded_Font.{font = font, face = face});
    return font, "";
}

is_font_valid :: (font: Font) -> bool {
    return find_font(font) != null;
}

unload_font :: (font: Font) -> bool, string {
    if font.id == DEFAULT_FONT_ID return false, "The default font belongs to the library and stays loaded.";
    for *loaded, index: fonts if loaded.font.id == font.id {
        for *page: loaded.pages if page.texture.id loaded.release_page(page.texture);
        bitmap.release(*loaded.face);
        array_unordered_remove_by_index(*fonts, index);
        if !fonts.count array_reset(*fonts);
        return true, "";
    }
    return false, NO_FONT;
}

measure_text :: (text: string, font_size: int) -> s32 {
    size, spacing := default_text_size(font_size);
    return cast(s32) measure_text(get_font_default(), text, size, spacing).x;
}

measure_text :: (font: Font, text: string, font_size: float32, spacing: float32) -> Vector2 {
    if !text return .{};
    layout, error := measured_layout(font, text, font_size, spacing);
    if error return .{};
    width := cast(float32) layout.widest_line * cast(float32) layout.scale + cast(float32) (layout.longest_line - 1) * spacing;
    return .{width, layout_height(layout, font_size)};
}

measure_text_lines :: (font: Font, text: string, font_size: float32, spacing: float32) -> TextMetrics, string {
    layout, error := measured_layout(font, text, font_size, spacing);
    if error return .{}, error;
    return .{
        width = cast(float32) layout.width,
        height = layout_height(layout, font_size),
        first_baseline = cast(float32) (cast(float64) layout.face.ascent * layout.scale),
        line_height = cast(float32) layout.line_step,
        line_count = layout.line + 1,
        fallback_count = layout.fallback_count,
    }, "";
}

draw_fps :: (x: int, y: int) -> bool, string {
    mark := get_temporary_storage_mark();
    defer set_temporary_storage_mark(mark);
    fps := get_fps();
    color := ifx fps < 15 then RED else ifx fps < 30 then ORANGE else LIME;
    return draw_text(tprint("% FPS", formatInt(fps, minimum_digits = 2, padding = #char " ")), x, y, 20, color);
}

draw_text :: (text: string, x: int, y: int, font_size: int, color: Color) -> bool, string {
    size, spacing := default_text_size(font_size);
    return draw_text(get_font_default(), text, .{xx x, xx y}, size, spacing, color);
}

draw_text :: (font: Font, text: string, position: Vector2, font_size: float32, spacing: float32,
              tint: Color = WHITE) -> bool, string {
    return draw_text(font, text, position, .{}, 0, font_size, spacing, tint);
}

draw_text :: (font: Font, text: string, position: Vector2, origin: Vector2, rotation: float32, font_size: float32,
              spacing: float32, tint: Color = WHITE) -> bool, string {
    scope_error := draw_2d_scope_error("draw_text");
    if scope_error return false, scope_error;
    loaded, error := find_text_font(font, font_size, spacing);
    if error return false, error;
    if !finite_point(position) || !finite_point(origin) || !Math.is_finite(rotation) {
        return false, "The position, origin and rotation of a text must be finite.";
    }

    place := Text_Place.{position = position, origin = origin};
    place.cosine, place.sine = turn(rotation);
    ready: [MAX_GLYPH_PAGES] bool;
    for prepare: bool.[true, false] {
        cursor := text_layout(loaded, text, font_size, spacing);
        while true {
            using placed, found := bitmap.next_glyph(*cursor);
            if !found break;
            if glyph.codepoint == 32 || !glyph.width || !glyph.height continue;
            corners := text_corners(place, left, top, right, bottom);
            if outside_frame(corners) continue;

            slot := glyph - loaded.face.glyphs.data;
            number := slot / GLYPHS_PER_PAGE;
            if prepare {
                if ready[number] continue;
                error = prepare_glyph_page(loaded, number);
                if error return false, error;
                ready[number] = true;
                continue;
            }
            page := *loaded.pages[number];
            region := glyph_region(page, slot % GLYPHS_PER_PAGE, glyph);
            if !shader_is_active() && to_screen_length(cast(float32) cursor.scale) > MAX_SINGLE_GLYPH_SCALE {
                draw_glyph_cells(page.texture, region, place, left, top, cursor.scale, tint);
                continue;
            }
            source := Source_Region.{xx region.x, xx region.y, xx (region.x + region.width), xx (region.y + region.height)};
            drawn, diagnostic := append_texture(page.texture, source, corners, tint);
            if !drawn return false, diagnostic;
        }
    }
    return true, "";
}

#scope_file

Text_Place :: struct {
    position, origin: Vector2;
    cosine, sine: float64;
}

default_text_size :: (font_size: s64) -> size: float32, spacing: float32 {
    size := max(font_size, DEFAULT_FONT_SIZE);
    return cast(float32) size, cast(float32) (size / DEFAULT_FONT_SIZE);
}

find_text_font :: (font: Font, font_size: float32, spacing: float32) -> *Loaded_Font, string {
    loaded := find_font(font);
    if !loaded return null, NO_FONT;
    if !Math.is_finite(font_size) || font_size <= 0 return null, "The font size must be positive and finite.";
    if !Math.is_finite(spacing) return null, "The text spacing must be finite.";
    return loaded, "";
}

text_layout :: (loaded: *Loaded_Font, text: string, font_size: float32, spacing: float32) -> bitmap.Layout {
    return .{
        face = *loaded.face,
        text = text,
        scale = cast(float64) font_size / loaded.font.base_size,
        spacing = spacing,
        line_step = cast(float64) font_size + LINE_SPACING,
    };
}

measured_layout :: (font: Font, text: string, font_size: float32, spacing: float32) -> bitmap.Layout, string {
    loaded, error := find_text_font(font, font_size, spacing);
    if error return .{}, error;
    layout := text_layout(loaded, text, font_size, spacing);
    while true {
        _, found := bitmap.next_glyph(*layout);
        if !found return layout, "";
    }
    return layout, "";
}

layout_height :: (layout: bitmap.Layout, font_size: float32) -> float32 {
    return cast(float32) (cast(float64) layout.line * layout.line_step + font_size);
}

text_corners :: (place: Text_Place, left: float64, top: float64, right: float64, bottom: float64) -> [4] Vector2 {
    corner :: (x: float64, y: float64) -> Vector2 #expand {
        across := x - place.origin.x;
        down := y - place.origin.y;
        return to_screen(place.position.x + across * place.cosine - down * place.sine,
                         place.position.y + across * place.sine + down * place.cosine);
    }
    return .[corner(left, top), corner(right, top), corner(right, bottom), corner(left, bottom)];
}

load_face :: (file_name: string, font_size: s64) -> bitmap.Face, base_size: s32, error: string {
    if last_font_id == DEFAULT_FONT_ID - 1 return .{}, 0, "No more font IDs are available.";
    bdf, error := starts_as_bdf(file_name);
    if error return .{}, 0, error;
    if bdf {
        face, reason := bitmap.load(file_name);
        return face, cast(s32) (face.ascent + face.descent), reason;
    }
    pixel_size := to_s32(font_size);
    face, reason := truetype.load(file_name, pixel_size);
    return face, pixel_size, reason;
}

starts_as_bdf :: (file_name: string) -> bool, string {
    if !file_name return false, "Provide a font file name.";
    for byte: file_name if !byte return false, "The font file name cannot contain a null byte.";
    file := SDL_IOFromFile(temp_c_string(file_name), "rb");
    if !file return false, tprint("Could not open % (%).", file_name, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);
    start: [BDF_START.count] u8;
    count := SDL_ReadIO(file, start.data, start.count);
    return string.{cast(s64) count, start.data} == BDF_START, "";
}

#import "Basic";
#import "Extensions/SDL3";
#import "mrknlib/angles";
Math :: #import "Math";

bitmap :: #import "mrknlib/bitmap_font";
truetype :: #import "mrknlib/truetype";
builtin :: #import "mrknlib/default_font";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

DEFAULT_FONT_ID :: cast(u64) 0xffffffffffffffff;
DEFAULT_FONT_SIZE :: builtin.ASCENT + builtin.DESCENT;
DEFAULT_TRUETYPE_SIZE :: 32;
LINE_SPACING :: 2;
BDF_START :: "STARTFONT";
NO_FONT :: "Provide a live font. This one is empty or already unloaded.";
GLYPH_COLUMNS :: 16;
MAX_SINGLE_GLYPH_SCALE :: 256;
GLYPHS_PER_PAGE :: GLYPH_COLUMNS * 8;
MAX_GLYPH_PAGES :: (bitmap.MAX_GLYPHS + GLYPHS_PER_PAGE - 1) / GLYPHS_PER_PAGE;

Glyph_Region :: struct {
    x, y, width, height: s32;
}

Glyph_Page :: struct {
    texture: Texture2D;
    cell_width, cell_height: s32;
}

Loaded_Font :: struct {
    font: Font;
    face: bitmap.Face;
    pages: [MAX_GLYPH_PAGES] Glyph_Page;
    release_page: #type (texture: Texture2D) -> bool, string;
}

default_glyphs := builtin.GLYPHS;
default_font: Loaded_Font = .{
    font = .{DEFAULT_FONT_ID, DEFAULT_FONT_SIZE},
    face = .{ascent = builtin.ASCENT, descent = builtin.DESCENT},
};
fonts: [..] Loaded_Font;
last_font_id: u64;

find_font :: (font: Font) -> *Loaded_Font {
    if font.id == DEFAULT_FONT_ID {
        if !default_font.face.glyphs.data default_font.face.glyphs = default_glyphs;
        return *default_font;
    }
    for *loaded: fonts if loaded.font.id == font.id return loaded;
    return null;
}

draw_glyph_cells :: (texture: Texture2D, region: Glyph_Region, place: Text_Place, left: float64, top: float64,
                     scale: float64, tint: Color) {
    rgba := color_bytes(tint);
    picture := backend.queue_texture(texture.id);
    for row: 0..region.height-1 {
        above := top + cast(float64) row * scale;
        below := top + cast(float64) (row + 1) * scale;
        if outside_frame(text_corners(place, left, above, left + cast(float64) region.width * scale, below)) continue;
        v := cast(float32) (region.y + row);
        for column: 0..region.width-1 {
            u := cast(float32) (region.x + column);
            cell := backend.Vertex.{color = rgba, texel = .[u, v], bounds = .[u, v, u, v]};
            corners := text_corners(place, left + cast(float64) column * scale, above,
                                    left + cast(float64) (column + 1) * scale, below);
            append_rectangle(corners, cell, picture);
        }
    }
}

glyph_region :: (page: *Glyph_Page, cell: s64, glyph: *bitmap.Glyph) -> Glyph_Region {
    x := cast(s32) (cell % GLYPH_COLUMNS) * page.cell_width;
    y := cast(s32) (cell / GLYPH_COLUMNS) * page.cell_height;
    return .{x, y, xx glyph.width, xx glyph.height};
}

prepare_glyph_page :: (loaded: *Loaded_Font, number: s64) -> string {
    page := *loaded.pages[number];
    if backend.texture_size(page.texture.id) return "";

    first := number * GLYPHS_PER_PAGE;
    count := min(GLYPHS_PER_PAGE, loaded.face.glyphs.count - first);
    glyphs: [] bitmap.Glyph = .{count, loaded.face.glyphs.data + first};
    for *glyph: glyphs {
        page.cell_width = max(page.cell_width, cast(s32) glyph.width);
        page.cell_height = max(page.cell_height, cast(s32) glyph.height);
    }
    width := page.cell_width * cast(s32) min(count, GLYPH_COLUMNS);
    height := page.cell_height * cast(s32) ((count + GLYPH_COLUMNS - 1) / GLYPH_COLUMNS);
    bytes := width * height * 4;
    pixels: [] u8 = .{bytes, cast(*u8) SDL_calloc(cast(u64) bytes, 1)};
    if !pixels.data return "Could not allocate memory for the glyph atlas.";
    defer SDL_free(pixels.data);

    colors := cast(*Color) pixels.data;
    for *glyph, cell: glyphs {
        region := glyph_region(page, cell, glyph);
        for y: 0..region.height-1 {
            row := (region.y + y) * width + region.x;
            for x: 0..region.width-1 {
                alpha: u8;
                if glyph.coverage alpha = glyph.coverage[y * region.width + x];
                else if glyph.rows[y] & (0x8000000000000000 >> x) alpha = 255;
                if alpha colors[row + x] = .{255, 255, 255, alpha};
            }
        }
    }
    texture, error := upload_image(.{data = pixels, width = width, height = height});
    if error return error;
    page.texture = texture;
    loaded.release_page = unload_texture;
    return "";
}
