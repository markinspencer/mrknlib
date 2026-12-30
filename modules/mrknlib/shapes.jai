draw_line_strip :: (points: [] Vector2, color: Color) -> bool, string {
    error := points_error("draw_line_strip", points, 2);
    if error return false, error;
    scratch();
    append_traces(color, points);
    return true, "";
}

draw_line_bezier :: (start: Vector2, end: Vector2, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_line_bezier", start.x, start.y, end.x, end.y, thick);
    if error return false, error;
    scratch();
    path: [CURVE_STEPS + 1] Vector2;
    for * path {
        amount := cast(float64) it_index / CURVE_STEPS;
        it.* = .{between(start, end, amount).x, between(start, end, eased(amount)).y};
    }
    append_stroke(path, thick, color);
    return true, "";
}

draw_line_dashed :: (start: Vector2, end: Vector2, dash_size: int, space_size: int, color: Color) -> bool, string {
    error := shape_error("draw_line_dashed", start.x, start.y, end.x, end.y);
    if error return false, error;
    length := distance(start, end);
    period := cast(float64) dash_size + space_size;
    shown_period := cast(float64) to_screen_length(1) * period;
    too_short := !stereo_is_active() && shown_period < 1;
    too_many := stereo_is_active() && length / period > MOST_MOVED_DASHES;
    if dash_size <= 0 || space_size <= 0 || length < period || too_short || too_many {
        append_thin_line(to_screen(start), to_screen(end), color);
        return true, "";
    }
    first, last: float64 = 0, 1;
    if !places_change_later() || length / period > MOST_MOVED_DASHES first, last = visible_part(to_screen(start), to_screen(end));
    first_dash := Math.floor(first * length / period);
    dashes := cast(s64) Math.ceil(last * length / period - first_dash);
    for 0..dashes-1 {
        from := (first_dash + it) * period / length;
        to := min(from + dash_size / length, 1.0);
        append_thin_line(to_screen(between(start, end, from)), to_screen(between(start, end, to)), color);
    }
    return true, "";
}

draw_triangle :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string {
    error := shape_error("draw_triangle", v1.x, v1.y, v2.x, v2.y, v3.x, v3.y);
    if error return false, error;
    append_triangle(v1, v2, v3, color);
    return true, "";
}

draw_triangle_gradient :: (v1: Vector2, v2: Vector2, v3: Vector2, c1: Color, c2: Color, c3: Color) -> bool, string {
    error := shape_error("draw_triangle_gradient", v1.x, v1.y, v2.x, v2.y, v3.x, v3.y);
    if error return false, error;
    append_colored(.[v1, v2, v3, v3], .[c1, c2, c3, c3]);
    return true, "";
}

draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, color: Color) -> bool, string {
    error := shape_error("draw_triangle_lines", v1.x, v1.y, v2.x, v2.y, v3.x, v3.y);
    if error return false, error;
    scratch();
    append_traces(color, .[v1, v2, v3, v1]);
    return true, "";
}

draw_triangle_lines :: (v1: Vector2, v2: Vector2, v3: Vector2, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_triangle_lines", v1.x, v1.y, v2.x, v2.y, v3.x, v3.y, thick);
    if error return false, error;
    center, radius := inscribed_circle(v1, v2, v3);
    if !(radius > 0) return true, "";
    scale := 1 - thick / radius;
    if scale <= 0 {
        append_triangle(v1, v2, v3, color);
        return true, "";
    }
    corners := Vector2.[v1, v2, v3, v1];
    offset: [4] Vector2;
    for corners offset[it_index] = .{
        cast(float32) (center[0] + (it.x - center[0]) * scale),
        cast(float32) (center[1] + (it.y - center[1]) * scale)
    };
    if thick < 0 append_band(offset, corners, color, WHOLE_PICTURE);
    else         append_band(corners, offset, color, WHOLE_PICTURE);
    return true, "";
}

draw_triangle_fan :: (points: [] Vector2, color: Color) -> bool, string {
    error := points_error("draw_triangle_fan", points, 3);
    if error return false, error;
    append_fan(points[0], array_view(points, 1), color, .[TOP_LEFT, BOTTOM_LEFT, BOTTOM_RIGHT]);
    return true, "";
}

draw_triangle_strip :: (points: [] Vector2, color: Color) -> bool, string {
    error := points_error("draw_triangle_strip", points, 3);
    if error return false, error;
    without_shapes_texture();
    for 2..points.count-1 append_triangle(points[it - 2], points[it - 1], points[it], color);
    return true, "";
}

draw_rectangle_gradient_v :: (x: int, y: int, width: int, height: int, top: Color, bottom: Color) -> bool, string {
    ok, error := draw_rectangle_gradient(.{xx x, xx y, xx width, xx height}, top, bottom, bottom, top);
    return ok, error;
}

draw_rectangle_gradient_h :: (x: int, y: int, width: int, height: int, left: Color, right: Color) -> bool, string {
    ok, error := draw_rectangle_gradient(.{xx x, xx y, xx width, xx height}, left, left, right, right);
    return ok, error;
}

draw_rectangle_gradient :: (rec: Rectangle, top_left: Color, bottom_left: Color, bottom_right: Color,
                            top_right: Color) -> bool, string {
    error := shape_error("draw_rectangle_gradient", rec.x, rec.y, rec.width, rec.height);
    if error return false, error;
    if (rec.width > 0) != (rec.height > 0) return true, "";
    right, bottom := rec.x + rec.width, rec.y + rec.height;
    append_colored(.[.{rec.x, rec.y}, .{rec.x, bottom}, .{right, bottom}, .{right, rec.y}],
                   .[top_left, bottom_left, bottom_right, top_right]);
    return true, "";
}

draw_rectangle_lines :: (x: int, y: int, width: int, height: int, color: Color) -> bool, string {
    error := shape_error("draw_rectangle_lines");
    if error return false, error;
    append_thin_rectangle(.{xx x, xx y, xx width, xx height}, color);
    return true, "";
}

draw_rectangle_lines :: (rec: Rectangle, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_rectangle_lines", rec.x, rec.y, rec.width, rec.height, thick);
    if error return false, error;
    append_rectangle_lines(rec, thick, color);
    return true, "";
}

draw_rectangle_rounded :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string {
    error := shape_error("draw_rectangle_rounded", rec.x, rec.y, rec.width, rec.height, roundness);
    if !error error = segments_error(segments);
    if error return false, error;
    if roundness <= 0 {
        ok:, error = draw_rectangle(rec, color);
        return ok, error;
    }
    if rec.width <= 0 || rec.height <= 0 return true, "";
    scratch();
    append_rounded(rec, corner_radius(rec, roundness), segments, color);
    return true, "";
}

draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, color: Color) -> bool, string {
    error := shape_error("draw_rectangle_rounded_lines", rec.x, rec.y, rec.width, rec.height, roundness);
    if !error error = segments_error(segments);
    if error return false, error;
    if roundness <= 0 {
        append_thin_rectangle(.{whole(rec.x), whole(rec.y), whole(rec.width), whole(rec.height)}, color);
        return true, "";
    }
    if rec.width <= 0 || rec.height <= 0 return true, "";
    scratch();
    radius := corner_radius(rec, roundness);
    append_traces(color, rounded_rim(rec, radius + 0.5, radius, corner_segments(segments, radius)));
    return true, "";
}

draw_rectangle_rounded_lines :: (rec: Rectangle, roundness: float32, segments: s64, thick: float32,
                                 color: Color) -> bool, string {
    error := shape_error("draw_rectangle_rounded_lines", rec.x, rec.y, rec.width, rec.height, roundness, thick);
    if !error error = segments_error(segments);
    if error return false, error;
    if roundness <= 0 {
        append_rectangle_lines(rec, thick, color);
        return true, "";
    }
    if rec.width <= 0 || rec.height <= 0 return true, "";
    scratch();
    radius := corner_radius(rec, roundness);
    count := corner_segments(segments, radius);
    outer := rounded_rim(rec, radius, radius - min(thick, 0), count);
    inner := rounded_rim(rec, radius, max(radius - max(thick, 0), 0.0), count);
    append_rounded_band(outer, inner, count, color);
    if thick > radius append_rectangle_band(rec, radius, min(thick, min(rec.width, rec.height) / 2), color);
    return true, "";
}

draw_poly :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string {
    error := shape_error("draw_poly", center.x, center.y, radius, rotation);
    if !error error = segments_error(sides);
    if error return false, error;
    scratch();
    append_fan(center, arc_rim(polygon_arc(center, sides, rotation), radius), color, .[TOP_LEFT, BOTTOM_RIGHT, TOP_RIGHT]);
    return true, "";
}

draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, color: Color) -> bool, string {
    error := shape_error("draw_poly_lines", center.x, center.y, radius, rotation);
    if !error error = segments_error(sides);
    if error return false, error;
    scratch();
    append_traces(color, arc_rim(polygon_arc(center, sides, rotation), radius));
    return true, "";
}

draw_poly_lines :: (center: Vector2, sides: s64, radius: float32, rotation: float32, thick: float32,
                    color: Color) -> bool, string {
    error := shape_error("draw_poly_lines", center.x, center.y, radius, rotation, thick);
    if !error error = segments_error(sides);
    if error return false, error;
    scratch();
    arc := polygon_arc(center, sides, rotation);
    other_radius := max(radius - corner_reach(arc, thick), 0.0);
    edge := ifx thick < 0 then max(radius, 0) else radius;
    outer, inner := arc_rim(arc, edge), arc_rim(arc, other_radius);
    if thick < 0 outer, inner = inner, outer;
    append_band(outer, inner, color, .[BOTTOM_LEFT, TOP_RIGHT, BOTTOM_RIGHT, TOP_LEFT]);
    return true, "";
}

draw_circle_gradient :: (center: Vector2, radius: float32, inner: Color, outer: Color) -> bool, string {
    error := shape_error("draw_circle_gradient", center.x, center.y, radius);
    if error return false, error;
    if radius == 0 return true, "";
    scratch();
    without_shapes_texture();
    size := Math.abs(radius);
    arc := Arc.{center = center, step = 360.0 / CIRCLE_SEGMENTS, segments = CIRCLE_SEGMENTS, closed = true};
    keeps_corners := shader_is_active() || stereo_is_active();
    rim := arc_rim(arc, ifx keeps_corners then size else corner_reach(arc, size));
    middle, shown := to_screen(center), to_screen_length(size);
    vertex: backend.Vertex;
    if !keeps_corners vertex = .{texel = .[frame.width, frame.height], bounds = .[middle.x, middle.y, shown, 0]};
    for 1..rim.count-1 append_colored(.[center, rim[it - 1], rim[it], rim[it]], .[inner, outer, outer, outer], vertex);
    return true, "";
}

draw_circle_sector :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32, segments: s64,
                       color: Color) -> bool, string {
    error := shape_error("draw_circle_sector", center.x, center.y, radius, start_angle, end_angle);
    if !error error = segments_error(segments);
    if error return false, error;
    if radius <= 0 || start_angle == end_angle return true, "";
    scratch();
    append_fan(center, arc_rim(arc_between(center, start_angle, end_angle, segments, radius), radius), color);
    return true, "";
}

draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32,
                             segments: s64, color: Color) -> bool, string {
    error := shape_error("draw_circle_sector_lines", center.x, center.y, radius, start_angle, end_angle);
    if !error error = segments_error(segments);
    if error return false, error;
    if radius <= 0 || start_angle == end_angle return true, "";
    scratch();
    append_thin_arc(arc_between(center, start_angle, end_angle, segments, radius), 0, radius, color);
    return true, "";
}

draw_circle_sector_lines :: (center: Vector2, radius: float32, start_angle: float32, end_angle: float32,
                             segments: s64, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_circle_sector_lines", center.x, center.y, radius, start_angle, end_angle, thick);
    if !error error = segments_error(segments);
    if error return false, error;
    if radius <= 0 || start_angle == end_angle return true, "";
    scratch();
    arc := arc_between(center, start_angle, end_angle, segments, radius);
    if thick < 0 append_outward_outline(arc, 0, radius, thick, color);
    else append_inward_outline(arc, 0, 0, radius, thick, color);
    return true, "";
}

draw_ring :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32, end_angle: float32,
              segments: s64, color: Color) -> bool, string {
    error := shape_error("draw_ring", center.x, center.y, inner_radius, outer_radius, start_angle, end_angle);
    if !error error = segments_error(segments);
    if error return false, error;
    inner, outer := min(inner_radius, outer_radius), max(inner_radius, outer_radius);
    if outer <= 0 || start_angle == end_angle return true, "";
    scratch();
    append_ring_piece(arc_between(center, start_angle, end_angle, segments, outer), max(inner, 0), outer, color);
    return true, "";
}

draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32,
                    end_angle: float32, segments: s64, color: Color) -> bool, string {
    error := shape_error("draw_ring_lines", center.x, center.y, inner_radius, outer_radius, start_angle, end_angle);
    if !error error = segments_error(segments);
    if error return false, error;
    inner, outer := min(inner_radius, outer_radius), max(inner_radius, outer_radius);
    if outer <= 0 || start_angle == end_angle return true, "";
    scratch();
    append_thin_arc(arc_between(center, start_angle, end_angle, segments, outer), max(inner, 0), outer, color);
    return true, "";
}

draw_ring_lines :: (center: Vector2, inner_radius: float32, outer_radius: float32, start_angle: float32,
                    end_angle: float32, segments: s64, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_ring_lines", center.x, center.y, inner_radius, outer_radius, start_angle, end_angle,
                         thick);
    if !error error = segments_error(segments);
    if error return false, error;
    inner, outer := max(min(inner_radius, outer_radius), 0), max(inner_radius, outer_radius);
    if outer <= 0 || start_angle == end_angle return true, "";
    scratch();
    arc := arc_between(center, start_angle, end_angle, segments, outer);
    if thick < 0 append_outward_outline(arc, inner, outer, thick, color);
    else append_inward_outline(arc, inner, inner + corner_reach(arc, thick), outer, thick, color);
    return true, "";
}

draw_ellipse :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32, color: Color) -> bool, string {
    ok, error := draw_ellipse(.{xx center_x, xx center_y}, radius_h, radius_v, color);
    return ok, error;
}

draw_ellipse :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string {
    error := shape_error("draw_ellipse", center.x, center.y, radius_h, radius_v);
    if error return false, error;
    if (radius_h > 0) != (radius_v > 0) return true, "";
    scratch();
    without_shapes_texture();
    append_fan(center, ellipse_rim(center, radius_h, radius_v), color);
    return true, "";
}

draw_ellipse_lines :: (center_x: int, center_y: int, radius_h: float32, radius_v: float32,
                       color: Color) -> bool, string {
    ok, error := draw_ellipse_lines(.{xx center_x, xx center_y}, radius_h, radius_v, color);
    return ok, error;
}

draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, color: Color) -> bool, string {
    error := shape_error("draw_ellipse_lines", center.x, center.y, radius_h, radius_v);
    if error return false, error;
    scratch();
    append_traces(color, ellipse_rim(center, radius_h, radius_v));
    return true, "";
}

draw_ellipse_lines :: (center: Vector2, radius_h: float32, radius_v: float32, thick: float32,
                       color: Color) -> bool, string {
    error := shape_error("draw_ellipse_lines", center.x, center.y, radius_h, radius_v, thick);
    if error return false, error;
    if thick >= min(radius_h, radius_v) {
        ok:, error = draw_ellipse(center, radius_h, radius_v, color);
        return ok, error;
    }
    other_h, other_v := radius_h - thick, radius_v - thick;
    if other_h <= 0 || other_v <= 0 return true, "";
    scratch();
    inner := ellipse_rim(center, max(radius_h, 0), max(radius_v, 0));
    outer := ellipse_rim(center, other_h, other_v);
    if thick > 0 inner, outer = outer, inner;
    append_band(inner, outer, color, WHOLE_PICTURE);
    return true, "";
}

draw_spline_linear :: (points: [] Vector2, thick: float32, color: Color) -> bool, string {
    error := points_error("draw_spline_linear", points, 2);
    if !error error = shape_error("draw_spline_linear", thick);
    if error return false, error;
    scratch();
    append_stroke_parts(distinct(points), 1, SHARP_TURN, thick, color, mitered = true);
    return true, "";
}

draw_spline_basis :: (points: [] Vector2, thick: float32, color: Color) -> bool, string {
    error := points_error("draw_spline_basis", points, 4);
    if !error error = shape_error("draw_spline_basis", thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.BASIS, points), thick, color, capped = true);
    return true, "";
}

draw_spline_catmull_rom :: (points: [] Vector2, thick: float32, color: Color) -> bool, string {
    error := points_error("draw_spline_catmull_rom", points, 4);
    if !error error = shape_error("draw_spline_catmull_rom", thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.CATMULL_ROM, points), thick, color, capped = true);
    return true, "";
}

draw_spline_bezier_quadratic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string {
    error := points_error("draw_spline_bezier_quadratic", points, 3);
    if !error error = shape_error("draw_spline_bezier_quadratic", thick);
    if error return false, error;
    scratch();
    append_bezier(.BEZIER_QUADRATIC, points, thick, color);
    return true, "";
}

draw_spline_bezier_cubic :: (points: [] Vector2, thick: float32, color: Color) -> bool, string {
    error := points_error("draw_spline_bezier_cubic", points, 4);
    if !error error = shape_error("draw_spline_bezier_cubic", thick);
    if error return false, error;
    scratch();
    append_bezier(.BEZIER_CUBIC, points, thick, color);
    return true, "";
}

draw_spline_segment_linear :: (p1: Vector2, p2: Vector2, thick: float32, color: Color) -> bool, string {
    error := shape_error("draw_spline_segment_linear", p1.x, p1.y, p2.x, p2.y, thick);
    if error return false, error;
    scratch();
    append_stroke(.[p1, p2], thick, color);
    return true, "";
}

draw_spline_segment_basis :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32,
                              color: Color) -> bool, string {
    error := shape_error("draw_spline_segment_basis", p1.x, p1.y, p2.x, p2.y, p3.x, p3.y, p4.x, p4.y, thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.BASIS, .[p1, p2, p3, p4]), thick, color);
    return true, "";
}

draw_spline_segment_catmull_rom :: (p1: Vector2, p2: Vector2, p3: Vector2, p4: Vector2, thick: float32,
                                    color: Color) -> bool, string {
    error := shape_error("draw_spline_segment_catmull_rom", p1.x, p1.y, p2.x, p2.y, p3.x, p3.y, p4.x, p4.y, thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.CATMULL_ROM, .[p1, p2, p3, p4]), thick, color);
    return true, "";
}

draw_spline_segment_bezier_quadratic :: (p1: Vector2, c2: Vector2, p3: Vector2, thick: float32,
                                         color: Color) -> bool, string {
    error := shape_error("draw_spline_segment_bezier_quadratic", p1.x, p1.y, c2.x, c2.y, p3.x, p3.y, thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.BEZIER_QUADRATIC, .[p1, c2, p3]), thick, color);
    return true, "";
}

draw_spline_segment_bezier_cubic :: (p1: Vector2, c2: Vector2, c3: Vector2, p4: Vector2, thick: float32,
                                     color: Color) -> bool, string {
    error := shape_error("draw_spline_segment_bezier_cubic", p1.x, p1.y, c2.x, c2.y, c3.x, c3.y, p4.x, p4.y, thick);
    if error return false, error;
    scratch();
    append_stroke(curve_path(.BEZIER_CUBIC, .[p1, c2, c3, p4]), thick, color);
    return true, "";
}

#scope_file

#import "Basic";
#import "Sort";
#import "mrknlib/angles";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

MOST_SEGMENTS :: 65536;
CIRCLE_SEGMENTS :: 36;
CURVE_STEPS :: 24;
MOST_MOVED_DASHES :: 100000;
CAP_STEPS :: 18;
SMOOTH_JOINT :: 0.98;
SHARP_TURN :: -0.98;
SMOOTH_ERROR :: 0.5;
CORNER_COSINE :: 0.72;

TOP_LEFT :: Vector2.{0, 0};
BOTTOM_LEFT :: Vector2.{0, 1};
BOTTOM_RIGHT :: Vector2.{1, 1};
TOP_RIGHT :: Vector2.{1, 0};
OUTER_EDGE_AT_BOTTOM :: Vector2.[BOTTOM_LEFT, BOTTOM_RIGHT, TOP_RIGHT, TOP_LEFT];

Arc :: struct {
    center: Vector2;
    start, step: float64;
    segments: s64;
    closed: bool;
}

Limit :: struct {
    center, normal: [2] float64;
    depth: float64;
}

Bar :: struct {
    side: Limit;
    starts_shape, around_hole, crosses_rim: bool;
    corner, line_end: Vector2;
    last_segment: s64;
    picture: [4] Vector2;
}

Curve :: enum { BASIS; CATMULL_ROM; BEZIER_QUADRATIC; BEZIER_CUBIC; }

Pixel_Run :: struct {
    top, bottom, left, right: s32;
}

scratch :: () #expand {
    mark := get_temporary_storage_mark();
    `defer set_temporary_storage_mark(mark);
}

shape_error :: ($operation: string, numbers: ..float32) -> string {
    error := draw_2d_scope_error(operation);
    if error return error;
    for numbers if !Math.is_finite(it) return "The positions, sizes, angles and widths of a shape must be finite.";
    return "";
}

points_error :: ($operation: string, points: [] Vector2, $least: s64) -> string {
    error := draw_2d_scope_error(operation);
    if error return error;
    if points.count < least return #run tprint("%() needs at least % points.", operation, least);
    for points if !finite_point(it) return "The points of a shape must be finite.";
    return "";
}

segments_error :: (segments: s64) -> string {
    if segments > MOST_SEGMENTS return #run tprint("A shape can have at most % segments or sides.", MOST_SEGMENTS);
    return "";
}

append_colored :: (corners: [4] Vector2, colors: [4] Color, vertex: backend.Vertex = .{}, picture := WHOLE_PICTURE) {
    placed: [4] Vector2;
    vertices := backend.Vertex.[vertex, vertex, vertex, vertex];
    for corners placed[it_index] = to_screen(it);
    for colors vertices[it_index].color = color_bytes(it);
    append_shape(placed, vertices, picture);
}

append_piece :: (corners: [4] Vector2, color: Color, picture: [4] Vector2) {
    append_colored(corners, .[color, color, color, color], picture = picture);
}

append_triangle :: (a: Vector2, b: Vector2, c: Vector2, color: Color) {
    append_piece(.[a, b, c, c], color, WHOLE_PICTURE);
}

append_fan :: (center: Vector2, rim: [] Vector2, color: Color) {
    index := 0;
    while index + 1 < rim.count {
        last := min(index + 2, rim.count - 1);
        append_piece(.[center, rim[index], rim[index + 1], rim[last]], color, WHOLE_PICTURE);
        index += 2;
    }
}

append_fan :: (center: Vector2, rim: [] Vector2, color: Color, picture: [3] Vector2) {
    if !shapes_are_textured() {
        append_fan(center, rim, color);
        return;
    }
    for 1..rim.count-1 {
        append_piece(.[center, rim[it - 1], rim[it], rim[it]], color, .[picture[0], picture[1], picture[2], picture[2]]);
    }
}

append_band :: (edge: [] Vector2, other: [] Vector2, color: Color, picture: [4] Vector2) {
    for 1..edge.count-1 append_piece(.[edge[it - 1], edge[it], other[it], other[it - 1]], color, picture);
}

append_ring_piece :: (arc: Arc, inner: float64, outer: float64, color: Color) {
    if inner > 0 append_band(arc_rim(arc, outer), arc_rim(arc, inner), color, OUTER_EDGE_AT_BOTTOM);
    else append_fan(arc.center, arc_rim(arc, outer), color);
}

append_thin_rectangle :: (rec: Rectangle, color: Color) {
    if stereo_is_active() {
        scratch();
        append_traces(color, rounded_rim(rec, 0.5, 0, 0));
        return;
    }
    without_shapes_texture();
    pixel := 1 / to_screen_length(1);
    if !Math.is_finite(pixel) return;
    drawn := rec;
    if rec.width <= 0 {
        drawn.x += rec.width - pixel;
        drawn.width = 2 * pixel - rec.width;
    }
    if rec.height <= 0 {
        drawn.y += rec.height - pixel;
        drawn.height = 2 * pixel - rec.height;
    }
    append_rectangle_lines(drawn, pixel, color);
}

append_thin_arc :: (arc: Arc, inner: float64, outer: float64, color: Color) {
    path, hole := point_list(), point_list();
    array_add(*path, ..arc_rim(arc, outer));
    if arc.closed && inner > 0 array_add(*hole, ..arc_rim(arc, inner));
    if !arc.closed {
        if inner > 0 for < arc_rim(arc, inner) array_add(*path, it);
        else array_add(*path, arc.center);
        array_add(*path, path[0]);
    }
    append_traces(color, hole, path);
}

append_inward_outline :: (arc: Arc, inner: float64, wall: float64, outer: float64, thick: float32, color: Color) {
    roof := outer - corner_reach(arc, thick);
    start_side, end_side := side_limits(arc, thick);
    roof_rim := arc_rim(arc, max(roof, 0));
    if roof <= wall || first_half_within(start_side, roof_rim) {
        append_ring_piece(arc, inner, outer, color);
        return;
    }
    inner_rim, wall_rim, outer_rim := arc_rim(arc, inner), arc_rim(arc, wall), arc_rim(arc, outer);
    has_hole := wall > 0;
    start_bar := Bar.{side = start_side, starts_shape = true, around_hole = has_hole};
    end_bar := Bar.{side = end_side, around_hole = has_hole};
    if !has_hole && shapes_are_textured() {
        measure(*start_bar, arc.center, roof_rim);
        measure(*end_bar, arc.center, reversed(roof_rim));
    }
    for 0..arc.segments-1 {
        near := Vector2.[wall_rim[it], roof_rim[it]];
        far := Vector2.[wall_rim[it + 1], roof_rim[it + 1]];
        at_start := it * arc.step < 90 && within(start_side, near[0]);
        at_end := (arc.segments - it - 1) * arc.step < 90 && within(end_side, far[0]);
        middle := Vector2.[between(near[0], far[0], 0.5), between(near[1], far[1], 0.5)];
        beyond_middle := 2 * it + 1 - arc.segments;
        floor, ceiling := point_list(), point_list();
        array_add(*floor, near[0]);
        array_add(*ceiling, near[1]);
        beyond: [4] Vector2;
        if start_bar.crosses_rim beyond = picture_beyond(start_bar, end_bar, roof_rim, it);
        if beyond_middle <= 0 {
            stop := ifx beyond_middle then far else middle;
            if at_start || !has_hole append_side_piece(start_bar, near, stop, beyond, *floor, *ceiling, color);
            array_add(*floor, stop[0]);
            array_add(*ceiling, stop[1]);
        }
        if beyond_middle >= 0 {
            begin := ifx beyond_middle then near else middle;
            if at_end || !has_hole append_side_piece(end_bar, begin, far, beyond, *floor, *ceiling, color);
            array_add(*floor, far[0]);
            array_add(*ceiling, far[1]);
        }
        if wall > inner {
            append_facing(inner_rim[it + 1], inner_rim[it], reversed(floor), color,
                          .[wall_rim[it], inner_rim[it], inner_rim[it + 1], wall_rim[it + 1]]);
        }
        append_facing(outer_rim[it], outer_rim[it + 1], ceiling, color,
                      .[outer_rim[it], roof_rim[it], roof_rim[it + 1], outer_rim[it + 1]]);
    }
}

first_half_within :: (side: Limit, rim: [] Vector2) -> bool {
    for 0..(rim.count - 1) / 2 if !within(side, rim[it]) return false;
    return within(side, middle_of(rim));
}

middle_of :: (rim: [] Vector2) -> Vector2 {
    return between(rim[(rim.count - 1) / 2], rim[rim.count / 2], 0.5);
}

append_side_piece :: (bar: Bar, near: [2] Vector2, far: [2] Vector2, beyond: [4] Vector2, floor: *[..] Vector2,
                      ceiling: *[..] Vector2, color: Color) {
    side := bar.side;
    corners := clipped(.[near[0], near[1], far[1], far[0]], side);
    if bar.around_hole       append_polygon(corners, color, ring_bar_picture(bar, near, far));
    else if !bar.crosses_rim append_polygon(corners, color, bar.picture);
    else for 2..corners.count-1 {
        piece := Vector2.[corners[0], corners[it - 1], corners[it]];
        past_line := winding(corners[0], bar.line_end, between(piece[1], piece[2], 0.5));
        same_side := past_line * winding(corners[0], bar.line_end, bar.corner) > 0;
        append_polygon(piece, color, ifx same_side then bar.picture else beyond);
    }
    if within(side, near[0]) != within(side, far[0]) array_add(floor, crossing(side, near[0], far[0]));
    if within(side, near[1]) != within(side, far[1]) array_add(ceiling, crossing(side, near[1], far[1]));
}

measure :: (bar: *Bar, center: Vector2, rim: [] Vector2) {
    middle := middle_of(rim);
    crossings: [2] Vector2;
    count := 0;
    for 1..rim.count-1 {
        if count == 2 || within(bar.side, rim[it - 1]) == within(bar.side, rim[it]) continue;
        crossings[count] = crossing(bar.side, rim[it - 1], rim[it]);
        count += 1;
        bar.last_segment = it - 1;
    }
    bar.crosses_rim = within(bar.side, middle);
    bar.corner = crossings[0];
    bar.line_end = ifx bar.crosses_rim then crossings[1] else crossing(bar.side, center, middle);
    bar.picture = .[center, rim[0], bar.corner, bar.line_end];
    if bar.starts_shape bar.picture = .[center, bar.line_end, bar.corner, rim[0]];
}

picture_beyond :: (start_bar: Bar, end_bar: Bar, rim: [] Vector2, segment: s64) -> [4] Vector2 {
    center := start_bar.picture[0];
    from, to := rim[segment], rim[segment + 1];
    first, last := start_bar.last_segment, rim.count - 2 - end_bar.last_segment;
    if segment == first from = start_bar.line_end;
    if segment == last  to = end_bar.line_end;
    second_of_pair := segment > first && segment < last && (segment - first) % 2 == 0;
    if second_of_pair return .[center, to, from, from];
    return .[center, center, to, from];
}

ring_bar_picture :: (bar: Bar, near: [2] Vector2, far: [2] Vector2) -> [4] Vector2 {
    side := bar.side;
    low, high, low_end, high_end := near[0], near[1], far[0], far[1];
    if !bar.starts_shape low, high, low_end, high_end = far[0], far[1], near[0], near[1];
    if within(side, high_end) {
        if bar.starts_shape return .[low, low_end, high_end, high];
        return .[low, high, high_end, low_end];
    }
    if within(side, high)         high_end = crossing(side, high, high_end);
    else if within(side, low_end) high_end = crossing(side, low_end, high_end);
    if !within(side, low_end)     low_end = crossing(side, low, low_end);
    if !within(side, high)        high = crossing(side, low, high);
    if bar.starts_shape return .[high, low, low_end, high_end];
    return .[high, high_end, low_end, low];
}

append_facing :: (from: Vector2, to: Vector2, edge: [] Vector2, color: Color, picture: [4] Vector2) {
    outline := point_list();
    array_add(*outline, from, to);
    for < edge array_add(*outline, it);
    append_polygon(outline, color, picture);
}

append_outward_outline :: (arc: Arc, inner: float64, outer: float64, thick: float32, color: Color) {
    reach := -corner_reach(arc, thick);
    lowest, highest := max(inner - reach, 0.0), outer + reach;
    append_band(arc_rim(arc, highest), arc_rim(arc, outer), color, OUTER_EDGE_AT_BOTTOM);
    if inner > 0 append_ring_piece(arc, lowest, inner, color);
    if arc.closed return;

    width := cast(float64) -thick;
    gap_cosine, gap_sine := turn(180 - arc.step * arc.segments / 2);
    step_cosine, step_sine := turn(arc.step / 2);
    tip := highest + width * step_sine / step_cosine;
    back := ifx inner > 0 then tip - (highest - lowest) else min(width * gap_cosine / gap_sine, 0.0);
    start_side, end_side := side_limits(arc, 0);
    for side: Limit.[start_side, end_side] {
        across := side.normal;
        along := ifx it_index == 0 then float64.[across[1], -across[0]] else float64.[-across[1], across[0]];
        place :: (distance: float64, away: float64) -> Vector2 #expand {
            return .{cast(float32) (side.center[0] + along[0] * distance - across[0] * away),
                     cast(float32) (side.center[1] + along[1] * distance - across[1] * away)};
        }
        half_gap := Limit.{center = side.center, normal = .[
            -gap_sine * along[0] - gap_cosine * across[0], -gap_sine * along[1] - gap_cosine * across[1]
        ]};
        low, high, high_end, low_end := place(lowest, 0), place(highest, 0), place(tip, width), place(back, width);
        corners := clipped(.[low_end, low, place(inner, 0), place(outer, 0), high, high_end], half_gap);
        if !within(half_gap, low_end) {
            low_end = crossing(half_gap, ifx within(half_gap, high_end) then high_end else low, low_end);
        }
        if !within(half_gap, high_end) high_end = crossing(half_gap, high, high_end);
        picture := Vector2.[low, high, high_end, low_end];
        if it_index picture = .[low, low_end, high_end, high];
        append_polygon(starting_at(high_end, corners), color, picture);
    }
}

append_stroke :: (points: [] Vector2, thick: float32, color: Color, mitered := false, capped := false) {
    path := distinct(points);
    if path.count < 2 || thick <= 0 return;
    if !capped || !shapes_are_textured() {
        append_ribbon(path, thick, color, mitered, capped);
        return;
    }
    append_circle(path[0], thick / 2, color);
    append_ribbon(path, thick, color);
    append_circle(path[path.count - 1], thick / 2, color);
}

append_circle :: (center: Vector2, radius: float32, color: Color) {
    arc := Arc.{center = center, step = 360.0 / CIRCLE_SEGMENTS, segments = CIRCLE_SEGMENTS, closed = true};
    append_fan(center, arc_rim(arc, radius), color);
}

append_ribbon :: (path: [] Vector2, thick: float32, color: Color, mitered := false, capped := false) {
    without_shapes_texture();
    edges := stroke_edges(path, thick, mitered);
    for 1..path.count-1 {
        a, b, c, d := edges[2 * it - 2], edges[2 * it - 1], edges[2 * it], edges[2 * it + 1];
        first := winding(a, b, c) <= 0;
        second := winding(b, c, d) >= 0;
        if first && second append_colored(.[b, a, c, d], .[color, color, color, color]);
        else if first      append_triangle(a, b, c, color);
        else if second     append_triangle(b, c, d, color);
    }
    if !capped return;
    append_cap(path[0], edges[1], edges[0], color);
    append_cap(path[path.count - 1], edges[edges.count - 2], edges[edges.count - 1], color);
}

append_cap :: (center: Vector2, from: Vector2, to: Vector2, color: Color) {
    rim: [CAP_STEPS] Vector2;
    for * rim {
        cosine, sine := turn(180.0 * (it_index + 1) / CAP_STEPS);
        across, down := cast(float64) from.x - center.x, cast(float64) from.y - center.y;
        it.* = .{cast(float32) (center.x + across * cosine - down * sine),
                 cast(float32) (center.y + across * sine + down * cosine)};
    }
    rim[CAP_STEPS - 1] = to;
    append_fan(from, rim, color);
}

append_bezier :: (curve: Curve, points: [] Vector2, thick: float32, color: Color) {
    append_stroke_parts(curve_path(curve, points), CURVE_STEPS, SMOOTH_JOINT, thick, color);
}

append_stroke_parts :: (path: [] Vector2, joint_distance: s64, cosine: float64, thick: float32, color: Color,
                        mitered := false) {
    start := 0;
    joint := joint_distance;
    while joint < path.count - 1 {
        before, after := path[joint] - path[joint - 1], path[joint + 1] - path[joint];
        if turns_more(before, after, cosine) {
            append_stroke(array_view(path, start, joint - start + 1), thick, color, mitered);
            start = joint;
        }
        joint += joint_distance;
    }
    append_stroke(array_view(path, start), thick, color, mitered);
}

append_rectangle_lines :: (rec: Rectangle, thick: float32, color: Color) {
    if rec.width < 0 || rec.height < 0 return;
    scratch();
    width := min(thick, min(rec.width, rec.height) / 2);
    append_rectangle_band(rec, min(width, 0), max(width, 0), color);
}

append_rectangle_band :: (rec: Rectangle, outer_inset: float64, inner_inset: float64, color: Color) {
    outer, inner := rounded_rim(rec, outer_inset, 0, 0), rounded_rim(rec, inner_inset, 0, 0);
    if !shapes_are_textured() {
        append_band(outer, inner, color, WHOLE_PICTURE);
        return;
    }
    left, right, top, bottom := outer[0].x, outer[1].x, inner[0].y, inner[2].y;
    append_polygon(.[outer[0], .{left, top}, inner[0], inner[1], .{right, top}, outer[1]], color,
                   .[.{left, top}, outer[0], outer[1], .{right, top}]);
    append_polygon(.[outer[3], .{left, bottom}, inner[3], inner[2], .{right, bottom}, outer[2]], color,
                   .[outer[3], .{left, bottom}, .{right, bottom}, outer[2]]);
    append_piece(.[.{left, top}, .{left, bottom}, inner[3], inner[0]], color, WHOLE_PICTURE);
    append_piece(.[inner[1], inner[2], .{right, bottom}, .{right, top}], color, WHOLE_PICTURE);
}

append_rounded :: (rec: Rectangle, radius: float64, segments: s64, color: Color) {
    count := corner_segments(segments, radius);
    rim, centers := rounded_rim(rec, radius, radius, count), rounded_rim(rec, radius, 0, 0);
    for corner: 0..3 {
        append_fan(centers[corner], array_view(rim, corner * (count + 1), count + 1), color);
        side, next := corner * (count + 1) + count, corner + 1;
        append_piece(.[rim[side], centers[corner], centers[next], rim[side + 1]], color, SIDES_IN_PICTURE[corner]);
    }
    append_piece(.[centers[0], centers[3], centers[2], centers[1]], color, WHOLE_PICTURE);
}

append_rounded_band :: (outer: [] Vector2, inner: [] Vector2, segments: s64, color: Color) {
    for 1..outer.count-1 {
        corner, step := (it - 1) / (segments + 1), (it - 1) % (segments + 1);
        if step < segments {
            append_piece(.[inner[it - 1], inner[it], outer[it], outer[it - 1]], color,
                         .[TOP_LEFT, TOP_RIGHT, BOTTOM_RIGHT, BOTTOM_LEFT]);
        } else {
            append_piece(.[outer[it - 1], inner[it - 1], inner[it], outer[it]], color, SIDES_IN_OUTLINE[corner]);
        }
    }
}

SIDES_IN_PICTURE :: [4] Vector2.[
    WHOLE_PICTURE, WHOLE_PICTURE,
    .[BOTTOM_RIGHT, TOP_RIGHT, TOP_LEFT, BOTTOM_LEFT], .[BOTTOM_LEFT, BOTTOM_RIGHT, TOP_RIGHT, TOP_LEFT]
];
SIDES_IN_OUTLINE :: [4] Vector2.[
    WHOLE_PICTURE, WHOLE_PICTURE,
    .[BOTTOM_RIGHT, TOP_RIGHT, TOP_LEFT, BOTTOM_LEFT], .[BOTTOM_RIGHT, TOP_RIGHT, TOP_LEFT, BOTTOM_LEFT]
];

append_polygon :: (corners: [] Vector2, color: Color, picture: [4] Vector2) {
    if corners.count < 3 return;
    if !shapes_are_textured() {
        append_fan(corners[0], array_view(corners, 1), color);
        return;
    }
    for 2..corners.count-1 {
        piece := Vector2.[corners[0], corners[it - 1], corners[it], corners[it]];
        texels: [4] Vector2;
        for piece texels[it_index] = texel_at(it, picture);
        append_piece(piece, color, texels);
    }
}

texel_at :: (point: Vector2, picture: [4] Vector2) -> Vector2 {
    bottom_left, top_left, top_right, bottom_right := picture[0], picture[1], picture[2], picture[3];
    upper := winding(bottom_left, top_right, top_left);
    lower := winding(bottom_left, top_right, bottom_right);
    beside := winding(bottom_left, top_right, point);
    if lower != 0 && (upper == 0 || beside * lower > 0) {
        up := winding(bottom_left, point, bottom_right) / lower;
        return .{xx (up + beside / lower), xx (1 - up)};
    }
    if upper == 0 return BOTTOM_LEFT;
    across := winding(bottom_left, point, top_left) / upper;
    return .{xx across, xx (1 - across - beside / upper)};
}

whole :: (value: float32) -> float32 {
    return ifx value < 0 then Math.ceil(value) else Math.floor(value);
}

inscribed_circle :: (v1: Vector2, v2: Vector2, v3: Vector2) -> center: [2] float64, radius: float64 {
    a, b, c := distance(v2, v3), distance(v3, v1), distance(v1, v2);
    around := a + b + c;
    half := around / 2;
    center := float64.[(a * v1.x + b * v2.x + c * v3.x) / around, (a * v1.y + b * v2.y + c * v3.y) / around];
    return center, Math.sqrt((half - a) * (half - b) * (half - c) / half);
}

corner_radius :: (rec: Rectangle, roundness: float32) -> float64 {
    return cast(float64) min(rec.width, rec.height) * clamp(roundness, 0, 1) / 2;
}

corner_segments :: (segments: s64, radius: float64) -> s64 {
    if segments >= 1 return segments;
    smooth := smooth_segments(radius, 90);
    return ifx smooth > 0 then smooth else 4;
}

smooth_segments :: (radius: float64, sweep: float64) -> s64 {
    shown := cast(float64) to_screen_length(cast(float32) radius);
    if shown <= SMOOTH_ERROR return 0;
    flat := 1 - SMOOTH_ERROR / shown;
    step := Math.acos(2 * flat * flat - 1) * 180 / Math.PI64;
    return cast(s64) min(Math.ceil(sweep / step), cast(float64) MOST_SEGMENTS);
}

rounded_rim :: (rec: Rectangle, inset: float64, radius: float64, segments: s64) -> [] Vector2 {
    left, top := rec.x + inset, rec.y + inset;
    right, bottom := cast(float64) rec.x + rec.width - inset, cast(float64) rec.y + rec.height - inset;
    centers := [2] float64.[.[left, top], .[right, top], .[right, bottom], .[left, bottom]];
    rim := NewArray(4 * (segments + 1) + 1, Vector2, allocator = temp);
    count := 0;
    for corner: 0..3 for step: 0..segments {
        angle := 180.0 + 90 * corner + (ifx segments then 90.0 * step / segments else 0);
        rim[count] = rim_point(centers[corner], angle, radius, radius);
        count += 1;
    }
    rim[count] = rim[0];
    return rim;
}

arc_between :: (center: Vector2, start_angle: float32, end_angle: float32, segments: s64, radius: float32) -> Arc {
    start, end := cast(float64) min(start_angle, end_angle), cast(float64) max(start_angle, end_angle);
    sweep := min(end - start, 360.0);
    least := cast(s64) Math.ceil(sweep / 90);
    count := segments;
    if count < least count = max(least, smooth_segments(radius, sweep));
    return .{center = center, start = start, step = sweep / count, segments = count, closed = sweep == 360};
}

polygon_arc :: (center: Vector2, sides: s64, rotation: float32) -> Arc {
    count := max(sides, 3);
    return .{center = center, start = rotation, step = 360.0 / count, segments = count, closed = true};
}

corner_reach :: (arc: Arc, thick: float32) -> float64 {
    cosine := turn(arc.step / 2);
    return thick / cosine;
}

arc_rim :: (arc: Arc, radius: float64) -> [] Vector2 {
    rim := NewArray(arc.segments + 1, Vector2, allocator = temp);
    for * rim it.* = rim_point(.[arc.center.x, arc.center.y], arc.start + arc.step * it_index, radius, radius);
    if arc.closed rim[arc.segments] = rim[0];
    return rim;
}

ellipse_rim :: (center: Vector2, radius_h: float64, radius_v: float64) -> [] Vector2 {
    rim := NewArray(CIRCLE_SEGMENTS + 1, Vector2, allocator = temp);
    for * rim it.* = rim_point(.[center.x, center.y], 360.0 * it_index / CIRCLE_SEGMENTS, radius_h, radius_v);
    return rim;
}

rim_point :: (center: [2] float64, degrees: float64, radius_h: float64, radius_v: float64) -> Vector2 {
    cosine, sine := turn(degrees);
    return .{cast(float32) (center[0] + cosine * radius_h), cast(float32) (center[1] + sine * radius_v)};
}

side_limits :: (arc: Arc, depth: float64) -> start: Limit, end: Limit {
    center := float64.[arc.center.x, arc.center.y];
    start_cosine, start_sine := turn(arc.start);
    end_cosine, end_sine := turn(arc.start + arc.step * arc.segments);
    return .{center, .[-start_sine, start_cosine], depth}, .{center, .[end_sine, -end_cosine], depth};
}

depth_of :: (limit: Limit, point: Vector2) -> float64 {
    return (point.x - limit.center[0]) * limit.normal[0] + (point.y - limit.center[1]) * limit.normal[1];
}

within :: (limit: Limit, point: Vector2) -> bool {
    return depth_of(limit, point) < limit.depth;
}

crossing :: (limit: Limit, a: Vector2, b: Vector2) -> Vector2 {
    inside, outside := a, b;
    if !within(limit, a) inside, outside = b, a;
    from, to := depth_of(limit, inside), depth_of(limit, outside);
    return between(inside, outside, (limit.depth - from) / (to - from));
}

clipped :: (corners: [] Vector2, limit: Limit) -> [] Vector2 {
    kept := point_list();
    for corners {
        next := corners[(it_index + 1) % corners.count];
        if within(limit, it) array_add(*kept, it);
        if within(limit, it) != within(limit, next) array_add(*kept, crossing(limit, it, next));
    }
    return kept;
}

starting_at :: (first: Vector2, corners: [] Vector2) -> [] Vector2 {
    start := 0;
    for corners if it.x == first.x && it.y == first.y start = it_index;
    ordered := point_list();
    for 0..corners.count-1 array_add(*ordered, corners[(start + it) % corners.count]);
    return ordered;
}

reversed :: (points: [] Vector2) -> [] Vector2 {
    backwards := point_list();
    for < points array_add(*backwards, it);
    return backwards;
}

curve_path :: (curve: Curve, points: [] Vector2) -> [] Vector2 {
    stride := ifx curve == .BEZIER_CUBIC then 3 else ifx curve == .BEZIER_QUADRATIC then 2 else 1;
    needed := ifx curve == .BEZIER_QUADRATIC then 3 else 4;
    path := point_list();
    first := 0;
    while first + needed <= points.count {
        control := array_view(points, first, needed);
        for step: ifx first then 1 else 0..CURVE_STEPS {
            array_add(*path, curve_point(curve, control, cast(float32) step / CURVE_STEPS));
        }
        first += stride;
    }
    return path;
}

curve_point :: (curve: Curve, points: [] Vector2, amount: float32) -> Vector2 {
    a, b, c := points[0], points[1], points[2];
    if curve == .BEZIER_QUADRATIC return get_spline_point_bezier_quadratic(a, b, c, amount);
    if curve == .BASIS            return get_spline_point_basis(a, b, c, points[3], amount);
    if curve == .CATMULL_ROM      return get_spline_point_catmull_rom(a, b, c, points[3], amount);
    return get_spline_point_bezier_cubic(a, b, c, points[3], amount);
}

stroke_edges :: (path: [] Vector2, thick: float32, mitered: bool) -> [] Vector2 {
    side_of :: (from: Vector2, to: Vector2) -> [2] float64 {
        length := distance(from, to);
        return .[(cast(float64) from.y - to.y) / length, (cast(float64) to.x - from.x) / length];
    }
    edges := NewArray(2 * path.count, Vector2, allocator = temp);
    before := side_of(path[0], path[1]);
    for path {
        if it_index before = side_of(path[it_index - 1], it);
        after := before;
        if mitered && it_index && it_index < path.count - 1 after = side_of(it, path[it_index + 1]);
        spread := 1 + before[0] * after[0] + before[1] * after[1];
        scale := ifx spread > 0 then thick / (2 * spread) else 0;
        x, y := (before[0] + after[0]) * scale, (before[1] + after[1]) * scale;
        edges[2 * it_index] = .{cast(float32) (it.x - x), cast(float32) (it.y - y)};
        edges[2 * it_index + 1] = .{cast(float32) (it.x + x), cast(float32) (it.y + y)};
    }
    return edges;
}

distinct :: (points: [] Vector2) -> [] Vector2 {
    kept := point_list();
    for points if !kept.count || it.x != kept[kept.count - 1].x || it.y != kept[kept.count - 1].y array_add(*kept, it);
    return kept;
}

winding :: (a: Vector2, b: Vector2, c: Vector2) -> float64 {
    x, y := cast(float64) b.x - a.x, cast(float64) b.y - a.y;
    return x * (cast(float64) c.y - a.y) - y * (cast(float64) c.x - a.x);
}

distance :: (a: Vector2, b: Vector2) -> float64 {
    x, y := cast(float64) b.x - a.x, cast(float64) b.y - a.y;
    return Math.sqrt(x * x + y * y);
}

between :: (start: Vector2, end: Vector2, amount: float64) -> Vector2 {
    return .{cast(float32) (start.x + (cast(float64) end.x - start.x) * amount),
             cast(float32) (start.y + (cast(float64) end.y - start.y) * amount)};
}

eased :: (amount: float64) -> float64 {
    if amount < 0.5 return 4 * amount * amount * amount;
    rest := 1 - amount;
    return 1 - 4 * rest * rest * rest;
}

visible_part :: (from: Vector2, to: Vector2) -> first: float64, last: float64 {
    first, last: float64 = 0, 1;
    start, end := float64.[from.x, from.y], float64.[to.x, to.y];
    for size: float64.[frame.width, frame.height] {
        length := end[it_index] - start[it_index];
        if length == 0 {
            if start[it_index] < -1 || start[it_index] > size + 1 return 0, 0;
            continue;
        }
        a, b := (-1 - start[it_index]) / length, (size + 1 - start[it_index]) / length;
        first = max(first, min(a, b));
        last = min(last, max(a, b));
    }
    if first >= last return 0, 0;
    return first, last;
}

point_list :: () -> [..] Vector2 {
    points: [..] Vector2;
    points.allocator = temp;
    return points;
}

append_traces :: (color: Color, paths: ..[] Vector2) {
    if places_change_later() || frame.four_samples {
        for path: paths for 1..path.count-1 append_thin_line(to_screen(path[it - 1]), to_screen(path[it]), color);
        return;
    }
    runs: [..] Pixel_Run;
    runs.allocator = temp;
    for paths if it.count trace(*runs, it);
    append_runs(runs, color);
}

trace :: (runs: *[..] Pixel_Run, points: [] Vector2) {
    first, previous: Vector2;
    for 1..points.count-1 {
        from, to := to_screen(points[it - 1]), to_screen(points[it]);
        direction := to - from;
        if !finite_point(direction) || (direction.x == 0 && direction.y == 0) continue;
        add_line(runs, from, to);
        if previous.x != 0 || previous.y != 0 add_joint(runs, previous, from, direction);
        if first.x == 0 && first.y == 0 first = direction;
        previous = direction;
    }
    end := points[points.count - 1];
    returned := end.x == points[0].x && end.y == points[0].y;
    if returned add_joint(runs, previous, to_screen(end), first);
}

add_joint :: (runs: *[..] Pixel_Run, before: Vector2, point: Vector2, after: Vector2) {
    across := point.x + TOWARDS_NEXT_PIXEL;
    down := point.y + TOWARDS_NEXT_PIXEL;
    from_center := Math.abs(across - Math.floor(across) - 0.5) + Math.abs(down - Math.floor(down) - 0.5);
    if from_center < 0.5 || turns_more(before, after, CORNER_COSINE) add_pixel(runs, point);
}

turns_more :: (before: Vector2, after: Vector2, cosine: float64) -> bool {
    along := cast(float64) before.x * after.x + cast(float64) before.y * after.y;
    before_length := cast(float64) before.x * before.x + cast(float64) before.y * before.y;
    after_length := cast(float64) after.x * after.x + cast(float64) after.y * after.y;
    return along < cosine * Math.sqrt(before_length) * Math.sqrt(after_length);
}

add_line :: (runs: *[..] Pixel_Run, from: Vector2, to: Vector2) {
    start := float64.[from.x, from.y];
    end := float64.[to.x, to.y];
    major := ifx Math.abs(end[1] - start[1]) > Math.abs(end[0] - start[0]) then 1 else 0;
    minor := 1 - major;
    if start[major] > end[major] start, end = end, start;
    slope := (end[minor] - start[minor]) / (end[major] - start[major]);
    limit := cast(float64) (ifx major == 0 then frame.width else frame.height);
    first := first_center(max(start[major], 0.0));
    for along: first..first_center(min(end[major], limit)) - 1 {
        point: [2] float64;
        point[major] = along + 0.5;
        point[minor] = start[minor] + (along + 0.5 - start[major]) * slope;
        add_pixel(runs, .{cast(float32) point[0], cast(float32) point[1]});
    }
}

add_pixel :: (runs: *[..] Pixel_Run, position: Vector2) {
    x := Math.floor(position.x + TOWARDS_NEXT_PIXEL);
    y := Math.floor(position.y + TOWARDS_NEXT_PIXEL);
    if !(x >= 0 && y >= 0 && x < frame.width && y < frame.height) return;
    left, top := cast(s32) x, cast(s32) y;
    array_add(runs, .{top = top, bottom = top + 1, left = left, right = left + 1});
}

first_center :: (edge: float64) -> s64 {
    return cast(s64) Math.ceil(edge - 0.5);
}

append_runs :: (runs: [] Pixel_Run, color: Color) {
    vertex := backend.Vertex.{color = color_bytes(color)};
    for merged_columns(merged_rows(runs)) append_box(xx it.left, xx it.top, xx it.right, xx it.bottom, vertex);
}

merged_rows :: (runs: [] Pixel_Run) -> [] Pixel_Run {
    quick_sort(runs, (a, b) => ifx a.top != b.top then a.top - b.top else a.left - b.left);
    count := 0;
    for runs {
        if count && runs[count - 1].top == it.top && runs[count - 1].right >= it.left {
            runs[count - 1].right = max(runs[count - 1].right, it.right);
            continue;
        }
        runs[count] = it;
        count += 1;
    }
    return array_view(runs, 0, count);
}

merged_columns :: (runs: [] Pixel_Run) -> [] Pixel_Run {
    quick_sort(runs, (a, b) => ifx a.left != b.left then a.left - b.left else
                               ifx a.right != b.right then a.right - b.right else a.top - b.top);
    count := 0;
    for runs {
        if count && runs[count - 1].left == it.left && runs[count - 1].right == it.right &&
           runs[count - 1].bottom == it.top {
            runs[count - 1].bottom = it.bottom;
            continue;
        }
        runs[count] = it;
        count += 1;
    }
    return array_view(runs, 0, count);
}
