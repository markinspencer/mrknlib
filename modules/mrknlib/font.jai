Font :: struct {
    id: u64;
}

Text_Metrics :: bitmap.Text_Metrics;

get_font_default :: () -> Font {
    return .{DEFAULT_FONT_ID};
}

measure_default_text :: (text: string, scale: s32 = 1) -> Text_Metrics, string {
    return measure_text(get_font_default(), text, scale);
}

draw_default_text :: (text: string, position: Vec2, scale: s32 = 1, tint: Color = WHITE) -> bool, string {
    return draw_text_with_font("draw_default_text", get_font_default(), text, position, scale, tint);
}

load_font :: (path: string) -> Font, string {
    if last_font_id == DEFAULT_FONT_ID - 1 return .{}, "No more font IDs are available.";
    face, error := bitmap.load(path);
    if error return .{}, error;

    return register_font(face), "";
}

load_truetype_font :: (path: string, pixel_size: s32) -> Font, string {
    if last_font_id == DEFAULT_FONT_ID - 1 return .{}, "No more font IDs are available.";
    face, error := truetype.load(path, pixel_size);
    if error return .{}, error;
    return register_font(face), "";
}

release_font :: (font: Font) -> bool {
    index := font_index(font);
    if index < 0 return false;

    loaded := *fonts[index];
    for *page: loaded.pages if page.texture.id loaded.release_page(page.texture);
    bitmap.release(*loaded.face);
    array_unordered_remove_by_index(*fonts, index);
    if !fonts.count array_reset(*fonts);
    return true;
}

measure_text :: (font: Font, text: string, scale: s32 = 1) -> Text_Metrics, string {
    loaded := find_font(font);
    if !loaded return .{}, "Provide a live font to measure text.";
    if scale <= 0 return .{}, "Text scale must be positive.";

    cursor := bitmap.layout(*loaded.face, text, scale);
    while cursor.offset < text.count {
        _, _, error := bitmap.next_glyph(*cursor);
        if error return .{}, error;
    }
    return cursor.metrics, "";
}

draw_text :: (font: Font, text: string, position: Vec2, scale: s32 = 1,
              tint: Color = WHITE) -> bool, string {
    return draw_text_with_font("draw_text", font, text, position, scale, tint);
}

#scope_file

draw_text_with_font :: (operation: string, font: Font, text: string, position: Vec2, scale: s32,
                        tint: Color) -> bool, string {
    scope_error := draw_2d_scope_error(operation);
    if scope_error return false, scope_error;
    loaded := find_font(font);
    if !loaded return false, "Provide a live font to draw text.";
    if scale <= 0 return false, "Text scale must be positive.";
    if !finite_point(position) return false, "Text position must be finite.";

    ready: [MAX_GLYPH_PAGES] bool;
    for prepare: bool.[true, false] {
        cursor := bitmap.layout(*loaded.face, text, scale);
        while cursor.offset < text.count {
            glyph, pen, error := bitmap.next_glyph(*cursor);
            if error return false, error;
            if !glyph || glyph.codepoint == 32 || !glyph.width || !glyph.height continue;

            baseline := cursor.metrics.height - (loaded.face.descent + loaded.face.line_gap) * scale;
            x := glyph_coordinate(position.x, pen, glyph.x_offset * scale);
            y := glyph_coordinate(position.y, baseline, -(glyph.y_offset + glyph.height) * scale);
            if x >= frame.width || y >= frame.height || x + cast(float64) (glyph.width * scale) <= 0 ||
               y + cast(float64) (glyph.height * scale) <= 0 continue;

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
            if scale > MAX_SINGLE_SPRITE_SCALE {
                draw_glyph_cells(page.texture, region, x, y, scale, tint);
                continue;
            }
            factor := cast(float32) scale;
            drawn, diagnostic := draw_sprite(page.texture, .{xx x, xx y}, region, scale = .{factor, factor}, tint = tint);
            if !drawn return false, diagnostic;
        }
    }
    return true, "";
}

#import "Basic";
#import "Extensions/SDL3";

bitmap :: #import "mrknlib/bitmap_font";
truetype :: #import "mrknlib/truetype";
builtin :: #import "mrknlib/default_font";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;

DEFAULT_FONT_ID :: cast(u64) 0xffffffffffffffff;
GLYPH_COLUMNS :: 16;
MAX_SINGLE_SPRITE_SCALE :: 256;
GLYPHS_PER_PAGE :: GLYPH_COLUMNS * 8;
MAX_GLYPH_PAGES :: (bitmap.MAX_GLYPHS + GLYPHS_PER_PAGE - 1) / GLYPHS_PER_PAGE;

Glyph_Page :: struct {
    texture: Texture;
    cell_width, cell_height: s32;
}

Loaded_Font :: struct {
    id: u64;
    face: bitmap.Face;
    pages: [MAX_GLYPH_PAGES] Glyph_Page;
    release_page: #type (texture: Texture) -> bool;
}

default_glyphs := builtin.GLYPHS;
default_font: Loaded_Font = .{
    id = DEFAULT_FONT_ID,
    face = .{ascent = builtin.ASCENT, descent = builtin.DESCENT},
};
fonts: [..] Loaded_Font;
last_font_id: u64;

register_font :: (face: bitmap.Face) -> Font {
    if !fonts.data fonts.allocator = context.default_allocator;
    last_font_id += 1;
    array_add(*fonts, Loaded_Font.{id = last_font_id, face = face});
    return .{last_font_id};
}

find_font :: (font: Font) -> *Loaded_Font {
    if font.id == DEFAULT_FONT_ID {
        if !default_font.face.glyphs.data default_font.face.glyphs = default_glyphs;
        return *default_font;
    }
    index := font_index(font);
    if index < 0 return null;
    return *fonts[index];
}

font_index :: (font: Font) -> s64 {
    for *entry, index: fonts if entry.id == font.id return index;
    return -1;
}

glyph_coordinate :: (origin: float32, distance: s64, bearing: s64) -> float64 {
    high := (distance >> 32) << 32;
    low := distance - high + bearing;
    return cast(float64) origin + cast(float64) high + cast(float64) low;
}

draw_glyph_cells :: (texture: Texture, region: Sprite_Source, x: float64, y: float64, scale: s32, tint: Color) {
    step := cast(float64) scale;
    first_column := cast(s32) (max(-x, 0.0) / step);
    first_row := cast(s32) (max(-y, 0.0) / step);
    rgba := color_bytes(tint);
    backend.queue_texture(texture.id);
    for row: first_row..region.height-1 {
        y0 := y + cast(float64) row * step;
        if y0 >= frame.height break;
        top := cast(float32) max(0.0, y0);
        bottom := cast(float32) min(y0 + step, cast(float64) frame.height);
        v := cast(float32) (region.y + row);
        for column: first_column..region.width-1 {
            x0 := x + cast(float64) column * step;
            if x0 >= frame.width break;
            left := cast(float32) max(0.0, x0);
            right := cast(float32) min(x0 + step, cast(float64) frame.width);
            u := cast(float32) (region.x + column);
            cell := backend.Vertex.{color = rgba, texel = .[u, v], bounds = .[u, v, u, v]};
            append_box(left, top, right, bottom, cell, texture.id);
        }
    }
}

glyph_region :: (page: *Glyph_Page, cell: s64, glyph: *bitmap.Glyph) -> Sprite_Source {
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
    texture, error := create_texture(width, height, pixels);
    if error return error;
    page.texture = texture;
    loaded.release_page = release_texture;
    return "";
}
