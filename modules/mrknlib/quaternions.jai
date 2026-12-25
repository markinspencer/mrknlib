operator + :: (a: Quaternion, b: Quaternion) -> Quaternion { return .{a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w}; }
operator - :: (a: Quaternion, b: Quaternion) -> Quaternion { return .{a.x - b.x, a.y - b.y, a.z - b.z, a.w - b.w}; }
operator / :: (a: Quaternion, b: Quaternion) -> Quaternion { return .{a.x / b.x, a.y / b.y, a.z / b.z, a.w / b.w}; }
operator + :: (q: Quaternion, scalar: float32) -> Quaternion #symmetric { return .{q.x + scalar, q.y + scalar, q.z + scalar, q.w + scalar}; }
operator * :: (q: Quaternion, scalar: float32) -> Quaternion #symmetric { return .{q.x * scalar, q.y * scalar, q.z * scalar, q.w * scalar}; }
operator - :: (q: Quaternion, scalar: float32) -> Quaternion { return .{q.x - scalar, q.y - scalar, q.z - scalar, q.w - scalar}; }
operator - :: (q: Quaternion) -> Quaternion { return .{-q.x, -q.y, -q.z, -q.w}; }

operator * :: (a: Quaternion, b: Quaternion) -> Quaternion {
    return .{
        a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
        a.w * b.y + a.y * b.w + a.z * b.x - a.x * b.z,
        a.w * b.z + a.z * b.w + a.x * b.y - a.y * b.x,
        a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
    };
}

dot :: (a: Quaternion, b: Quaternion) -> float32 {
    return dot(components(a), components(b));
}

length :: (q: Quaternion) -> float32 {
    return length(components(q));
}

normalize :: (q: Quaternion) -> Quaternion {
    return quaternion(normalize(components(q)));
}

nearly_equal :: (a: Quaternion, b: Quaternion, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(components(a), components(b), tolerance) || nearly_equal(components(a), components(-b), tolerance);
}

lerp :: (start: Quaternion, end: Quaternion, amount: float32) -> Quaternion {
    return start + (end - start) * amount;
}

slerp :: (start: Quaternion, end: Quaternion, amount: float32) -> Quaternion {
    from := normalize(start);
    to := normalize(end);
    if dot(from, to) < 0 to = -to;
    gap := length(to - from);
    if gap == 0 return from;

    angle := 2 * Math.atan2(cast(float64) gap, cast(float64) length(to + from));
    from_weight := Math.sin((1 - cast(float64) amount) * angle) / Math.sin(angle);
    to_weight := Math.sin(amount * angle) / Math.sin(angle);
    return normalize(from * cast(float32) from_weight + to * cast(float32) to_weight);
}

cubic_hermite :: (start: Quaternion, start_tangent: Quaternion, end: Quaternion, end_tangent: Quaternion, amount: float32) -> Quaternion {
    point := cubic_hermite(components(start), components(start_tangent), components(end), components(end_tangent), amount);
    return quaternion(normalize(point));
}

inverse_rotation :: (rotation: Quaternion) -> Quaternion, bool {
    x, y, z, w: float64 = rotation.x, rotation.y, rotation.z, rotation.w;
    length_squared := x * x + y * y + z * z + w * w;
    result := Quaternion.{cast(float32) (-x / length_squared), cast(float32) (-y / length_squared),
                          cast(float32) (-z / length_squared), cast(float32) (w / length_squared)};
    if !is_finite(result) return .{}, false;
    return result, true;
}

rotation_about :: (axis: Vec3, radians: float32) -> Quaternion {
    if length(axis) == 0 return .{};
    half_turn := normalize(axis) * Math.sin(radians / 2);
    return .{half_turn.x, half_turn.y, half_turn.z, Math.cos(radians / 2)};
}

rotation_between :: (from: Vec3, to: Vec3) -> Quaternion {
    from_x, from_y, from_z: float64 = from.x, from.y, from.z;
    x := from_y * to.z - from_z * to.y;
    y := from_z * to.x - from_x * to.z;
    z := from_x * to.y - from_y * to.x;
    cosine := from_x * to.x + from_y * to.y + from_z * to.z;
    sine_squared := x * x + y * y + z * z;
    if sine_squared == 0 {
        if cosine >= 0 return .{};
        axis := normalize(ifx Math.abs(from.x) > Math.abs(from.z) then Vec3.{-from.y, from.x, 0} else .{0, -from.z, from.y});
        return .{axis.x, axis.y, axis.z, 0};
    }
    w := cosine + Math.sqrt(sine_squared + cosine * cosine);
    size := Math.sqrt(sine_squared + w * w);
    return .{cast(float32) (x / size), cast(float32) (y / size), cast(float32) (z / size), cast(float32) (w / size)};
}

rotation_from_euler :: (radians: Vec3) -> Quaternion {
    return rotation_about(Z, radians.z) * rotation_about(Y, radians.y) * rotation_about(X, radians.x);
}

axis_angle :: (rotation: Quaternion) -> axis: Vec3, radians: float32 {
    unit := normalize(rotation);
    sine := length(vector_part(unit));
    if sine == 0 return X, ifx rotation.w < 0 then cast(float32) Math.TAU else 0;
    return normalize(vector_part(rotation)), 2 * Math.atan2(sine, unit.w);
}

euler_angles :: (rotation: Quaternion) -> Vec3 {
    x_axis, y_axis, z_axis := axes(normalize(rotation));
    cosine_y := Math.sqrt(y_axis.z * y_axis.z + z_axis.z * z_axis.z);
    x := ifx cosine_y < SMALLEST_COSINE then cast(float32) 0 else Math.atan2(y_axis.z, z_axis.z);
    y := Math.atan2(-x_axis.z, cosine_y);
    y_axis_before_x := y_axis * Math.cos(x) - z_axis * Math.sin(x);
    z := Math.atan2(-y_axis_before_x.x, y_axis_before_x.y);
    return .{x, y, z};
}

rotation_matrix :: (rotation: Quaternion) -> Matrix {
    x, y, z, w := rotation.x, rotation.y, rotation.z, rotation.w;
    return .{
        x_axis = .{1 - 2 * (y * y + z * z), 2 * (x * y + w * z), 2 * (x * z - w * y), 0},
        y_axis = .{2 * (x * y - w * z), 1 - 2 * (x * x + z * z), 2 * (y * z + w * x), 0},
        z_axis = .{2 * (x * z + w * y), 2 * (y * z - w * x), 1 - 2 * (x * x + y * y), 0}
    };
}

rotation_matrix :: (axis: Vec3, radians: float32) -> Matrix {
    return rotation_matrix(rotation_about(axis, radians));
}

compose_matrix :: (translation: Vec3, rotation: Quaternion, scale: Vec3) -> Matrix {
    x := rotate(X * scale.x, rotation);
    y := rotate(Y * scale.y, rotation);
    z := rotate(Z * scale.z, rotation);
    return .{.{x.x, x.y, x.z, 0}, .{y.x, y.y, y.z, 0}, .{z.x, z.y, z.z, 0}, .{translation.x, translation.y, translation.z, 1}};
}

decompose_matrix :: (matrix: Matrix) -> translation: Vec3, rotation: Quaternion, scale: Vec3, ok: bool {
    a, b, c := xyz(matrix.x_axis), xyz(matrix.y_axis), xyz(matrix.z_axis);
    x, y, z := nearest_axes(a, b, c);
    if dot(c, z) < 0 {
        x = -x;
        y = -y;
    }
    translation := xyz(matrix.offset);
    rotation := rotation_from_axes(x, y, z);
    scale := Vec3.{dot(a, x), dot(b, y), dot(c, z)};
    if !is_finite(translation) || !is_finite(rotation) || !is_finite(scale) return .{}, .{}, .{1, 1, 1}, false;
    return translation, rotation, scale, true;
}

#scope_file

Math :: #import "Math";

X :: Vec3.{1, 0, 0};
Y :: Vec3.{0, 1, 0};
Z :: Vec3.{0, 0, 1};
SMALLEST_COSINE : float32 : 1.0e-6;

components :: (q: Quaternion) -> Vec4 {
    return .{q.x, q.y, q.z, q.w};
}

quaternion :: (v: Vec4) -> Quaternion {
    return .{v.x, v.y, v.z, v.w};
}

vector_part :: (q: Quaternion) -> Vec3 {
    return .{q.x, q.y, q.z};
}

xyz :: (v: Vec4) -> Vec3 {
    return .{v.x, v.y, v.z};
}

is_finite :: (v: Vec3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

is_finite :: (q: Quaternion) -> bool {
    return is_finite(vector_part(q)) && Math.is_finite(q.w);
}

axes :: (rotation: Quaternion) -> Vec3, Vec3, Vec3 {
    matrix := rotation_matrix(rotation);
    return xyz(matrix.x_axis), xyz(matrix.y_axis), xyz(matrix.z_axis);
}

nearest_axes :: (a: Vec3, b: Vec3, c: Vec3) -> Vec3, Vec3, Vec3 {
    x, y, z: Vec3;
    x, y = orthonormalize(a, b);
    if length(y) != 0 return x, y, cross(x, y);
    x, z = orthonormalize(a, c);
    if length(z) != 0 return x, cross(z, x), z;
    y, z = orthonormalize(b, c);
    if length(z) != 0 return cross(y, z), y, z;
    if length(a) != 0 return axes(rotation_between(X, a));
    if length(b) != 0 return axes(rotation_between(Y, b));
    return axes(rotation_between(Z, c));
}

rotation_from_axes :: (x: Vec3, y: Vec3, z: Vec3) -> Quaternion {
    trace := x.x + y.y + z.z;
    if trace >= x.x && trace >= y.y && trace >= z.z {
        return normalize(Quaternion.{y.z - z.y, z.x - x.z, x.y - y.x, 1 + trace});
    }
    if x.x >= y.y && x.x >= z.z {
        return normalize(Quaternion.{1 + x.x - y.y - z.z, x.y + y.x, z.x + x.z, y.z - z.y});
    }
    if y.y >= z.z {
        return normalize(Quaternion.{x.y + y.x, 1 + y.y - x.x - z.z, y.z + z.y, z.x - x.z});
    }
    return normalize(Quaternion.{z.x + x.z, y.z + z.y, 1 + z.z - x.x - y.y, x.y - y.x});
}
