operator + :: (a: Matrix, b: Matrix) -> Matrix {
    return .{a.x_axis + b.x_axis, a.y_axis + b.y_axis, a.z_axis + b.z_axis, a.offset + b.offset};
}

operator - :: (a: Matrix, b: Matrix) -> Matrix {
    return .{a.x_axis - b.x_axis, a.y_axis - b.y_axis, a.z_axis - b.z_axis, a.offset - b.offset};
}

operator * :: (matrix: Matrix, scalar: float32) -> Matrix #symmetric {
    return .{matrix.x_axis * scalar, matrix.y_axis * scalar, matrix.z_axis * scalar, matrix.offset * scalar};
}

operator * :: (a: Matrix, b: Matrix) -> Matrix {
    return .{apply(a, b.x_axis), apply(a, b.y_axis), apply(a, b.z_axis), apply(a, b.offset)};
}

apply :: (matrix: Matrix, v: Vector4) -> Vector4 {
    return matrix.x_axis * v.x + matrix.y_axis * v.y + matrix.z_axis * v.z + matrix.offset * v.w;
}

trace :: (matrix: Matrix) -> float32 {
    return matrix.x_axis.x + matrix.y_axis.y + matrix.z_axis.z + matrix.offset.w;
}

transpose :: (matrix: Matrix) -> Matrix {
    x, y, z, w := matrix.x_axis, matrix.y_axis, matrix.z_axis, matrix.offset;
    return .{.{x.x, y.x, z.x, w.x}, .{x.y, y.y, z.y, w.y}, .{x.z, y.z, z.z, w.z}, .{x.w, y.w, z.w, w.w}};
}

determinant :: (matrix: Matrix) -> float32 {
    return cast(float32) wide_determinant(minors(matrix.x_axis, matrix.y_axis), minors(matrix.z_axis, matrix.offset));
}

inverse_matrix :: (matrix: Matrix) -> Matrix, bool {
    rows := inverse_or_zero(matrix);
    return if_invertible(transpose(.{narrow(rows[0]), narrow(rows[1]), narrow(rows[2]), narrow(rows[3])}));
}

translation_matrix :: (offset: Vector3) -> Matrix {
    return .{offset = .{offset.x, offset.y, offset.z, 1}};
}

scaling_matrix :: (factors: Vector3) -> Matrix {
    return .{x_axis = .{factors.x, 0, 0, 0}, y_axis = .{0, factors.y, 0, 0}, z_axis = .{0, 0, factors.z, 0}};
}

frustum_matrix :: (left: float32, right: float32, bottom: float32, top: float32, near: float32, far: float32) -> Matrix, bool {
    return wide_frustum(left, right, bottom, top, near, far);
}

perspective_matrix :: (fov_y: float32, aspect: float32, near: float32, far: float32) -> Matrix, bool {
    if fov_y <= 0 || fov_y >= Math.PI return .{}, false;
    height := near * Math.tan(cast(float64) fov_y / 2);
    width := height * aspect;
    return wide_frustum(-width, width, -height, height, near, far);
}

orthographic_matrix :: (left: float32, right: float32, bottom: float32, top: float32, near: float32, far: float32) -> Matrix, bool {
    width := cast(float64) right - left;
    height := cast(float64) top - bottom;
    depth := cast(float64) far - near;
    return if_invertible(.{
        x_axis = .{cast(float32) (2 / width), 0, 0, 0},
        y_axis = .{0, cast(float32) (2 / height), 0, 0},
        z_axis = .{0, 0, cast(float32) (-2 / depth), 0},
        offset = .{cast(float32) (-(cast(float64) right + left) / width),
                   cast(float32) (-(cast(float64) top + bottom) / height),
                   cast(float32) (-(cast(float64) far + near) / depth), 1}
    });
}

look_at_matrix :: (eye: Vector3, target: Vector3, up: Vector3) -> Matrix, bool {
    backward, upward := orthonormalize(eye - target, up);
    right := cross(upward, backward);
    return if_invertible(.{
        .{right.x, upward.x, backward.x, 0},
        .{right.y, upward.y, backward.y, 0},
        .{right.z, upward.z, backward.z, 0},
        .{-dot(right, eye), -dot(upward, eye), -dot(backward, eye), 1}
    });
}

unproject :: (point: Vector3, projection: Matrix, view: Matrix) -> Vector3, bool {
    view_point := map(inverse_or_zero(projection), .[point.x, point.y, point.z, 1]);
    world := map(inverse_or_zero(view), view_point);
    result := Vector3.{cast(float32) (world[0] / world[3]), cast(float32) (world[1] / world[3]), cast(float32) (world[2] / world[3])};
    if !is_finite(result.x) || !is_finite(result.y) || !is_finite(result.z) return .{}, false;
    return result, true;
}

#scope_file

Math :: #import "Math";
is_finite :: Math.is_finite;

DETERMINANT_ROUNDING : float64 : 1.0e-15;

minors :: (a: Vector4, b: Vector4) -> [6] float64 {
    minor :: (a0: float64, a1: float64, b0: float64, b1: float64) -> float64 {
        return a0 * b1 - a1 * b0;
    }
    return .[minor(a.x, a.y, b.x, b.y), minor(a.x, a.z, b.x, b.z), minor(a.x, a.w, b.x, b.w),
             minor(a.y, a.z, b.y, b.z), minor(a.y, a.w, b.y, b.w), minor(a.z, a.w, b.z, b.w)];
}

wide_determinant :: (first: [6] float64, last: [6] float64) -> float64, invertible: bool {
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

inverse_or_zero :: (matrix: Matrix) -> [4][4] float64 {
    first := minors(matrix.x_axis, matrix.y_axis);
    last := minors(matrix.z_axis, matrix.offset);
    determinant, invertible := wide_determinant(first, last);
    rows: [4][4] float64;
    if !invertible return rows;
    return .[cofactors(matrix.y_axis, last, determinant), cofactors(matrix.x_axis, last, -determinant),
             cofactors(matrix.offset, first, determinant), cofactors(matrix.z_axis, first, -determinant)];
}

cofactors :: (v: Vector4, minors: [6] float64, determinant: float64) -> [4] float64 {
    return .[(v.y * minors[5] - v.z * minors[4] + v.w * minors[3]) / determinant,
             (-v.x * minors[5] + v.z * minors[2] - v.w * minors[1]) / determinant,
             (v.x * minors[4] - v.y * minors[2] + v.w * minors[0]) / determinant,
             (-v.x * minors[3] + v.y * minors[1] - v.z * minors[0]) / determinant];
}

narrow :: (v: [4] float64) -> Vector4 {
    return .{cast(float32) v[0], cast(float32) v[1], cast(float32) v[2], cast(float32) v[3]};
}

map :: (rows: [4][4] float64, v: [4] float64) -> [4] float64 {
    result: [4] float64;
    for row, index: rows {
        for row result[index] += it * v[it_index];
    }
    return result;
}

if_invertible :: (matrix: Matrix) -> Matrix, bool {
    _, invertible := wide_determinant(minors(matrix.x_axis, matrix.y_axis), minors(matrix.z_axis, matrix.offset));
    if !invertible return .{}, false;
    return matrix, true;
}

wide_frustum :: (left: float64, right: float64, bottom: float64, top: float64, near: float64, far: float64) -> Matrix, bool {
    width := right - left;
    height := top - bottom;
    depth := far - near;
    return if_invertible(.{
        x_axis = .{cast(float32) (2 * near / width), 0, 0, 0},
        y_axis = .{0, cast(float32) (2 * near / height), 0, 0},
        z_axis = .{cast(float32) ((right + left) / width), cast(float32) ((top + bottom) / height),
                   cast(float32) (-(far + near) / depth), -1},
        offset = .{0, 0, cast(float32) (-2 * far * near / depth), 0}
    });
}
