Vec4 :: struct {
    x, y, z, w: float32;
}

Quaternion :: struct {
    x, y, z: float32;
    w: float32 = 1;
}

Matrix :: struct {
    x_axis: Vec4 = .{1, 0, 0, 0};
    y_axis: Vec4 = .{0, 1, 0, 0};
    z_axis: Vec4 = .{0, 0, 1, 0};
    offset: Vec4 = .{0, 0, 0, 1};
}

operator + :: (a: Vec2, b: Vec2) -> Vec2 { return .{a.x + b.x, a.y + b.y}; }
operator - :: (a: Vec2, b: Vec2) -> Vec2 { return .{a.x - b.x, a.y - b.y}; }
operator * :: (a: Vec2, b: Vec2) -> Vec2 { return .{a.x * b.x, a.y * b.y}; }
operator / :: (a: Vec2, b: Vec2) -> Vec2 { return .{a.x / b.x, a.y / b.y}; }
operator + :: (v: Vec2, scalar: float32) -> Vec2 #symmetric { return .{v.x + scalar, v.y + scalar}; }
operator * :: (v: Vec2, scalar: float32) -> Vec2 #symmetric { return .{v.x * scalar, v.y * scalar}; }
operator - :: (v: Vec2, scalar: float32) -> Vec2 { return .{v.x - scalar, v.y - scalar}; }
operator / :: (v: Vec2, scalar: float32) -> Vec2 { return .{v.x / scalar, v.y / scalar}; }
operator - :: (scalar: float32, v: Vec2) -> Vec2 { return .{scalar - v.x, scalar - v.y}; }
operator / :: (scalar: float32, v: Vec2) -> Vec2 { return .{scalar / v.x, scalar / v.y}; }
operator - :: (v: Vec2) -> Vec2 { return .{-v.x, -v.y}; }

operator + :: (a: Vec3, b: Vec3) -> Vec3 { return .{a.x + b.x, a.y + b.y, a.z + b.z}; }
operator - :: (a: Vec3, b: Vec3) -> Vec3 { return .{a.x - b.x, a.y - b.y, a.z - b.z}; }
operator * :: (a: Vec3, b: Vec3) -> Vec3 { return .{a.x * b.x, a.y * b.y, a.z * b.z}; }
operator / :: (a: Vec3, b: Vec3) -> Vec3 { return .{a.x / b.x, a.y / b.y, a.z / b.z}; }
operator + :: (v: Vec3, scalar: float32) -> Vec3 #symmetric { return .{v.x + scalar, v.y + scalar, v.z + scalar}; }
operator * :: (v: Vec3, scalar: float32) -> Vec3 #symmetric { return .{v.x * scalar, v.y * scalar, v.z * scalar}; }
operator - :: (v: Vec3, scalar: float32) -> Vec3 { return .{v.x - scalar, v.y - scalar, v.z - scalar}; }
operator / :: (v: Vec3, scalar: float32) -> Vec3 { return .{v.x / scalar, v.y / scalar, v.z / scalar}; }
operator - :: (scalar: float32, v: Vec3) -> Vec3 { return .{scalar - v.x, scalar - v.y, scalar - v.z}; }
operator / :: (scalar: float32, v: Vec3) -> Vec3 { return .{scalar / v.x, scalar / v.y, scalar / v.z}; }
operator - :: (v: Vec3) -> Vec3 { return .{-v.x, -v.y, -v.z}; }

operator + :: (a: Vec4, b: Vec4) -> Vec4 { return .{a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w}; }
operator - :: (a: Vec4, b: Vec4) -> Vec4 { return .{a.x - b.x, a.y - b.y, a.z - b.z, a.w - b.w}; }
operator * :: (a: Vec4, b: Vec4) -> Vec4 { return .{a.x * b.x, a.y * b.y, a.z * b.z, a.w * b.w}; }
operator / :: (a: Vec4, b: Vec4) -> Vec4 { return .{a.x / b.x, a.y / b.y, a.z / b.z, a.w / b.w}; }
operator + :: (v: Vec4, scalar: float32) -> Vec4 #symmetric { return .{v.x + scalar, v.y + scalar, v.z + scalar, v.w + scalar}; }
operator * :: (v: Vec4, scalar: float32) -> Vec4 #symmetric { return .{v.x * scalar, v.y * scalar, v.z * scalar, v.w * scalar}; }
operator - :: (v: Vec4, scalar: float32) -> Vec4 { return .{v.x - scalar, v.y - scalar, v.z - scalar, v.w - scalar}; }
operator / :: (v: Vec4, scalar: float32) -> Vec4 { return .{v.x / scalar, v.y / scalar, v.z / scalar, v.w / scalar}; }
operator - :: (scalar: float32, v: Vec4) -> Vec4 { return .{scalar - v.x, scalar - v.y, scalar - v.z, scalar - v.w}; }
operator / :: (scalar: float32, v: Vec4) -> Vec4 { return .{scalar / v.x, scalar / v.y, scalar / v.z, scalar / v.w}; }
operator - :: (v: Vec4) -> Vec4 { return .{-v.x, -v.y, -v.z, -v.w}; }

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

nearly_equal :: (a: Vec2, b: Vec2, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance);
}

nearly_equal :: (a: Vec3, b: Vec3, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance) && nearly_equal(a.z, b.z, tolerance);
}

nearly_equal :: (a: Vec4, b: Vec4, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(a.x, b.x, tolerance) && nearly_equal(a.y, b.y, tolerance) &&
        nearly_equal(a.z, b.z, tolerance) && nearly_equal(a.w, b.w, tolerance);
}

min_components :: (a: Vec2, b: Vec2) -> Vec2 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y)};
}

min_components :: (a: Vec3, b: Vec3) -> Vec3 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y), lesser(a.z, b.z)};
}

min_components :: (a: Vec4, b: Vec4) -> Vec4 {
    return .{lesser(a.x, b.x), lesser(a.y, b.y), lesser(a.z, b.z), lesser(a.w, b.w)};
}

max_components :: (a: Vec2, b: Vec2) -> Vec2 {
    return .{greater(a.x, b.x), greater(a.y, b.y)};
}

max_components :: (a: Vec3, b: Vec3) -> Vec3 {
    return .{greater(a.x, b.x), greater(a.y, b.y), greater(a.z, b.z)};
}

max_components :: (a: Vec4, b: Vec4) -> Vec4 {
    return .{greater(a.x, b.x), greater(a.y, b.y), greater(a.z, b.z), greater(a.w, b.w)};
}

clamp_components :: (v: $T, low: T, high: T) -> T #modify { return is_vector(T); } {
    return min_components(high, max_components(low, v));
}

lerp :: (start: Vec2, end: Vec2, amount: float32) -> Vec2 {
    return start + (end - start) * amount;
}

lerp :: (start: Vec3, end: Vec3, amount: float32) -> Vec3 {
    return start + (end - start) * amount;
}

lerp :: (start: Vec4, end: Vec4, amount: float32) -> Vec4 {
    return start + (end - start) * amount;
}

cubic_hermite :: (start: $T, start_tangent: T, end: T, end_tangent: T, amount: float32) -> T #modify { return is_vector(T); } {
    squared := amount * amount;
    cubed := squared * amount;
    return start * (2 * cubed - 3 * squared + 1) + start_tangent * (cubed - 2 * squared + amount) +
        end * (3 * squared - 2 * cubed) + end_tangent * (cubed - squared);
}

dot :: (a: $T, b: T) -> float32 #modify { return is_vector(T); } {
    return cast(float32) wide_dot(a, b);
}

cross :: (a: Vec2, b: Vec2) -> float32 {
    return cast(float32) wide_cross(a, b);
}

cross :: (a: Vec3, b: Vec3) -> Vec3 {
    x, y, z := wide_cross(a, b);
    return .{cast(float32) x, cast(float32) y, cast(float32) z};
}

length_squared :: (v: $T) -> float32 #modify { return is_vector(T); } {
    return dot(v, v);
}

length :: (v: $T) -> float32 #modify { return is_vector(T); } {
    return cast(float32) wide_length(v);
}

distance_squared :: (a: $T, b: T) -> float32 #modify { return is_vector(T); } {
    return length_squared(b - a);
}

distance :: (a: $T, b: T) -> float32 #modify { return is_vector(T); } {
    return length(b - a);
}

normalize :: (v: $T) -> T #modify { return is_vector(T); } {
    size := wide_length(v);
    if size == 0 return .{};
    return scaled(v, 1 / size);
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

signed_angle :: (from: Vec2, to: Vec2) -> float32 {
    return angle_of(wide_cross(from, to), wide_dot(from, to));
}

line_angle :: (start: Vec2, end: Vec2) -> float32 {
    return -angle_of(end.y - start.y, end.x - start.x);
}

angle_between :: (a: Vec3, b: Vec3) -> float32 {
    _, size := unit_cross(a, b);
    return angle_of(size, wide_dot(a, b));
}

rotate :: (v: Vec2, radians: float32) -> Vec2 {
    return transform_point(rotation(radians), v);
}

rotate :: (v: Vec3, rotation: Quaternion) -> Vec3 {
    axis := Vec3.{rotation.x, rotation.y, rotation.z};
    w := rotation.w;
    return axis * (2 * dot(axis, v)) + v * (w * w - length_squared(axis)) + cross(axis, v) * (2 * w);
}

rotate :: (v: Vec3, axis: Vec3, radians: float32) -> Vec3 {
    half_turn := normalize(axis) * Math.sin(radians / 2);
    turn := cross(half_turn, v) * 2;
    return v + turn * Math.cos(radians / 2) + cross(half_turn, turn);
}

perpendicular :: (v: Vec3) -> Vec3 {
    x := Math.abs(v.x);
    y := Math.abs(v.y);
    z := Math.abs(v.z);
    if x <= y && x <= z return cross(v, .{1, 0, 0});
    if y <= z return cross(v, .{0, 1, 0});
    return cross(v, .{0, 0, 1});
}

orthonormalize :: (primary: Vec3, secondary: Vec3) -> Vec3, Vec3 {
    first := normalize(primary);
    return first, cross(unit_cross(primary, secondary), first);
}

barycentric :: (point: Vec3, a: Vec3, b: Vec3, c: Vec3) -> Vec3, bool {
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
    weights := Vec3.{cast(float32) (1 - weight_b - weight_c), cast(float32) weight_b, cast(float32) weight_c};
    if !is_finite(weights) return .{}, false;
    return weights, true;
}

apply :: (matrix: Matrix, point: Vec2) -> Vec2 {
    mapped := apply(matrix, Vec3.{point.x, point.y, 0});
    return .{mapped.x, mapped.y};
}

apply :: (matrix: Matrix, point: Vec3) -> Vec3 {
    mapped := matrix.x_axis * point.x + matrix.y_axis * point.y + matrix.z_axis * point.z + matrix.offset;
    return .{mapped.x, mapped.y, mapped.z};
}

#scope_file

Math :: #import "Math";

SMALLEST_SINE_SQUARED : float64 : 1.0e-12;

is_vector :: (type: Type) -> bool {
    return type == Vec2 || type == Vec3 || type == Vec4;
}

is_finite :: (v: Vec3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

lesser :: (a: float32, b: float32) -> float32 {
    return ifx a < b || Math.isnan(b) then a else b;
}

greater :: (a: float32, b: float32) -> float32 {
    return ifx a > b || Math.isnan(b) then a else b;
}

wide_dot :: (a: Vec2, b: Vec2) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y;
}

wide_dot :: (a: Vec3, b: Vec3) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y + cast(float64) a.z * b.z;
}

wide_dot :: (a: Vec4, b: Vec4) -> float64 {
    return cast(float64) a.x * b.x + cast(float64) a.y * b.y + cast(float64) a.z * b.z + cast(float64) a.w * b.w;
}

wide_cross :: (a: Vec2, b: Vec2) -> float64 {
    return cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

wide_cross :: (a: Vec3, b: Vec3) -> x: float64, y: float64, z: float64 {
    return cast(float64) a.y * b.z - cast(float64) a.z * b.y,
           cast(float64) a.z * b.x - cast(float64) a.x * b.z,
           cast(float64) a.x * b.y - cast(float64) a.y * b.x;
}

unit_cross :: (a: Vec3, b: Vec3) -> Vec3, size: float64 {
    x, y, z := wide_cross(a, b);
    size := Math.sqrt(x * x + y * y + z * z);
    if size == 0 return .{}, 0;
    return .{cast(float32) (x / size), cast(float32) (y / size), cast(float32) (z / size)}, size;
}

wide_length :: (v: $T) -> float64 {
    return Math.sqrt(wide_dot(v, v));
}

scaled :: (v: Vec2, factor: float64) -> Vec2 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor)};
}

scaled :: (v: Vec3, factor: float64) -> Vec3 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor), cast(float32) (v.z * factor)};
}

scaled :: (v: Vec4, factor: float64) -> Vec4 {
    return .{cast(float32) (v.x * factor), cast(float32) (v.y * factor),
             cast(float32) (v.z * factor), cast(float32) (v.w * factor)};
}

angle_of :: (sine: float64, cosine: float64) -> float32 {
    if sine == 0 && cosine == 0 return 0;
    return cast(float32) Math.atan2(sine, cosine);
}
