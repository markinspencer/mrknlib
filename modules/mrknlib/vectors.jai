Vector2 :: Math.Vector2;
Vector3 :: Math.Vector3;
Vector4 :: Math.Vector4;
Quaternion :: Math.Quaternion;

Matrix :: struct {
    x_axis: Vector4 = .{1, 0, 0, 0};
    y_axis: Vector4 = .{0, 1, 0, 0};
    z_axis: Vector4 = .{0, 0, 1, 0};
    offset: Vector4 = .{0, 0, 0, 1};
}

operator + :: (v: Vector2, scalar: float32) -> Vector2 #symmetric { return .{v.x + scalar, v.y + scalar}; }
operator - :: (v: Vector2, scalar: float32) -> Vector2 { return .{v.x - scalar, v.y - scalar}; }
operator - :: (scalar: float32, v: Vector2) -> Vector2 { return .{scalar - v.x, scalar - v.y}; }

operator + :: (v: Vector3, scalar: float32) -> Vector3 #symmetric { return .{v.x + scalar, v.y + scalar, v.z + scalar}; }
operator - :: (v: Vector3, scalar: float32) -> Vector3 { return .{v.x - scalar, v.y - scalar, v.z - scalar}; }
operator - :: (scalar: float32, v: Vector3) -> Vector3 { return .{scalar - v.x, scalar - v.y, scalar - v.z}; }

operator + :: (v: Vector4, scalar: float32) -> Vector4 #symmetric { return .{v.x + scalar, v.y + scalar, v.z + scalar, v.w + scalar}; }
operator - :: (v: Vector4, scalar: float32) -> Vector4 { return .{v.x - scalar, v.y - scalar, v.z - scalar, v.w - scalar}; }
operator - :: (scalar: float32, v: Vector4) -> Vector4 { return .{scalar - v.x, scalar - v.y, scalar - v.z, scalar - v.w}; }

dot :: Math.dot;
cross :: Math.cross;
length :: Math.length;
length_squared :: Math.length_squared;
distance :: Math.distance;
distance_squared :: Math.distance_squared;
normalize :: Math.normalize;
lerp :: Math.lerp;
slerp :: Math.slerp;
rotate :: Math.rotate;

inverse_lerp :: (value: float32, start: float32, end: float32) -> float32 {
    if start == end return 0;
    return (value - start) / (end - start);
}

remap :: (value: float32, input_start: float32, input_end: float32,
          output_start: float32, output_end: float32) -> float32 {
    return Math.lerp(output_start, output_end, inverse_lerp(value, input_start, input_end));
}

wrap :: (value: float32, low: float32, high: float32) -> float32 {
    if low == high return low;
    width := cast(float64) high - low;
    turns := (cast(float64) value - low) / width;
    result := cast(float32) (low + (turns - Math.floor(turns)) * width);
    return ifx result == high then low else result;
}

nearly_equal :: (a: float32, b: float32, tolerance: float32 = 0.000001) -> bool {
    if a == b return true;
    difference := Math.abs(a - b);
    return Math.is_finite(difference) && difference <= tolerance * greater(1, greater(Math.abs(a), Math.abs(b)));
}

nearly_equal :: (a: Vector2, b: Vector2, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance);
}

nearly_equal :: (a: Vector3, b: Vector3, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance) && nearly_equal(a.z, b.z, tolerance);
}

nearly_equal :: (a: Vector4, b: Vector4, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance) &&
        nearly_equal(a.z, b.z, tolerance) && nearly_equal(a.w, b.w, tolerance);
}

min_components :: (a: Vector2, b: Vector2) -> Vector2 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y)};
}

min_components :: (a: Vector3, b: Vector3) -> Vector3 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y), lesser(a.z, b.z)};
}

min_components :: (a: Vector4, b: Vector4) -> Vector4 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y), lesser(a.z, b.z), lesser(a.w, b.w)};
}

max_components :: (a: Vector2, b: Vector2) -> Vector2 {
    return .{greater(a.x, b.x), greater(a.y, b.y)};
}

max_components :: (a: Vector3, b: Vector3) -> Vector3 {
    return .{greater(a.x, b.x), greater(a.y, b.y), greater(a.z, b.z)};
}

max_components :: (a: Vector4, b: Vector4) -> Vector4 {
    return .{greater(a.x, b.x), greater(a.y, b.y), greater(a.z, b.z), greater(a.w, b.w)};
}

clamp_components :: (v: $T, low: T, high: T) -> T #modify { return is_vector(T); } {
    return min_components(high, max_components(low, v));
}

cubic_hermite :: (start: $T, start_tangent: T, end: T, end_tangent: T, amount: float32) -> T #modify { return is_vector(T); } {
    squared := amount * amount;
    cubed := squared * amount;
    return start * (2 * cubed - 3 * squared + 1) + start_tangent * (cubed - 2 * squared + amount) +
        end * (3 * squared - 2 * cubed) + end_tangent * (cubed - squared);
}

cross :: (a: Vector2, b: Vector2) -> float32 {
    return cast(float32) wide_cross(a, b);
}

clamp_length :: (v: $T, low: float32, high: float32) -> T #modify { return is_vector(T); } {
    size := wide_length(v);
    if size == 0 return v;
    if size < low return scaled(v, low / size);
    if size > high return scaled(v, high / size);
    return v;
}

move_towards :: (v: $T, target: T, max_distance: float32) -> T #modify { return is_vector(T); } {
    path := target - v;
    remaining := wide_length(path);
    if remaining == 0 || (max_distance >= 0 && remaining <= max_distance) return target;
    return v + scaled(path, max_distance / remaining);
}

reflect :: (v: $T, normal: T) -> T #modify { return is_vector(T); } {
    return v - scaled(normal, 2 * wide_dot(v, normal));
}

refract :: (v: $T, normal: T, ratio: float32) -> T #modify { return is_vector(T); } {
    alignment := wide_dot(v, normal);
    remaining := 1 - cast(float64) ratio * ratio * (1 - alignment * alignment);
    if remaining < 0 return .{};
    return v * ratio - scaled(normal, ratio * alignment + Math.sqrt(remaining));
}

project_onto :: (v: $T, axis: T) -> T #modify { return is_vector(T); } {
    size_squared := wide_dot(axis, axis);
    if size_squared == 0 return .{};
    return scaled(axis, wide_dot(v, axis) / size_squared);
}

reject_from :: (v: $T, axis: T) -> T #modify { return is_vector(T); } {
    return v - project_onto(v, axis);
}

signed_angle :: (from: Vector2, to: Vector2) -> float32 {
    return angle_of(wide_cross(from, to), wide_dot(from, to));
}

line_angle :: (start: Vector2, end: Vector2) -> float32 {
    return -angle_of(end.y - start.y, end.x - start.x);
}

angle_between :: (a: Vector3, b: Vector3) -> float32 {
    _, size := unit_cross(a, b);
    return angle_of(size, wide_dot(a, b));
}

rotate :: (v: Vector3, axis: Vector3, radians: float32) -> Vector3 {
    half_turn := normalize(axis) * Math.sin(radians / 2);
    turn := cross(half_turn, v) * 2;
    return v + turn * Math.cos(radians / 2) + cross(half_turn, turn);
}

perpendicular :: (v: Vector3) -> Vector3 {
    x := Math.abs(v.x);
    y := Math.abs(v.y);
    z := Math.abs(v.z);
    if x <= y && x <= z return cross(v, .{1, 0, 0});
    if y <= z return cross(v, .{0, 1, 0});
    return cross(v, .{0, 0, 1});
}

orthonormalize :: (primary: Vector3, secondary: Vector3) -> Vector3, Vector3 {
    first := normalize(primary);
    return first, cross(unit_cross(primary, secondary), first);
}

barycentric :: (point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3, bool {
    to_b := b - a;
    to_c := c - a;
    to_point := point - a;
    bb := wide_dot(to_b, to_b);
    bc := wide_dot(to_b, to_c);
    cc := wide_dot(to_c, to_c);
    pb := wide_dot(to_point, to_b);
    pc := wide_dot(to_point, to_c);
    determinant := bb * cc - bc * bc;
    if determinant <= SMALLEST_SINE_SQUARED * bb * cc return .{}, false;

    weight_b := (cc * pb - bc * pc) / determinant;
    weight_c := (bb * pc - bc * pb) / determinant;
    weights := Vector3.{cast(float32) (1 - weight_b - weight_c), cast(float32) weight_b, cast(float32) weight_c};
    if !is_finite(weights) return .{}, false;
    return weights, true;
}

apply :: (matrix: Matrix, point: Vector2) -> Vector2 {
    mapped := apply(matrix, Vector3.{point.x, point.y, 0});
    return .{mapped.x, mapped.y};
}

apply :: (matrix: Matrix, point: Vector3) -> Vector3 {
    mapped := matrix.x_axis * point.x + matrix.y_axis * point.y + matrix.z_axis * point.z + matrix.offset;
    return .{mapped.x, mapped.y, mapped.z};
}

#scope_file

Math :: #import "Math";

SMALLEST_SINE_SQUARED : float64 : 1.0e-12;

is_vector :: (type: Type) -> bool {
    return type == Vector2 || type == Vector3 || type == Vector4;
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

lesser :: (a: float32, b: float32) -> float32 {
    return ifx a < b || Math.isnan(b) then a else b;
}

greater :: (a: float32, b: float32) -> float32 {
    return ifx a > b || Math.isnan(b) then a else b;
}

wide_dot :: (a: Vector2, b: Vector2) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y;
}

wide_dot :: (a: Vector3, b: Vector3) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y + cast(float64) a.z * b.z;
}

wide_dot :: (a: Vector4, b: Vector4) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y + cast(float64) a.z * b.z + cast(float64) a.w * b.w;
}

wide_cross :: (a: Vector2, b: Vector2) -> float64 {
    return cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

wide_cross :: (a: Vector3, b: Vector3) -> x: float64, y: float64, z: float64 {
    return cast(float64) a.y * b.z - cast(float64) a.z * b.y,
           cast(float64) a.z * b.x - cast(float64) a.x * b.z,
           cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

unit_cross :: (a: Vector3, b: Vector3) -> Vector3, size: float64 {
    x, y, z := wide_cross(a, b);
    size := Math.sqrt(x * x + y * y + z * z);
    if size == 0 return .{}, 0;
    return .{cast(float32) (x / size), cast(float32) (y / size), cast(float32) (z / size)}, size;
}

wide_length :: (v: $T) -> float64 {
    return Math.sqrt(wide_dot(v, v));
}

scaled :: (v: Vector2, factor: float64) -> Vector2 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor)};
}

scaled :: (v: Vector3, factor: float64) -> Vector3 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor), cast(float32) (v.z * factor)};
}

scaled :: (v: Vector4, factor: float64) -> Vector4 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor),
             cast(float32) (v.z * factor), cast(float32) (v.w * factor)};
}

angle_of :: (sine: float64, cosine: float64) -> float32 {
    if sine == 0 && cosine == 0 return 0;
    return cast(float32) Math.atan2(sine, cosine);
}
