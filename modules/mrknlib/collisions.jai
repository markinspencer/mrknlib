Rectangle :: struct {
    x, y, width, height: float32;
}

check_collision_point_rec :: (point: Vector2, rec: Rectangle) -> bool {
    if !is_finite(point) || !is_valid(rec) return false;
    right, bottom := far_edges(rec);
    return rec.x <= point.x && point.x < right && rec.y <= point.y && point.y < bottom;
}

check_collision_recs :: (rec1: Rectangle, rec2: Rectangle) -> bool {
    if !is_valid(rec1) || !is_valid(rec2) return false;
    right1, bottom1 := far_edges(rec1);
    right2, bottom2 := far_edges(rec2);
    return rec1.x < right2 && rec2.x < right1 && rec1.y < bottom2 && rec2.y < bottom1;
}

get_collision_rec :: (rec1: Rectangle, rec2: Rectangle) -> Rectangle {
    if !is_valid(rec1) || !is_valid(rec2) return .{};
    right1, bottom1 := far_edges(rec1);
    right2, bottom2 := far_edges(rec2);
    left := max(rec1.x, rec2.x);
    top := max(rec1.y, rec2.y);
    right := min(right1, right2);
    bottom := min(bottom1, bottom2);
    if left >= right || top >= bottom return .{};
    return .{left, top, finite_size(right - left), finite_size(bottom - top)};
}

check_collision_point_circle :: (point: Vector2, center: Vector2, radius: float32) -> bool {
    if !is_finite(point) || !is_valid_circle(center, radius) return false;
    return within_reach(rounded_offset(center, point), radius);
}

check_collision_circles :: (center1: Vector2, radius1: float32, center2: Vector2, radius2: float32) -> bool {
    if !is_valid_circle(center1, radius1) || !is_valid_circle(center2, radius2) return false;
    return within_reach(rounded_offset(center1, center2), rounded(cast(float64) radius1 + radius2));
}

check_collision_circle_rec :: (center: Vector2, radius: float32, rec: Rectangle) -> bool {
    if !is_valid_circle(center, radius) || !is_valid(rec) return false;
    right, bottom := far_edges(rec);
    return within_reach(.{gap(center.x, rec.x, right), gap(center.y, rec.y, bottom)}, radius);
}

check_collision_circle_line :: (center: Vector2, radius: float32, p1: Vector2, p2: Vector2) -> bool {
    if !is_valid_circle(center, radius) || !is_finite(p1) || !is_finite(p2) return false;
    path := offset(p1, p2);
    if dot(offset(p1, center), path) <= 0 return within_reach(rounded_offset(p1, center), radius);
    if dot(offset(p2, center), path) >= 0 return within_reach(rounded_offset(p2, center), radius);
    distance := line_side(p1, p2, center) / Math.sqrt(dot(path, path));
    return within_reach(.{rounded(distance), 0}, radius);
}

check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: int) -> bool {
    return check_collision_point_line(point, p1, p2, cast(float32) threshold);
}

check_collision_point_line :: (point: Vector2, p1: Vector2, p2: Vector2, threshold: float32) -> bool {
    if !is_finite(point) || !is_finite(p1) || !is_finite(p2) return false;
    if !Math.is_finite(threshold) || threshold < 0 return false;
    path := rounded_offset(p1, p2);
    to_point := rounded_offset(p1, point);
    width := Math.abs(path.x);
    height := Math.abs(path.y);
    if width == 0 && height == 0 return dot(to_point, to_point) < cast(float64) threshold * threshold;
    if Math.abs(cross(path, to_point)) >= threshold * max(width, height) return false;
    if width >= height return is_between(point.x, p1.x, p2.x);
    return is_between(point.y, p1.y, p2.y);
}

check_collision_point_triangle :: (point: Vector2, p1: Vector2, p2: Vector2, p3: Vector2) -> bool {
    if !is_finite(point) || !is_finite(p1) || !is_finite(p2) || !is_finite(p3) return false;
    to_a := offset(point, p1);
    to_b := offset(point, p2);
    to_c := offset(point, p3);
    ab := cross(to_a, to_b);
    bc := cross(to_b, to_c);
    ca := cross(to_c, to_a);
    return (ab > 0 && bc > 0 && ca > 0) || (ab < 0 && bc < 0 && ca < 0);
}

check_collision_point_poly :: (point: Vector2, points: [] Vector2) -> bool {
    if points.count < 3 return false;
    inside := false;
    previous := points[points.count - 1];
    for vertex: points {
        if !is_finite(vertex) return false;
        if vertex.y > point.y && previous.y <= point.y && is_left_of(point, previous, vertex) inside = !inside;
        if previous.y > point.y && vertex.y <= point.y && is_left_of(point, vertex, previous) inside = !inside;
        previous = vertex;
    }
    return inside;
}

check_collision_lines :: (start1: Vector2, end1: Vector2, start2: Vector2, end2: Vector2) -> hit: bool, point: Vector2 {
    point, hit := segment_intersection(start1, end1, start2, end2);
    return hit, point;
}

#scope_file

segment_intersection :: (first_start: Vector2, first_end: Vector2, second_start: Vector2, second_end: Vector2) -> Vector2, bool {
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
    crossing := Vector2.{cast(float32) ((b * first.x - a * second.x) / divisor),
                      cast(float32) ((b * first.y - a * second.y) / divisor)};
    return clamp_components(crossing, low, high), true;
}

#import "Basic";
Math :: #import "Math";

Offset :: struct {
    x, y: float64;
}

is_finite :: (v: Vector2) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y);
}

is_valid :: (rectangle: Rectangle) -> bool {
    return Math.is_finite(rectangle.x) && Math.is_finite(rectangle.y) &&
        Math.is_finite(rectangle.width) && Math.is_finite(rectangle.height) &&
        rectangle.width >= 0 && rectangle.height >= 0;
}

is_valid_circle :: (center: Vector2, radius: float32) -> bool {
    return is_finite(center) && Math.is_finite(radius) && radius >= 0;
}

rounded :: (value: float64) -> float64 {
    narrow := cast(float32) value;
    return ifx Math.is_finite(narrow) then cast(float64) narrow else value;
}

offset :: (from: Vector2, to: Vector2) -> Offset {
    return .{cast(float64) to.x - from.x, cast(float64) to.y - from.y};
}

rounded_offset :: (from: Vector2, to: Vector2) -> Offset {
    exact := offset(from, to);
    return .{rounded(exact.x), rounded(exact.y)};
}

dot :: (a: Offset, b: Offset) -> float64 {
    return a.x * b.x + a.y * b.y;
}

cross :: (a: Offset, b: Offset) -> float64 {
    return a.x * b.y - a.y * b.x;
}

determinant :: (a: Vector2, b: Vector2) -> float64 {
    return cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

line_side :: (start: Vector2, end: Vector2, point: Vector2) -> float64 {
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

is_left_of :: (point: Vector2, lower: Vector2, upper: Vector2) -> bool {
    return cross(offset(lower, point), offset(lower, upper)) < 0;
}
