TextMetrics :: struct {
    width, height: float32;
    first_baseline, line_height: float32;
    line_count, fallback_count: s64;
}

measure_text :: (text: string, font_size: int) -> s32 {
    size, spacing := default_text_size(font_size);
    return cast(s32) measure_text(get_font_default(), text, size, spacing).x;
}

measure_text :: (font: Font, text: string, font_size: float32, spacing: float32) -> Vector2 {
    return text_area(font, text, font_size, spacing);
}

measure_text_codepoints :: (font: Font, codepoints: [] s32, font_size: float32, spacing: float32) -> Vector2 {
    return text_area(font, codepoints, font_size, spacing);
}

measure_text_lines :: (font: Font, text: string, font_size: float32, spacing: float32) -> TextMetrics, string {
    layout, error := measured_layout(font, text, font_size, spacing);
    if error return .{}, error;
    return .{
        width = cast(float32) layout.width,
        height = layout_height(layout, font_size),
        first_baseline = cast(float32) (cast(float64) layout.font.first_baseline * layout.scale),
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
    return draw_characters("draw_text", font, text, position, origin, rotation, font_size, spacing, tint);
}

draw_text_codepoint :: (font: Font, codepoint: s32, position: Vector2, font_size: float32, tint: Color = WHITE) -> bool, string {
    drawing, error := begin_text("draw_text_codepoint", font, position, .{}, 0, font_size, 0, tint);
    if error return false, error;
    layout := text_layout(drawing.font, font_size, 0);
    placed, has_pixels := place_glyph(*layout, get_glyph_index(font, codepoint));
    if has_pixels error = draw_glyph(*drawing, placed, layout.scale);
    return !error, error;
}

draw_text_codepoints :: (font: Font, codepoints: [] s32, position: Vector2, font_size: float32, spacing: float32,
                         tint: Color = WHITE) -> bool, string {
    return draw_characters("draw_text_codepoints", font, codepoints, position, .{}, 0, font_size, spacing, tint);
}

#scope_module

default_text_size :: (font_size: s64) -> size: float32, spacing: float32 {
    size := max(font_size, BUILTIN_FONT_SIZE);
    return cast(float32) size, cast(float32) (size / BUILTIN_FONT_SIZE);
}

find_text_font :: (font: Font, font_size: float32, spacing: float32) -> *Loaded_Font, string {
    loaded := find_font(font);
    if !loaded return null, NO_FONT;
    if !Math.is_finite(font_size) || font_size <= 0 return null, "The font size must be positive and finite.";
    if !Math.is_finite(spacing) return null, "The text spacing must be finite.";
    return loaded, "";
}

text_area :: (font: Font, characters: $Characters, font_size: float32, spacing: float32) -> Vector2, error: string {
    if !characters.count return .{}, "";
    layout, error := measured_layout(font, characters, font_size, spacing);
    if error return .{}, error;
    width := cast(float32) layout.widest_line * cast(float32) layout.scale + cast(float32) (layout.longest_line - 1) * spacing;
    return .{width, layout_height(layout, font_size)}, "";
}

#scope_file

#import "Basic";
#import "mrknlib/angles";
Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

LARGEST_SCALE_OF_ONE_RECTANGLE :: 256;

Text_Drawing :: struct {
    font: *Loaded_Font;
    place: Text_Place;
    tint: Color;
    picture: u64;
    texture: Texture2D;
    padding, margin: float32;
    sharp: bool;
}

measured_layout :: (font: Font, characters: $Characters, font_size: float32, spacing: float32) -> Layout, string {
    loaded, error := find_text_font(font, font_size, spacing);
    if error return .{}, error;
    layout := text_layout(loaded, font_size, spacing);
    remaining := characters;
    while true {
        _, found := next_glyph(*layout, *remaining);
        if !found return layout, "";
    }
    return layout, "";
}

layout_height :: (layout: Layout, font_size: float32) -> float32 {
    return cast(float32) (cast(float64) layout.line * layout.line_step + font_size);
}

draw_characters :: ($operation: string, font: Font, characters: $Characters, position: Vector2, origin: Vector2, rotation: float32,
                    font_size: float32, spacing: float32, tint: Color) -> bool, string {
    drawing, error := begin_text(operation, font, position, origin, rotation, font_size, spacing, tint);
    if error return false, error;
    layout := text_layout(drawing.font, font_size, spacing);
    remaining := characters;
    while true {
        placed, found := next_glyph(*layout, *remaining);
        if !found return true, "";
        error = draw_glyph(*drawing, placed, layout.scale);
        if error return false, error;
    }
    return true, "";
}

begin_text :: ($operation: string, font: Font, position: Vector2, origin: Vector2, rotation: float32, font_size: float32,
               spacing: float32, tint: Color) -> Text_Drawing, error: string {
    scope_error := draw_2d_scope_error(operation);
    if scope_error return .{}, scope_error;
    loaded, error := find_text_font(font, font_size, spacing);
    if error return .{}, error;
    if !finite_point(position) || !finite_point(origin) || !Math.is_finite(rotation) {
        return .{}, "The position, origin and rotation of a text must be finite.";
    }
    drawing := Text_Drawing.{font = loaded, texture = loaded.font.texture, tint = tint};
    sampling := ifx font.id then loaded.sampling else backend.texture_sampling(drawing.texture.id);
    drawing.sharp = sampling.filter == .POINT;
    if !drawing.sharp {
        drawing.padding = xx loaded.font.glyph_padding;
        drawing.margin = max(drawing.padding, 1);
    }
    cosine, sine := turn(rotation);
    x, y := to_screen_exactly(position.x - origin.x * cosine + origin.y * sine, position.y - origin.x * sine - origin.y * cosine);
    right_x, right_y := to_screen_direction(cosine, sine);
    drawing.place = place_text(x, y, right_x, right_y, drawing.sharp, cast(float64) font_size / loaded.font.base_size);
    return drawing, "";
}

draw_glyph :: (drawing: *Text_Drawing, placed: Placed_Glyph, scale: float64) -> error: string {
    rec := drawing.font.font.recs[placed.number];
    outer := cast(float64) drawing.padding * scale;
    corners := text_corners(drawing, placed.left - outer, placed.top - outer, placed.right + outer, placed.bottom + outer);
    if outside_frame(corners) return "";
    if !drawing.picture {
        error: string;
        drawing.picture, error = ready_picture(drawing);
        if error return error;
    }
    if drawing.sharp && to_screen_length(cast(float32) scale) > LARGEST_SCALE_OF_ONE_RECTANGLE {
        draw_texels(drawing, rec, placed, scale);
        return "";
    }
    for corners if !finite_point(it) return "The corners of a drawn texture must be finite.";

    inside := rec.x >= 0 && rec.y >= 0 && rec.x + rec.width <= xx drawing.texture.width && rec.y + rec.height <= xx drawing.texture.height;
    if !inside return "A glyph lies outside the texture of its font.";

    using drawing;
    left, top := rec.x - padding, rec.y - padding;
    right, bottom := rec.x + rec.width + padding, rec.y + rec.height + padding;
    vertex := backend.Vertex.{color = color_bytes(tint), bounds = .[
        max(rec.x - margin, 0), max(rec.y - margin, 0),
        min(rec.x + rec.width + margin, xx texture.width) - 1, min(rec.y + rec.height + margin, xx texture.height) - 1
    ]};
    vertices := backend.Vertex.[vertex, vertex, vertex, vertex];
    vertices[0].texel = .[left, top];
    vertices[1].texel = .[right, top];
    vertices[2].texel = .[right, bottom];
    vertices[3].texel = .[left, bottom];
    append_placed(corners, vertices, picture, false);
    return "";
}

ready_picture :: (drawing: *Text_Drawing) -> picture: u64, error: string {
    using drawing;
    if is_drawn_into(texture.id) return 0, DRAWN_INTO_ITSELF;
    if font.font.id && !backend.texture_size(texture.id) {
        error := upload_font_texture(font);
        if error return 0, error;
    }
    _, outside, error := texel_bounds(texture.id, .{0, 0, xx texture.width, xx texture.height});
    if outside return 0, "The texture of the font is smaller than its width and height say.";
    if error return 0, error;
    return backend.queue_texture(texture.id), "";
}

text_corners :: inline (drawing: *Text_Drawing, left: float64, top: float64, right: float64, bottom: float64) -> [4] Vector2 {
    x, y := corner_on(drawing.place, left, top);
    across_x, across_y := (right - left) * drawing.place.right_x, (right - left) * drawing.place.right_y;
    down_x, down_y := (top - bottom) * drawing.place.right_y, (bottom - top) * drawing.place.right_x;
    return .[
        .{xx x, xx y}, .{xx (x + across_x), xx (y + across_y)},
        .{xx (x + across_x + down_x), xx (y + across_y + down_y)}, .{xx (x + down_x), xx (y + down_y)}
    ];
}

draw_texels :: (drawing: *Text_Drawing, rec: Rectangle, placed: Placed_Glyph, scale: float64) {
    rgba := color_bytes(drawing.tint);
    for row: 0..cast(s64) rec.height - 1 {
        above := placed.top + cast(float64) row * scale;
        below := placed.top + cast(float64) (row + 1) * scale;
        if outside_frame(text_corners(drawing, placed.left, above, placed.right, below)) continue;
        v := rec.y + cast(float32) row;
        for column: 0..cast(s64) rec.width - 1 {
            u := rec.x + cast(float32) column;
            cell := backend.Vertex.{color = rgba, texel = .[u, v], bounds = .[u, v, u, v]};
            corners := text_corners(drawing, placed.left + cast(float64) column * scale, above,
                                    placed.left + cast(float64) (column + 1) * scale, below);
            append_rectangle(corners, cell, drawing.picture);
        }
    }
}
