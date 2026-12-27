operator / :: (a: Quaternion, b: Quaternion) -> Quaternion { return .{a.x / b.x, a.y / b.y, a.z / b.z, a.w / b.w}; }
operator + :: (q: Quaternion, scalar: float32) -> Quaternion #symmetric { return .{q.x + scalar, q.y + scalar, q.z + scalar, q.w + scalar}; }
operator - :: (q: Quaternion, scalar: float32) -> Quaternion { return .{q.x - scalar, q.y - scalar, q.z - scalar, q.w - scalar}; }

nearly_equal :: (a: Quaternion, b: Quaternion, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(components(a), components(b), tolerance) || nearly_equal(components(a), components(-b), tolerance);
}

quaternion_normalize :: (q: Quaternion) -> Quaternion {
    return quaternion(normalize(components(q)));
}

quaternion_slerp :: (start: Quaternion, end: Quaternion, amount: float32) -> Quaternion {
    from := quaternion_normalize(start);
    to := quaternion_normalize(end);
    if dot(from, to) < 0 to = -to;
    gap := length(to - from);
    if gap == 0 return from;

    angle := 2 * Math.atan2(cast(float64) gap, cast(float64) length(to + from));
    from_weight := Math.sin((1 - cast(float64) amount) * angle) / Math.sin(angle);
    to_weight := Math.sin(amount * angle) / Math.sin(angle);
    return quaternion_normalize(from * cast(float32) from_weight + to * cast(float32) to_weight);
}

vector3_rotate_by_quaternion :: (v: Vector3, rotation: Quaternion) -> Vector3 {
    axis := vector_part(rotation);
    w := rotation.w;
    return axis * (2 * dot(axis, v)) + v * (w * w - length_squared(axis)) + cross(axis, v) * (2 * w);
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

rotation_about :: (axis: Vector3, radians: float32) -> Quaternion {
    if length(axis) == 0 return .{};
    half_turn := normalize(axis) * Math.sin(radians / 2);
    return .{half_turn.x, half_turn.y, half_turn.z, Math.cos(radians / 2)};
}

rotation_between :: (from: Vector3, to: Vector3) -> Quaternion {
    from_x, from_y, from_z: float64 = from.x, from.y, from.z;
    x := from_y * to.z - from_z * to.y;
    y := from_z * to.x - from_x * to.z;
    z := from_x * to.y - from_y * to.x;
    cosine := from_x * to.x + from_y * to.y + from_z * to.z;
    sine_squared := x * x + y * y + z * z;
    if sine_squared == 0 {
        if cosine >= 0 return .{};
        axis := normalize(ifx Math.abs(from.x) > Math.abs(from.z) then Vector3.{-from.y, from.x, 0} else .{0, -from.z, from.y});
        return .{axis.x, axis.y, axis.z, 0};
    }
    w := cosine + Math.sqrt(sine_squared + cosine * cosine);
    size := Math.sqrt(sine_squared + w * w);
    return .{cast(float32) (x / size), cast(float32) (y / size), cast(float32) (z / size), cast(float32) (w / size)};
}

rotation_from_euler :: (radians: Vector3) -> Quaternion {
    return rotation_about(Z, radians.z) * rotation_about(Y, radians.y) * rotation_about(X, radians.x);
}

axis_angle :: (rotation: Quaternion) -> axis: Vector3, radians: float32 {
    unit := normalize(rotation);
    sine := length(vector_part(unit));
    if sine == 0 return X, ifx rotation.w < 0 then cast(float32) Math.TAU else 0;
    return normalize(vector_part(rotation)), 2 * Math.atan2(sine, unit.w);
}

euler_angles :: (rotation: Quaternion) -> Vector3 {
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

rotation_matrix :: (axis: Vector3, radians: float32) -> Matrix {
    return rotation_matrix(rotation_about(axis, radians));
}

compose_matrix :: (translation: Vector3, rotation: Quaternion, scale: Vector3) -> Matrix {
    x := vector3_rotate_by_quaternion(X * scale.x, rotation);
    y := vector3_rotate_by_quaternion(Y * scale.y, rotation);
    z := vector3_rotate_by_quaternion(Z * scale.z, rotation);
    return .{.{x.x, x.y, x.z, 0}, .{y.x, y.y, y.z, 0}, .{z.x, z.y, z.z, 0}, .{translation.x, translation.y, translation.z, 1}};
}

decompose_matrix :: (matrix: Matrix) -> translation: Vector3, rotation: Quaternion, scale: Vector3, ok: bool {
    a, b, c := xyz(matrix.x_axis), xyz(matrix.y_axis), xyz(matrix.z_axis);
    x, y, z := nearest_axes(a, b, c);
    if dot(c, z) < 0 {
        x = -x;
        y = -y;
    }
    translation := xyz(matrix.offset);
    rotation := rotation_from_axes(x, y, z);
    scale := Vector3.{dot(a, x), dot(b, y), dot(c, z)};
    if !is_finite(translation) || !is_finite(rotation) || !is_finite(scale) return .{}, .{}, .{1, 1, 1}, false;
    return translation, rotation, scale, true;
}

#scope_file

Math :: #import "Math";

X :: Vector3.{1, 0, 0};
Y :: Vector3.{0, 1, 0};
Z :: Vector3.{0, 0, 1};
SMALLEST_COSINE : float32 : 1.0e-6;

components :: (q: Quaternion) -> Vector4 {
    return .{q.x, q.y, q.z, q.w};
}

quaternion :: (v: Vector4) -> Quaternion {
    return .{v.x, v.y, v.z, v.w};
}

vector_part :: (q: Quaternion) -> Vector3 {
    return .{q.x, q.y, q.z};
}

xyz :: (v: Vector4) -> Vector3 {
    return .{v.x, v.y, v.z};
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

is_finite :: (q: Quaternion) -> bool {
    return is_finite(vector_part(q)) && Math.is_finite(q.w);
}

axes :: (rotation: Quaternion) -> Vector3, Vector3, Vector3 {
    matrix := rotation_matrix(rotation);
    return xyz(matrix.x_axis), xyz(matrix.y_axis), xyz(matrix.z_axis);
}

nearest_axes :: (a: Vector3, b: Vector3, c: Vector3) -> Vector3, Vector3, Vector3 {
    x, y, z: Vector3;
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

rotation_from_axes :: (x: Vector3, y: Vector3, z: Vector3) -> Quaternion {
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
