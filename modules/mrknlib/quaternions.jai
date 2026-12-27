operator / :: (a: Quaternion, b: Quaternion) -> Quaternion { return .{a.x / b.x, a.y / b.y, a.z / b.z, a.w / b.w}; }
operator + :: (q: Quaternion, scalar: float32) -> Quaternion #symmetric { return .{q.x + scalar, q.y + scalar, q.z + scalar, q.w + scalar}; }
operator - :: (q: Quaternion, scalar: float32) -> Quaternion { return .{q.x - scalar, q.y - scalar, q.z - scalar, q.w - scalar}; }

nearly_equal :: (a: Quaternion, b: Quaternion, tolerance: float32 = 0.000001) -> bool {
    return nearly_equal(components(a), components(b), tolerance) || nearly_equal(components(a), components(-b), tolerance);
}

quaternion_normalize :: (q: Quaternion) -> Quaternion {
    return quaternion(normalize(components(q)));
}

quaternion_nlerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion {
    return quaternion_normalize(lerp(q1, q2, amount));
}

quaternion_slerp :: (q1: Quaternion, q2: Quaternion, amount: float32) -> Quaternion {
    from := quaternion_normalize(q1);
    to := quaternion_normalize(q2);
    if dot(from, to) < 0 to = -to;
    gap := length(to - from);
    if gap == 0 return from;

    angle := 2 * Math.atan2(cast(float64) gap, cast(float64) length(to + from));
    from_weight := Math.sin((1 - cast(float64) amount) * angle) / Math.sin(angle);
    to_weight := Math.sin(amount * angle) / Math.sin(angle);
    return quaternion_normalize(from * cast(float32) from_weight + to * cast(float32) to_weight);
}

vector3_rotate_by_quaternion :: (v: Vector3, q: Quaternion) -> Vector3 {
    axis := vector_part(q);
    w := q.w;
    return axis * (2 * dot(axis, v)) + v * (w * w - length_squared(axis)) + cross(axis, v) * (2 * w);
}

quaternion_cubic_hermite_spline :: (q1: Quaternion, out_tangent1: Quaternion, q2: Quaternion, in_tangent2: Quaternion, t: float32) -> Quaternion {
    point := cubic_hermite(components(q1), components(out_tangent1), components(q2), components(in_tangent2), t);
    return quaternion(normalize(point));
}

quaternion_transform :: (q: Quaternion, mat: Matrix) -> Quaternion {
    return quaternion(mat * components(q));
}

quaternion_invert :: (q: Quaternion) -> Quaternion, bool {
    x, y, z, w: float64 = q.x, q.y, q.z, q.w;
    length_squared := x * x + y * y + z * z + w * w;
    result := Quaternion.{cast(float32) (-x / length_squared), cast(float32) (-y / length_squared),
                          cast(float32) (-z / length_squared), cast(float32) (w / length_squared)};
    if !is_finite(result) return .{}, false;
    return result, true;
}

quaternion_from_axis_angle :: (axis: Vector3, angle: float32) -> Quaternion {
    if length(axis) == 0 return .{};
    half_turn := normalize(axis) * Math.sin(angle / 2);
    return .{half_turn.x, half_turn.y, half_turn.z, Math.cos(angle / 2)};
}

quaternion_from_vector3_to_vector3 :: (from: Vector3, to: Vector3) -> Quaternion {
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

quaternion_from_euler :: (pitch: float32, yaw: float32, roll: float32) -> Quaternion {
    return quaternion_from_axis_angle(Z, roll) * quaternion_from_axis_angle(Y, yaw) * quaternion_from_axis_angle(X, pitch);
}

quaternion_from_matrix :: (mat: Matrix) -> Quaternion {
    _, rotation := matrix_decompose(mat);
    return rotation;
}

quaternion_to_axis_angle :: (q: Quaternion) -> axis: Vector3, angle: float32 {
    unit := normalize(q);
    sine := length(vector_part(unit));
    if sine == 0 return X, ifx q.w < 0 then cast(float32) Math.TAU else 0;
    return normalize(vector_part(q)), 2 * Math.atan2(sine, unit.w);
}

quaternion_to_euler :: (q: Quaternion) -> Vector3 {
    x_axis, y_axis, z_axis := axes(normalize(q));
    cosine_y := Math.sqrt(y_axis.z * y_axis.z + z_axis.z * z_axis.z);
    x := ifx cosine_y < SMALLEST_COSINE then cast(float32) 0 else Math.atan2(y_axis.z, z_axis.z);
    y := Math.atan2(-x_axis.z, cosine_y);
    y_axis_before_x := y_axis * Math.cos(x) - z_axis * Math.sin(x);
    z := Math.atan2(-y_axis_before_x.x, y_axis_before_x.y);
    return .{x, y, z};
}

quaternion_to_matrix :: (q: Quaternion) -> Matrix {
    x, y, z, w := q.x, q.y, q.z, q.w;
    return .{
        1 - 2 * (y * y + z * z), 2 * (x * y - w * z),     2 * (x * z + w * y),     0,
        2 * (x * y + w * z),     1 - 2 * (x * x + z * z), 2 * (y * z - w * x),     0,
        2 * (x * z - w * y),     2 * (y * z + w * x),     1 - 2 * (x * x + y * y), 0,
        0,                       0,                       0,                       1
    };
}

matrix_rotate :: (axis: Vector3, angle: float32) -> Matrix {
    return quaternion_to_matrix(quaternion_from_axis_angle(axis, angle));
}

matrix_rotate_x :: (angle: float32) -> Matrix { return matrix_rotate(X, angle); }
matrix_rotate_y :: (angle: float32) -> Matrix { return matrix_rotate(Y, angle); }
matrix_rotate_z :: (angle: float32) -> Matrix { return matrix_rotate(Z, angle); }

matrix_rotate_xyz :: (angle: Vector3) -> Matrix {
    return matrix_rotate_x(angle.x) * matrix_rotate_y(angle.y) * matrix_rotate_z(angle.z);
}

matrix_rotate_zyx :: (angle: Vector3) -> Matrix {
    return quaternion_to_matrix(quaternion_from_euler(angle.x, angle.y, angle.z));
}

matrix_compose :: (translation: Vector3, rotation: Quaternion, scale: Vector3) -> Matrix {
    x := vector3_rotate_by_quaternion(X * scale.x, rotation);
    y := vector3_rotate_by_quaternion(Y * scale.y, rotation);
    z := vector3_rotate_by_quaternion(Z * scale.z, rotation);
    return .{
        x.x, y.x, z.x, translation.x,
        x.y, y.y, z.y, translation.y,
        x.z, y.z, z.z, translation.z,
        0,   0,   0,   1
    };
}

matrix_decompose :: (mat: Matrix) -> translation: Vector3, rotation: Quaternion, scale: Vector3, ok: bool {
    a, b, c := first_columns(mat);
    x, y, z := nearest_axes(a, b, c);
    if dot(c, z) < 0 {
        x = -x;
        y = -y;
    }
    translation := Vector3.{mat._14, mat._24, mat._34};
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

first_columns :: (mat: Matrix) -> Vector3, Vector3, Vector3 {
    return .{mat._11, mat._21, mat._31}, .{mat._12, mat._22, mat._32}, .{mat._13, mat._23, mat._33};
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

is_finite :: (q: Quaternion) -> bool {
    return is_finite(vector_part(q)) && Math.is_finite(q.w);
}

axes :: (rotation: Quaternion) -> Vector3, Vector3, Vector3 {
    return first_columns(quaternion_to_matrix(rotation));
}

nearest_axes :: (a: Vector3, b: Vector3, c: Vector3) -> Vector3, Vector3, Vector3 {
    x, y, z: Vector3;
    x, y = orthonormalize(a, b);
    if length(y) != 0 return x, y, cross(x, y);
    x, z = orthonormalize(a, c);
    if length(z) != 0 return x, cross(z, x), z;
    y, z = orthonormalize(b, c);
    if length(z) != 0 return cross(y, z), y, z;
    if length(a) != 0 return axes(quaternion_from_vector3_to_vector3(X, a));
    if length(b) != 0 return axes(quaternion_from_vector3_to_vector3(Y, b));
    return axes(quaternion_from_vector3_to_vector3(Z, c));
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
