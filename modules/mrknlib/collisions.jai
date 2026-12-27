Rectangle :: struct {
    x, y, width, height: float32;
}

point_in_rectangle :: (point: Vec2, rectangle: Rectangle) -> bool {
    if !is_finite(point) || !is_valid(rectangle) return false;
    right, bottom := far_edges(rectangle);
    return rectangle.x <= point.x && point.x < right && rectangle.y <= point.y && point.y < bottom;
}

rectangles_overlap :: (first: Rectangle, second: Rectangle) -> bool {
    if !is_valid(first) || !is_valid(second) return false;
    first_right, first_bottom := far_edges(first);
    second_right, second_bottom := far_edges(second);
    return first.x < second_right && second.x < first_right && first.y < second_bottom && second.y < first_bottom;
}

rectangle_intersection :: (first: Rectangle, second: Rectangle) -> Rectangle, bool {
    if !is_valid(first) || !is_valid(second) return .{}, false;
    first_right, first_bottom := far_edges(first);
    second_right, second_bottom := far_edges(second);
    left := max(first.x, second.x);
    top := max(first.y, second.y);
    right := min(first_right, second_right);
    bottom := min(first_bottom, second_bottom);
    if left >= right || top >= bottom return .{}, false;
    return .{left, top, finite_size(right - left), finite_size(bottom - top)}, true;
}

point_in_circle :: (point: Vec2, center: Vec2, radius: float32) -> bool {
    if !is_finite(point) || !is_valid_circle(center, radius) return false;
    return within_reach(rounded_offset(center, point), radius);
}

circles_overlap :: (first_center: Vec2, first_radius: float32, second_center: Vec2, second_radius: float32) -> bool {
    if !is_valid_circle(first_center, first_radius) || !is_valid_circle(second_center, second_radius) return false;
    return within_reach(rounded_offset(first_center, second_center), rounded(cast(float64) first_radius + second_radius));
}

circle_overlaps_rectangle :: (center: Vec2, radius: float32, rectangle: Rectangle) -> bool {
    if !is_valid_circle(center, radius) || !is_valid(rectangle) return false;
    right, bottom := far_edges(rectangle);
    return within_reach(.{gap(center.x, rectangle.x, right), gap(center.y, rectangle.y, bottom)}, radius);
}

circle_touches_segment :: (center: Vec2, radius: float32, start: Vec2, end: Vec2) -> bool {
    if !is_valid_circle(center, radius) || !is_finite(start) || !is_finite(end) return false;
    path := offset(start, end);
    if dot(offset(start, center), path) <= 0 return within_reach(rounded_offset(start, center), radius);
    if dot(offset(end, center), path) >= 0 return within_reach(rounded_offset(end, center), radius);
    distance := line_side(start, end, center) / Math.sqrt(dot(path, path));
    return within_reach(.{rounded(distance), 0}, radius);
}

point_near_segment :: (point: Vec2, start: Vec2, end: Vec2, threshold: float32) -> bool {
    if !is_finite(point) || !is_finite(start) || !is_finite(end) return false;
    if !Math.is_finite(threshold) || threshold < 0 return false;
    path := rounded_offset(start, end);
    to_point := rounded_offset(start, point);
    width := Math.abs(path.x);
    height := Math.abs(path.y);
    if width == 0 && height == 0 return dot(to_point, to_point) < cast(float64) threshold * threshold;
    if Math.abs(cross(path, to_point)) >= threshold * max(width, height) return false;
    if width >= height return is_between(point.x, start.x, end.x);
    return is_between(point.y, start.y, end.y);
}

point_in_triangle :: (point: Vec2, a: Vec2, b: Vec2, c: Vec2) -> bool {
    if !is_finite(point) || !is_finite(a) || !is_finite(b) || !is_finite(c) return false;
    to_a := offset(point, a);
    to_b := offset(point, b);
    to_c := offset(point, c);
    ab := cross(to_a, to_b);
    bc := cross(to_b, to_c);
    ca := cross(to_c, to_a);
    return (ab > 0 && bc > 0 && ca > 0) || (ab < 0 && bc < 0 && ca < 0);
}

point_in_polygon :: (point: Vec2, vertices: [] Vec2) -> bool {
    if vertices.count < 3 return false;
    inside := false;
    previous := vertices[vertices.count - 1];
    for vertex: vertices {
        if !is_finite(vertex) return false;
        if vertex.y > point.y && previous.y <= point.y && is_left_of(point, previous, vertex) inside = !inside;
        if previous.y > point.y && vertex.y <= point.y && is_left_of(point, vertex, previous) inside = !inside;
        previous = vertex;
    }
    return inside;
}

segment_intersection :: (first_start: Vec2, first_end: Vec2, second_start: Vec2, second_end: Vec2) -> Vec2, bool {
    if !is_finite(first_start) || !is_finite(first_end) return .{}, false;
    if !is_finite(second_start) || !is_finite(second_end) return .{}, false;
    low := max_components(min_components(first_start, first_end), min_components(second_start, second_end));
    high := min_components(max_components(first_start, first_end), max_components(second_start, second_end));
    if low.x > high.x || low.y > high.y return .{}, false;

    first_start_side := line_side(second_start, second_end, first_start);
    first_end_side := line_side(second_start, second_end, first_end);
    second_start_side := line_side(first_start, first_end, second_start);
    second_end_side := line_side(first_start, first_end, second_end);
    if first_start_side * first_end_side > 0 || second_start_side * second_end_side > 0 return .{}, false;
    if first_start_side == 0 && first_end_side == 0 && second_start_side == 0 && second_end_side == 0 {
        return clamp_components(first_start, low, high), true;
    }
    if nearly_equal(first_start, second_start, 0) || nearly_equal(first_start, second_end, 0) return first_start, true;
    if nearly_equal(first_end, second_start, 0) || nearly_equal(first_end, second_end, 0) return first_end, true;

    first := offset(first_start, first_end);
    second := offset(second_start, second_end);
    divisor := cross(first, second);
    if divisor == 0 return clamp_components(first_start, low, high), true;
    a := determinant(first_start, first_end);
    b := determinant(second_start, second_end);
    crossing := Vec2.{cast(float32) ((b * first.x - a * second.x) / divisor),
                      cast(float32) ((b * first.y - a * second.y) / divisor)};
    return clamp_components(crossing, low, high), true;
}

#scope_file

#import "Basic";
Math :: #import "Math";

Offset :: struct {
    x, y: float64;
}

is_finite :: (v: Vec2) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y);
}

is_valid :: (rectangle: Rectangle) -> bool {
    return Math.is_finite(rectangle.x) && Math.is_finite(rectangle.y) &&
        Math.is_finite(rectangle.width) && Math.is_finite(rectangle.height) &&
        rectangle.width >= 0 && rectangle.height >= 0;
}

is_valid_circle :: (center: Vec2, radius: float32) -> bool {
    return is_finite(center) && Math.is_finite(radius) && radius >= 0;
}

rounded :: (value: float64) -> float64 {
    narrow := cast(float32) value;
    return ifx Math.is_finite(narrow) then cast(float64) narrow else value;
}

offset :: (from: Vec2, to: Vec2) -> Offset {
    return .{cast(float64) to.x - from.x, cast(float64) to.y - from.y};
}

rounded_offset :: (from: Vec2, to: Vec2) -> Offset {
    exact := offset(from, to);
    return .{rounded(exact.x), rounded(exact.y)};
}

dot :: (a: Offset, b: Offset) -> float64 {
    return a.x * b.x + a.y * b.y;
}

cross :: (a: Offset, b: Offset) -> float64 {
    return a.x * b.y - a.y * b.x;
}

determinant :: (a: Vec2, b: Vec2) -> float64 {
    return cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

line_side :: (start: Vec2, end: Vec2, point: Vec2) -> float64 {
    path := offset(start, end);
    a := offset(start, point);
    b := offset(end, point);
    from_start, from_end := dot(a, a), dot(b, b);
    if from_start < from_end return cross(path, a);
    if from_end < from_start return cross(path, b);
    return cross(path, offset(.{}, point)) + determinant(start, end);
}

far_edges :: (rectangle: Rectangle) -> right: float64, bottom: float64 {
    return rounded(cast(float64) rectangle.x + rectangle.width), rounded(cast(float64) rectangle.y + rectangle.height);
}

finite_size :: (size: float64) -> float32 {
    return cast(float32) min(size, cast(float64) Math.FLOAT32_MAX);
}

gap :: (value: float32, low: float32, high: float64) -> float64 {
    if value < low return rounded(cast(float64) low - value);
    if value > high return rounded(value - high);
    return 0;
}

within_reach :: (separation: Offset, reach: float64) -> bool {
    limit := cast(float32) (reach * reach);
    if limit < Math.FLOAT32_MIN || !Math.is_finite(limit) return dot(separation, separation) <= reach * reach;
    return cast(float32) (separation.x * separation.x) + cast(float32) (separation.y * separation.y) <= limit;
}

is_between :: (value: float32, a: float32, b: float32) -> bool {
    return min(a, b) <= value && value <= max(a, b);
}

is_left_of :: (point: Vec2, lower: Vec2, upper: Vec2) -> bool {
    return cross(offset(lower, point), offset(lower, upper)) < 0;
}
