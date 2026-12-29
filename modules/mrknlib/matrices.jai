transpose :: Math.transpose;

matrix_identity :: () -> Matrix {
    return Math.Matrix4_Identity;
}

matrix_multiply :: (left: Matrix, right: Matrix) -> Matrix {
    return right * left;
}

matrix_trace :: (mat: Matrix) -> float32 {
    return mat._11 + mat._22 + mat._33 + mat._44;
}

matrix_determinant :: (mat: Matrix) -> float32 {
    columns := transpose(mat).v;
    return cast(float32) wide_determinant(minors(columns[0], columns[1]), minors(columns[2], columns[3]));
}

matrix_invert :: (mat: Matrix) -> Matrix, bool {
    inverse: Matrix;
    for row, index: inverse_or_zero(mat) inverse.v[index] = narrow(row);
    return if_invertible(inverse);
}

matrix_translate :: (x: float32, y: float32, z: float32) -> Matrix {
    return .{
        1, 0, 0, x,
        0, 1, 0, y,
        0, 0, 1, z,
        0, 0, 0, 1
    };
}

matrix_scale :: (x: float32, y: float32, z: float32) -> Matrix {
    return .{_11 = x, _22 = y, _33 = z, _44 = 1};
}

matrix_frustum :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool {
    width := right - left;
    height := top - bottom;
    depth := far_plane - near_plane;
    return if_invertible(.{
        _11 = cast(float32) (2 * near_plane / width),
        _22 = cast(float32) (2 * near_plane / height),
        _13 = cast(float32) ((right + left) / width),
        _23 = cast(float32) ((top + bottom) / height),
        _33 = cast(float32) (-(far_plane + near_plane) / depth),
        _43 = -1,
        _34 = cast(float32) (-2 * far_plane * near_plane / depth)
    });
}

matrix_perspective :: (fov_y: float64, aspect: float64, near_plane: float64, far_plane: float64) -> Matrix, bool {
    if fov_y <= 0 || fov_y >= Math.PI64 return matrix_identity(), false;
    height := near_plane * Math.tan(fov_y / 2);
    width := height * aspect;
    return matrix_frustum(-width, width, -height, height, near_plane, far_plane);
}

matrix_ortho :: (left: float64, right: float64, bottom: float64, top: float64, near_plane: float64, far_plane: float64) -> Matrix, bool {
    width := right - left;
    height := top - bottom;
    depth := far_plane - near_plane;
    return if_invertible(.{
        _11 = cast(float32) (2 / width),
        _22 = cast(float32) (2 / height),
        _33 = cast(float32) (-2 / depth),
        _14 = cast(float32) (-(right + left) / width),
        _24 = cast(float32) (-(top + bottom) / height),
        _34 = cast(float32) (-(far_plane + near_plane) / depth),
        _44 = 1
    });
}

matrix_look_at :: (eye: Vector3, target: Vector3, up: Vector3) -> Matrix, bool {
    backward, upward := orthonormalize(eye - target, up);
    right := cross(upward, backward);
    return if_invertible(.{
        right.x,    right.y,    right.z,    -dot(right, eye),
        upward.x,   upward.y,   upward.z,   -dot(upward, eye),
        backward.x, backward.y, backward.z, -dot(backward, eye),
        0,          0,          0,          1
    });
}

vector2_transform :: (v: Vector2, mat: Matrix) -> Vector2 {
    moved := vector3_transform(.{v.x, v.y, 0}, mat);
    return .{moved.x, moved.y};
}

vector3_transform :: (v: Vector3, mat: Matrix) -> Vector3 {
    moved := mat * Vector4.{v.x, v.y, v.z, 1};
    return .{moved.x, moved.y, moved.z};
}

vector3_unproject :: (source: Vector3, projection: Matrix, view: Matrix) -> Vector3, bool {
    view_point := map(inverse_or_zero(projection), .[source.x, source.y, source.z, 1]);
    world := map(inverse_or_zero(view), view_point);
    result := Vector3.{cast(float32) (world[0] / world[3]), cast(float32) (world[1] / world[3]), cast(float32) (world[2] / world[3])};
    if !is_finite(result.x) || !is_finite(result.y) || !is_finite(result.z) return .{}, false;
    return result, true;
}

#scope_file

Math :: #import "Math";
is_finite :: Math.is_finite;

DETERMINANT_ROUNDING : float64 : 1.0e-15;

minors :: inline (a: Vector4, b: Vector4) -> [6] float64 {
    minor :: inline (a0: float64, a1: float64, b0: float64, b1: float64) -> float64 {
        return a0 * b1 - a1 * b0;
    }
    return .[minor(a.x, a.y, b.x, b.y), minor(a.x, a.z, b.x, b.z), minor(a.x, a.w, b.x, b.w),
             minor(a.y, a.z, b.y, b.z), minor(a.y, a.w, b.y, b.w), minor(a.z, a.w, b.z, b.w)];
}

wide_determinant :: inline (first: [6] float64, last: [6] float64) -> float64, invertible: bool {
    terms := float64.[first[0] * last[5], -first[1] * last[4], first[2] * last[3],
                      first[3] * last[2], -first[4] * last[1], first[5] * last[0]];
    determinant: float64;
    magnitude: float64;
    for terms {
        determinant += it;
        magnitude += Math.abs(it);
    }
    return determinant, Math.abs(determinant) > DETERMINANT_ROUNDING * magnitude;
}

inverse_or_zero :: inline (matrix: Matrix) -> [4][4] float64 {
    columns := transpose(matrix).v;
    first := minors(columns[0], columns[1]);
    last := minors(columns[2], columns[3]);
    determinant, invertible := wide_determinant(first, last);
    rows: [4][4] float64;
    if !invertible return rows;
    return .[cofactors(columns[1], last, determinant), cofactors(columns[0], last, -determinant),
             cofactors(columns[3], first, determinant), cofactors(columns[2], first, -determinant)];
}

cofactors :: inline (v: Vector4, minors: [6] float64, determinant: float64) -> [4] float64 {
    return .[(v.y * minors[5] - v.z * minors[4] + v.w * minors[3]) / determinant,
             (-v.x * minors[5] + v.z * minors[2] - v.w * minors[1]) / determinant,
             (v.x * minors[4] - v.y * minors[2] + v.w * minors[0]) / determinant,
             (-v.x * minors[3] + v.y * minors[1] - v.z * minors[0]) / determinant];
}

narrow :: inline (v: [4] float64) -> Vector4 {
    return .{cast(float32) v[0], cast(float32) v[1], cast(float32) v[2], cast(float32) v[3]};
}

map :: (rows: [4][4] float64, v: [4] float64) -> [4] float64 {
    result: [4] float64;
    for row, index: rows {
        for row result[index] += it * v[it_index];
    }
    return result;
}

if_invertible :: inline (matrix: Matrix) -> Matrix, bool {
    columns := transpose(matrix).v;
    _, invertible := wide_determinant(minors(columns[0], columns[1]), minors(columns[2], columns[3]));
    if !invertible return matrix_identity(), false;
    return matrix, true;
}
