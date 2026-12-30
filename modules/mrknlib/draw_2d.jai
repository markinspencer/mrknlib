set_shapes_texture :: (texture: Texture2D, source: Rectangle) -> bool, string {
    if !texture.id || !source.width || !source.height {
        frame.shapes = .{};
        return true, "";
    }
    if is_drawn_into(texture.id) return false, "Call end_texture_mode() before using this render texture for shapes.";
    shapes := Shapes_Texture.{texture = texture, x = source.x, y = source.y, width = source.width, height = source.height};
    _, _, error := texel_bounds(texture.id, shapes_region(shapes));
    if error return false, error;
    frame.shapes = shapes;
    return true, "";
}

get_shapes_texture :: () -> Texture2D {
    return ifx has_shapes_texture() then frame.shapes.texture else .{};
}

get_shapes_texture_rectangle :: () -> Rectangle {
    if !has_shapes_texture() return .{0, 0, 1, 1};
    using frame.shapes;
    return .{x, y, width, height};
}

draw_pixel :: (x: int, y: int, color: Color) -> bool, string {
    ok, error := draw_pixel(.{xx x, xx y}, color);
    return ok, error;
}

draw_pixel :: (position: Vector2, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_pixel");
    if error return false, error;
    place_rectangle(.{x = position.x, y = position.y, width = 1, height = 1}, color);
    return true, "";
}

draw_rectangle :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string {
    ok, error := draw_rectangle(Rectangle.{xx x, xx y, xx width, xx height}, color);
    return ok, error;
}

draw_rectangle :: (position: Vector2, size: Vector2, color: Color) -> bool, string {
    ok, error := draw_rectangle(Rectangle.{position.x, position.y, size.x, size.y}, color);
    return ok, error;
}

draw_rectangle :: (rec: Rectangle, color: Color) -> bool, string {
    ok, error := draw_rectangle(rec, .{}, 0, color);
    return ok, error;
}

draw_rectangle :: (rec: Rectangle, origin: Vector2, rotation: float32, color: Color) -> bool, string {
    if frame_accepts_draws() frame.rectangle_calls += 1;
    error := draw_2d_scope_error("draw_rectangle");
    if error return false, error;
    place_rectangle(.{rec.x, rec.y, rec.width, rec.height, origin, rotation}, color);
    return true, "";
}

draw_line :: (start_x: int, start_y: int, end_x: int, end_y: int, color: Color) -> bool, string {
    ok, error := draw_line(.{xx start_x, xx start_y}, .{xx end_x, xx end_y}, color);
    return ok, error;
}

draw_line :: (start: Vector2, end: Vector2, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_line");
    if error return false, error;
    from, to := to_screen(start), to_screen(end);
    if finite_point(from) && finite_point(to) append_thin_line(from, to, color);
    return true, "";
}

draw_line :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_line");
    if error return false, error;
    width := to_screen_length(thick);
    if width <= 0 || !Math.is_finite(width) return true, "";
    from := to_screen(start);
    to := to_screen(end);
    if !finite_point(from) || !finite_point(to) return true, "";

    dx := cast(float64) to.x - from.x;
    dy := cast(float64) to.y - from.y;
    length := Math.sqrt(dx * dx + dy * dy);
    if length == 0 return true, "";
    x := dx / length;
    y := dy / length;
    half := cast(float64) width * 0.5;
    offset := (cast(float64) from.y * to.x - cast(float64) from.x * to.y) / length;
    first, last := x * from.x + y * from.y, x * to.x + y * to.y;
    near, far := offset - half, offset + half;
    if !places_change_later() {
        reach_x := Math.abs(y) * half;
        reach_y := Math.abs(x) * half;
        if max(from.x, to.x) <= -reach_x || min(from.x, to.x) >= frame.width + reach_x return true, "";
        if max(from.y, to.y) <= -reach_y || min(from.y, to.y) >= frame.height + reach_y return true, "";
        first, last = clip_line_axis(x, y, first, last);
        near, far = clip_line_axis(-y, x, near, far);
        if first >= last || near >= far return true, "";
    }

    rgba := color_bytes(color);
    append_quad(0, .[
        line_vertex(x, y, first, near, rgba),
        line_vertex(x, y, last, near, rgba),
        line_vertex(x, y, last, far, rgba),
        line_vertex(x, y, first, far, rgba)
    ]);
    return true, "";
}

draw_circle :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string {
    ok, error := draw_circle(.{xx center_x, xx center_y}, radius, color);
    return ok, error;
}

draw_circle :: (center: Vector2, radius: float32, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_circle");
    if error return false, error;
    if shapes_are_textured() {
        ok:, error = draw_whole_ring(center, 0, radius, color);
        return ok, error;
    }
    append_ring(to_screen(center), to_screen_length(radius), to_screen_length(radius), color);
    return true, "";
}

draw_circle_lines :: (center_x: int, center_y: int, radius: float32, color: Color) -> bool, string {
    ok, error := draw_circle_lines(.{xx center_x, xx center_y}, radius, color);
    return ok, error;
}

draw_circle_lines :: (center: Vector2, radius: float32, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_circle_lines");
    if error return false, error;
    if stereo_is_active() {
        ok:, error = draw_poly_lines(center, CIRCLE_SEGMENTS, radius, 0, color);
        return ok, error;
    }
    drawn_radius := to_screen_length(radius);
    if shader_is_active() {
        half_a_pixel := 0.5 / to_screen_length(1);
        ok:, error = draw_whole_ring(center, radius - half_a_pixel, radius + half_a_pixel, color);
        return ok, error;
    }
    if drawn_radius > 0 append_ring(to_screen(center), drawn_radius + 0.5, 1, color);
    return true, "";
}

draw_circle_lines :: (center: Vector2, radius: float32, thick: float32, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_circle_lines");
    if error return false, error;
    if shapes_are_textured() {
        ok:, error = draw_whole_ring(center, radius - thick, radius, color);
        return ok, error;
    }
    edge, width := to_screen_length(radius), to_screen_length(thick);
    append_ring(to_screen(center), max(edge, edge - width), Math.abs(width), color);
    return true, "";
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

CIRCLE_SEGMENTS :: 36;

place_rectangle :: (placed: Placed_Rectangle, color: Color) {
    grows := placed.width > 0 && placed.height > 0;
    shrinks := placed.width < 0 && placed.height < 0;
    if !grows && !shrinks return;
    vertex := backend.Vertex.{color = color_bytes(color)};
    textured := shapes_are_textured();
    if grows && !textured && !stereo_is_active() && untransformed(placed) &&
       finite_point(.{placed.x, placed.y}) && finite_point(.{placed.width, placed.height}) {
        left, top := max(placed.x, 0.0), max(placed.y, 0.0);
        right, bottom := min(placed.x + placed.width, frame.width), min(placed.y + placed.height, frame.height);
        if right > left && bottom > top append_box(left, top, right, bottom, vertex);
        return;
    }
    corners := place_corners(placed);
    if textured append_shape(.[corners[0], corners[3], corners[2], corners[1]], .[vertex, vertex, vertex, vertex]);
    else append_rectangle(corners, vertex);
}

draw_whole_ring :: (center: Vector2, inner_radius: float32, outer_radius: float32, color: Color) -> bool, string {
    if !finite_point(center) || !Math.is_finite(inner_radius) || !Math.is_finite(outer_radius) return true, "";
    ok, error := draw_ring(center, inner_radius, outer_radius, 0, 360, CIRCLE_SEGMENTS, color);
    return ok, error;
}

append_ring :: (center: Vector2, radius: float32, thickness: float32, color: Color) {
    if radius <= 0 || thickness <= 0 return;
    if !finite_point(center) || !Math.is_finite(radius) || !Math.is_finite(thickness) return;

    left := max(center.x - radius, 0.0);
    top := max(center.y - radius, 0.0);
    right := min(center.x + radius, frame.width);
    bottom := min(center.y + radius, frame.height);
    if right <= 0 || bottom <= 0 || left >= frame.width || top >= frame.height return;

    circle := backend.Vertex.{
        color = color_bytes(color),
        texel = .[frame.width, frame.height],
        bounds = .[center.x, center.y, radius, max(radius - thickness, 0.0)]
    };
    append_box(left - 0.5, top - 0.5, right + 0.5, bottom + 0.5, circle);
}

clip_line_axis :: (x: float64, y: float64, low: float64, high: float64) -> float64, float64 {
    width := x * frame.width;
    height := y * frame.height;
    first := min(width, 0.0) + min(height, 0.0);
    last := max(width, 0.0) + max(height, 0.0);
    return max(low, first), min(high, last);
}

line_vertex :: (x: float64, y: float64, along: float64, across: float64, color: [4] u8) -> backend.Vertex {
    px := cast(float32) ((x * along - y * across) * 2 / frame.width - 1);
    py := cast(float32) ((y * along + x * across) * 2 / frame.height - 1);
    return .{position = .[px, py], color = color};
}
