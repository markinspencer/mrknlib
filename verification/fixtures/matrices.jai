#import "Basic";
#import "Math";
#import "mrknlib";
mrknlib :: #import "mrknlib";

Rotation :: mrknlib.Quaternion;

QUARTER_TURN : float32 : 1.5707963;
HALF_ROOT : float32 : 0.70710677;
HUGE : float32 : 3.0e38;
SUBNORMAL :: cast(float32) 1.0e-39;
X_AXIS :: Vector3.{1, 0, 0};
Y_AXIS :: Vector3.{0, 1, 0};
Z_AXIS :: Vector3.{0, 0, 1};
QUARTER_ABOUT_X :: Rotation.{HALF_ROOT, 0, 0, HALF_ROOT};
QUARTER_ABOUT_Y :: Rotation.{0, HALF_ROOT, 0, HALF_ROOT};
QUARTER_ABOUT_Z :: Rotation.{0, 0, HALF_ROOT, HALF_ROOT};
DEPENDENT_AFTER_ROUNDING :: #run from_columns(.{1998096, 3485717, 3282663, 1547033}, .{2551705, 3533025, 2988325, 3624462},
                                              .{3436271, 1274848, 3540069, 1055231}, .{1113530, 5743894, 2730919, 4116264});
NOT_FINITE :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];

expect :: (name: string, condition: bool) {
    if condition return;
    print("FAIL %\n", name);
    exit(1);
}

expect :: (name: string, actual: [] float32, expected: [] float32, tolerance: float32) {
    for actual {
        allowed := tolerance * max(cast(float32) 1, abs(expected[it_index]));
        if abs(it - expected[it_index]) <= allowed continue;
        print("FAIL % expected %, got %\n", name, expected, actual);
        exit(1);
    }
}

expect :: (name: string, actual: float32, expected: float32, tolerance: float32 = 0.000002) {
    expect(name, float32.[actual], float32.[expected], tolerance);
}

expect :: (name: string, actual: Vector3, expected: Vector3, tolerance: float32 = 0.000002) {
    expect(name, float32.[actual.x, actual.y, actual.z], float32.[expected.x, expected.y, expected.z], tolerance);
}

expect :: (name: string, actual: Vector4, expected: Vector4) {
    expect(name, float32.[actual.x, actual.y, actual.z, actual.w],
        float32.[expected.x, expected.y, expected.z, expected.w], 0.000002);
}

expect :: (name: string, actual: Rotation, expected: Rotation, tolerance: float32 = 0.000002) {
    expect(name, float32.[actual.x, actual.y, actual.z, actual.w],
        float32.[expected.x, expected.y, expected.z, expected.w], tolerance);
}

expect :: (name: string, actual: Matrix, expected: Matrix) {
    expect(name, actual.floats, expected.floats, 0.000002);
}

expect_rejected :: (name: string, actual: Matrix, ok: bool) {
    expect(name, !ok);
    expect(name, actual.floats, float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], 0);
}

expect_rejected :: (name: string, actual: Vector3, ok: bool) {
    expect(name, !ok);
    expect(name, actual, .{0, 0, 0}, 0);
}

from_columns :: (x: Vector4, y: Vector4, z: Vector4, offset: Vector4) -> Matrix {
    return transpose(Matrix.{v = .[x, y, z, offset]});
}

with_entry :: (matrix: Matrix, index: int, value: float32) -> Matrix {
    result := matrix;
    result.floats[index] = value;
    return result;
}

with_component :: (v: Vector3, index: int, value: float32) -> Vector3 {
    result := v;
    (cast(*float32) *result)[index] = value;
    return result;
}

check_matrix_arithmetic :: () {
    a := from_columns(.{1, 2, 3, 4}, .{5, 6, 7, 8}, .{9, 10, 11, 12}, .{13, 14, 15, 16});
    b := from_columns(.{2, 0, 1, 0}, .{0, 3, 0, 1}, .{1, 0, 0, 2}, .{0, 1, 1, 0});
    twice := from_columns(.{2, 4, 6, 8}, .{10, 12, 14, 16}, .{18, 20, 22, 24}, .{26, 28, 30, 32});
    expect("matrix + matrix", a + b, from_columns(.{3, 2, 4, 4}, .{5, 9, 7, 9}, .{10, 10, 11, 14}, .{13, 15, 16, 16}));
    expect("matrix - matrix", a - b, from_columns(.{-1, 2, 2, 4}, .{5, 3, 7, 7}, .{8, 10, 11, 10}, .{13, 13, 14, 16}));
    expect("matrix * scalar", a * 2, twice);
    expect("scalar * matrix", 2 * a, twice);
    expect("a * b", a * b, from_columns(.{11, 14, 17, 20}, .{28, 32, 36, 40}, .{27, 30, 33, 36}, .{14, 16, 18, 20}));
    expect("b * a", b * a, from_columns(.{5, 10, 5, 8}, .{17, 26, 13, 20}, .{29, 42, 21, 32}, .{41, 58, 29, 44}));
    expect("matrix applied to four components", a * Vector4.{1, 2, 3, 4}, .{90, 100, 110, 120});
    expect("quaternion_transform", quaternion_transform(.{1, 2, 3, 4}, a), .{90, 100, 110, 120});
    expect("trace", matrix_trace(a), 34);
    expect("transpose", transpose(a), from_columns(.{1, 5, 9, 13}, .{2, 6, 10, 14}, .{3, 7, 11, 15}, .{4, 8, 12, 16}));
    print("Matrix arithmetic\n");
}

check_inverse :: () {
    a := from_columns(.{1, 3, -1, 1}, .{2, 7, 1, 1}, .{-1, -1, 8, -1}, .{1, 1, -4, 10});
    a_inverse := from_columns(.{537, -215, 82, -24}, .{-157, 63, -24, 7}, .{45, -18, 7, -2}, .{-20, 8, -3, 1});
    expect("determinant of the scale 2, 3, 4", matrix_determinant(matrix_scale(2, 3, 4)), 24);
    expect("dense determinant", matrix_determinant(a), 1);
    expect("determinant after a column swap", matrix_determinant(from_columns(.{2, 7, 1, 1}, .{1, 3, -1, 1}, .{-1, -1, 8, -1}, .{1, 1, -4, 10})), -1);
    expect("determinant with an extreme partial product", matrix_determinant(matrix_scale(2.0e-38, 4.0e19, 1.0e19)), 8);

    result, ok := matrix_invert(a);
    expect("inverse accepts a dense matrix", ok);
    expect("dense inverse", result, a_inverse);
    result, ok = matrix_invert(a_inverse);
    expect("inverse accepts the inverse", ok);
    expect("inverse of the inverse", result, a);
    result, ok = matrix_invert(from_columns(.{1, 0, 1, 0}, .{0, 1, 0, 0}, .{1, 0, 4097.0 / 4096, 0}, .{0, 0, 0, 1}));
    expect("inverse accepts nearly parallel columns", ok);
    expect("nearly parallel inverse", result, from_columns(.{4097, 0, -4096, 0}, .{0, 1, 0, 0}, .{-4096, 0, 4096, 0}, .{0, 0, 0, 1}));
    result, ok = matrix_invert(from_columns(.{8388608, 0, 8388609, 0}, .{0, 1, 0, 0}, .{8388607, 0, 8388608, 0}, .{0, 0, 0, 1}));
    expect("inverse accepts large neighboring entries", ok);
    expect("large neighboring entries inverse", result,
        from_columns(.{8388608, 0, -8388609, 0}, .{0, 1, 0, 0}, .{-8388607, 0, 8388608, 0}, .{0, 0, 0, 1}));
    for scale: float32.[1.0e-24, 1.0e24] {
        result, ok = matrix_invert(matrix_scale(scale, scale, scale));
        expect("inverse accepts an extreme scale", ok);
        expect("extreme scale inverse", vector3_transform(.{scale, -scale, 2 * scale}, result), .{1, -1, 2});
    }

    result, ok = matrix_invert(from_columns(.{1, 2, 3, 4}, .{5, 6, 7, 8}, .{9, 10, 11, 12}, .{13, 14, 15, 16}));
    expect_rejected("inverse rejects dependent columns", result, ok);
    result, ok = matrix_invert(DEPENDENT_AFTER_ROUNDING);
    expect_rejected("inverse rejects dependent columns that round", result, ok);
    result, ok = matrix_invert(from_columns(.{8698591, 7032903, 0, 0}, .{15557571, 12578461, 0, 0}, .{0, 0, 1, 0}, .{0, 0, 0, 1}));
    expect_rejected("inverse rejects a singular rounded result", result, ok);
    result, ok = matrix_invert(matrix_scale(2, 0, 2));
    expect_rejected("inverse rejects a zero scale", result, ok);

    for index: 0..15 {
        for bad: NOT_FINITE {
            result, ok = matrix_invert(with_entry(a, index, bad));
            expect_rejected("inverse rejects one non-finite entry", result, ok);
        }
        row, column := index / 4, index % 4;
        source := with_entry(matrix_identity(), index, SUBNORMAL);
        if row != column {
            source = with_entry(with_entry(matrix_identity(), row * 5, 1.0e-20), column * 5, 1.0e-20);
            source = with_entry(source, index, 0.04);
        }
        result, ok = matrix_invert(source);
        expect_rejected("inverse rejects one entry past float32", result, ok);
    }
    print("Determinants and inverses\n");
}

check_builders :: () {
    v := Vector3.{1, 2, 3};
    expect("matrix_translate", matrix_translate(7, 5, 1), from_columns(.{1, 0, 0, 0}, .{0, 1, 0, 0}, .{0, 0, 1, 0}, .{7, 5, 1, 1}));
    expect("matrix_scale", matrix_scale(2, -3, 4), from_columns(.{2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, 4, 0}, .{0, 0, 0, 1}));
    expect("turn about x", vector3_transform(v, matrix_rotate(X_AXIS, QUARTER_TURN)), .{1, -3, 2});
    expect("turn about y", vector3_transform(v, matrix_rotate(Y_AXIS, QUARTER_TURN)), .{3, 2, -1});
    expect("turn about z", vector3_transform(v, matrix_rotate(Z_AXIS, QUARTER_TURN)), .{-2, 1, 3});
    expect("small turn about z", vector3_transform(X_AXIS, matrix_rotate(Z_AXIS, QUARTER_TURN / 3)), .{0.8660254, 0.5, 0});
    expect("long axis", vector3_transform(v, matrix_rotate(.{0, 0, 5}, QUARTER_TURN)), .{-2, 1, 3});
    expect("diagonal axis", vector3_transform(v, matrix_rotate(.{1, 1, 1}, 2.0943952)), .{3, 1, 2});
    expect("zero axis", matrix_rotate(.{0, 0, 0}, QUARTER_TURN), matrix_identity());

    turn := matrix_rotate(Z_AXIS, QUARTER_TURN);
    shift := matrix_translate(7, 5, 1);
    expect("shift * turn", vector3_transform(.{2, -3, 4}, shift * turn), .{10, 7, 5});
    expect("turn * shift", vector3_transform(.{2, -3, 4}, turn * shift), .{-2, 9, 5});

    expect("matrix_multiply applies the left matrix first", vector3_transform(.{2, -3, 4}, matrix_multiply(turn, shift)), .{10, 7, 5});

    expect("matrix_rotate_x", vector3_transform(v, matrix_rotate_x(QUARTER_TURN)), .{1, -3, 2});
    expect("matrix_rotate_y", vector3_transform(v, matrix_rotate_y(QUARTER_TURN)), .{3, 2, -1});
    expect("matrix_rotate_z", vector3_transform(v, matrix_rotate_z(QUARTER_TURN)), .{-2, 1, 3});
    expect("matrix_rotate_xyz", vector3_transform(v, matrix_rotate_xyz(.{QUARTER_TURN, QUARTER_TURN, QUARTER_TURN})), .{3, -2, 1});
    expect("matrix_rotate_xyz without y", vector3_transform(v, matrix_rotate_xyz(.{QUARTER_TURN, 0, 2 * QUARTER_TURN})), .{-1, -3, -2});
    expect("matrix_rotate_zyx", vector3_transform(v, matrix_rotate_zyx(.{QUARTER_TURN, QUARTER_TURN, QUARTER_TURN})), .{3, 2, -1});
    expect("matrix_rotate_zyx without y", vector3_transform(v, matrix_rotate_zyx(.{QUARTER_TURN, 0, 2 * QUARTER_TURN})), .{-1, 3, 2});
    print("Matrix builders and order\n");
}

check_projections :: () {
    result, ok := matrix_frustum(-1, 3, -3, 1, 1, 3);
    expect("matrix_frustum accepts six bounds", ok);
    expect("matrix_frustum", result, from_columns(.{0.5, 0, 0, 0}, .{0, 0.5, 0, 0}, .{0.5, -0.5, -2, -1}, .{0, 0, -3, 0}));
    expect("frustum near corner", result * Vector4.{-1, -3, -1, 1}, .{-1, -1, -1, 1});
    expect("frustum far corner", result * Vector4.{9, 3, -3, 1}, .{3, 3, 3, 3});
    result, ok = matrix_perspective(QUARTER_TURN, 2, 1, 3);
    expect("matrix_perspective accepts a quarter turn", ok);
    expect("matrix_perspective", result, from_columns(.{0.5, 0, 0, 0}, .{0, 1, 0, 0}, .{0, 0, -2, -1}, .{0, 0, -3, 0}));
    result, ok = matrix_ortho(-2, 6, 1, 5, 1, 3);
    expect("matrix_ortho accepts six bounds", ok);
    expect("matrix_ortho", result, from_columns(.{0.25, 0, 0, 0}, .{0, 0.5, 0, 0}, .{0, 0, -1, 0}, .{-0.5, -1.5, -2, 1}));

    for bounds: ([6] float32).[.[2, 2, -1, 1, 1, 3], .[-1, 1, 2, 2, 1, 3], .[-1, 1, -1, 1, 2, 2]] {
        result, ok = matrix_frustum(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("matrix_frustum rejects an empty range", result, ok);
        result, ok = matrix_ortho(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("matrix_ortho rejects an empty range", result, ok);
    }
    for bad: NOT_FINITE for index: 0..5 {
        bounds := float32.[-1, 1, -1, 1, 1, 3];
        bounds[index] = bad;
        result, ok = matrix_frustum(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("matrix_frustum rejects one non-finite bound", result, ok);
        result, ok = matrix_ortho(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("matrix_ortho rejects one non-finite bound", result, ok);
        if index < 4 {
            lens := float32.[1, 1, 1, 3];
            lens[index] = bad;
            result, ok = matrix_perspective(lens[0], lens[1], lens[2], lens[3]);
            expect_rejected("matrix_perspective rejects one non-finite input", result, ok);
        }
    }
    result, ok = matrix_frustum(-1, 1, -1, 1, 0, 3);
    expect_rejected("matrix_frustum rejects a zero near distance", result, ok);
    result, ok = matrix_frustum(-2.0e-38, 2.0e-38, -1, 1, 10, 30);
    expect_rejected("matrix_frustum rejects an x scale past float32", result, ok);
    result, ok = matrix_frustum(-1, 1, -2.0e-38, 2.0e-38, 10, 30);
    expect_rejected("matrix_frustum rejects a y scale past float32", result, ok);
    result, ok = matrix_frustum(-HUGE, HUGE, -HUGE, HUGE, 2.0e38, HUGE);
    expect_rejected("matrix_frustum rejects a depth offset past float32", result, ok);
    result, ok = matrix_ortho(-SUBNORMAL, SUBNORMAL, -1, 1, -1, 1);
    expect_rejected("matrix_ortho rejects an x scale past float32", result, ok);
    result, ok = matrix_ortho(-1, 1, -SUBNORMAL, SUBNORMAL, -1, 1);
    expect_rejected("matrix_ortho rejects a y scale past float32", result, ok);
    result, ok = matrix_ortho(-1, 1, -1, 1, -SUBNORMAL, SUBNORMAL);
    expect_rejected("matrix_ortho rejects a z scale past float32", result, ok);
    for fov: float32.[-1, 0, PI, 4] {
        result, ok = matrix_perspective(fov, 1, 1, 3);
        expect_rejected("matrix_perspective rejects a field of view outside 0 to pi", result, ok);
    }
    result, ok = matrix_perspective(1, 0, 1, 3);
    expect_rejected("matrix_perspective rejects a zero aspect", result, ok);
    print("Projections\n");
}

check_views :: () {
    v := Vector3.{4, 6, -1};
    result, ok := matrix_look_at(.{1, 2, 3}, .{1, 2, 0}, Y_AXIS);
    expect("matrix_look_at accepts a view", ok);
    expect("matrix_look_at along -z", result, from_columns(.{1, 0, 0, 0}, .{0, 1, 0, 0}, .{0, 0, 1, 0}, .{-1, -2, -3, 1}));
    result, ok = matrix_look_at(.{5, 0, 0}, .{0, 0, 0}, .{3, 1, 0});
    expect("matrix_look_at accepts a slanted up", ok);
    expect("matrix_look_at along -x", vector3_transform(v, result), .{1, 6, -1});
    expect("matrix_look_at rolled", vector3_transform(v, matrix_look_at(.{0, 0, 5}, .{0, 0, 0}, X_AXIS)), .{-6, 4, -6});

    result, ok = matrix_look_at(v, v, Y_AXIS);
    expect_rejected("matrix_look_at rejects the same point", result, ok);
    result, ok = matrix_look_at(v, .{}, .{});
    expect_rejected("matrix_look_at rejects a zero up", result, ok);
    result, ok = matrix_look_at(v, .{}, v * -2);
    expect_rejected("matrix_look_at rejects a parallel up", result, ok);
    for bad: NOT_FINITE for index: 0..2 {
        result, ok = matrix_look_at(with_component(v, index, bad), .{}, Y_AXIS);
        expect_rejected("matrix_look_at rejects one non-finite eye component", result, ok);
        result, ok = matrix_look_at(v, with_component(.{}, index, bad), Y_AXIS);
        expect_rejected("matrix_look_at rejects one non-finite target component", result, ok);
        result, ok = matrix_look_at(v, .{}, with_component(Y_AXIS, index, bad));
        expect_rejected("matrix_look_at rejects one non-finite up component", result, ok);
    }
    far := Vector3.{HUGE, HUGE, 0};
    result, ok = matrix_look_at(far, .{2.8e38, 3.2e38, 0}, Z_AXIS);
    expect_rejected("matrix_look_at rejects an x offset past float32", result, ok);
    result, ok = matrix_look_at(far, .{2.8e38, 3.2e38, 0}, .{1, 1, 0});
    expect_rejected("matrix_look_at rejects a y offset past float32", result, ok);
    result, ok = matrix_look_at(far, .{}, Z_AXIS);
    expect_rejected("matrix_look_at rejects a z offset past float32", result, ok);

    projection := matrix_perspective(QUARTER_TURN, 2, 1, 3);
    view := matrix_look_at(.{5, 0, 0}, .{0, 0, 0}, Y_AXIS);
    world:, ok = vector3_unproject(.{0.25, -0.5, 0.5}, projection, view);
    expect("vector3_unproject accepts a point in view", ok);
    expect("vector3_unproject", world, .{3, -1, -1});
    world, ok = vector3_unproject(.{0, 0, 2}, projection, view);
    expect_rejected("vector3_unproject rejects a point at infinity", world, ok);
    for Matrix.[matrix_scale(1, 1, 0), DEPENDENT_AFTER_ROUNDING] {
        world, ok = vector3_unproject(.{0, 0, 0}, it, view);
        expect_rejected("vector3_unproject rejects a singular projection", world, ok);
        world, ok = vector3_unproject(.{0, 0, 0}, projection, it);
        expect_rejected("vector3_unproject rejects a singular view", world, ok);
    }
    for index: 0..2 {
        factors := with_component(.{1, 1, 1}, index, 2.0e-38);
        narrow_view := matrix_scale(factors.x, factors.y, factors.z);
        world, ok = vector3_unproject(.{10, 10, 10}, matrix_identity(), narrow_view);
        expect_rejected("vector3_unproject rejects one component past float32", world, ok);
        for bad: NOT_FINITE {
            world, ok = vector3_unproject(with_component(.{}, index, bad), projection, view);
            expect_rejected("vector3_unproject rejects one non-finite component", world, ok);
        }
    }
    print("Views and unprojection\n");
}

check_quaternion_arithmetic :: () {
    a := Rotation.{6, -8, 12, -24};
    b := Rotation.{2, 4, -3, 6};
    expect("quaternion + quaternion", a + b, .{8, -4, 9, -18});
    expect("quaternion - quaternion", a - b, .{4, -12, 15, -30});
    expect("quaternion / quaternion", a / b, .{3, -2, -4, -4});
    expect("quaternion + scalar", a + 3, .{9, -5, 15, -21});
    expect("scalar + quaternion", 3 + a, .{9, -5, 15, -21});
    expect("quaternion - scalar", a - 3, .{3, -11, 9, -27});
    expect("quaternion * scalar", a * 3, .{18, -24, 36, -72});
    expect("scalar * quaternion", 3 * a, .{18, -24, 36, -72});
    expect("-quaternion", -a, .{-6, 8, -12, 24});
    expect("quaternion * quaternion", a * b, .{-36, -102, 184, -88});
    expect("i * j", Rotation.{1, 0, 0, 0} * Rotation.{0, 1, 0, 0}, .{0, 0, 1, 0});
    expect("j * i", Rotation.{0, 1, 0, 0} * Rotation.{1, 0, 0, 0}, .{0, 0, -1, 0});
    expect("x turn before y turn", rotate(Vector3.{1, 2, 3}, QUARTER_ABOUT_Y * QUARTER_ABOUT_X), .{2, -3, -1});
    expect("y turn before x turn", rotate(Vector3.{1, 2, 3}, QUARTER_ABOUT_X * QUARTER_ABOUT_Y), .{3, 1, 2});

    expect("quaternion dot", dot(Rotation.{1, 2, 3, 4}, Rotation.{5, -6, 7, 8}), 46);
    expect("quaternion length", length(Rotation.{1, 2, 4, -10}), 11);
    expect("large quaternion length", length(Rotation.{0, 3.0e30, 0, 4.0e30}), 5.0e30);
    expect("quaternion normalize", normalize(Rotation.{2, 2, -2, 2}), .{0.5, 0.5, -0.5, 0.5});
    expect("large quaternion normalize", normalize(Rotation.{0, 3.0e30, 0, 4.0e30}), .{0, 0.6, 0, 0.8});
    expect("zero quaternion normalize", quaternion_normalize(Rotation.{w = 0}), .{0, 0, 0, 0});

    q := Rotation.{0.1, 0.5, 0.5, 0.7};
    expect("equal quaternions", nearly_equal(q, q));
    expect("opposite signs", nearly_equal(q, -q));
    expect("inside tolerance", nearly_equal(q, Rotation.{0.1000005, 0.5, 0.5, 0.7}));
    expect("opposite signs inside tolerance", nearly_equal(q, Rotation.{-0.1000005, -0.5, -0.5, -0.7}));
    expect("caller tolerance", nearly_equal(q, Rotation.{0.15, 0.5, 0.5, 0.7}, 0.1));
    expect("opposite signs with a caller tolerance", nearly_equal(q, Rotation.{-0.15, -0.5, -0.5, -0.7}, 0.1));
    for other: Rotation.[.{0.2, 0.5, 0.5, 0.7}, .{0.1, 0.6, 0.5, 0.7}, .{0.1, 0.5, 0.6, 0.7}, .{0.1, 0.5, 0.5, 0.8}] {
        expect("one different component", !nearly_equal(q, other));
        expect("one different component with opposite signs", !nearly_equal(q, -other));
    }
    expect("inverse rotation is different", !nearly_equal(q, Rotation.{-0.1, -0.5, -0.5, 0.7}));
    print("Quaternion arithmetic\n");
}

check_quaternion_inverse :: () {
    result, ok := quaternion_invert(QUARTER_ABOUT_Z);
    expect("quaternion_invert accepts a unit quaternion", ok);
    expect("unit quaternion inverse", result, .{0, 0, -HALF_ROOT, HALF_ROOT});
    result, ok = quaternion_invert(.{1, 2, 3, 4});
    expect("quaternion_invert accepts another length", ok);
    expect("quaternion inverse", result, .{-0.03333333, -0.06666667, -0.1, 0.13333333});
    result, ok = quaternion_invert(.{1.0e-25, 2.0e-25, 3.0e-25, 4.0e-25});
    expect("quaternion_invert accepts a tiny quaternion", ok);
    expect("tiny quaternion inverse", result * 1.0e-25, .{-0.03333333, -0.06666667, -0.1, 0.13333333});

    result, ok = quaternion_invert(.{w = 0});
    expect("quaternion_invert rejects zero", !ok);
    expect("rejected zero quaternion", result, .{}, 0);
    for index: 0..3 {
        for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, SUBNORMAL] {
            input := Rotation.{w = 0};
            (cast(*float32) *input)[index] = bad;
            result, ok = quaternion_invert(input);
            expect("quaternion_invert rejects one component without a finite inverse", !ok);
            expect("rejected quaternion", result, .{}, 0);
        }
    }
    print("Quaternion inverses\n");
}

check_blends :: () {
    identity := Rotation.{};
    expect("quaternion lerp", lerp(Rotation.{2, 10, -4, 0}, Rotation.{10, 2, 4, 8}, 0.25), .{4, 8, -2, 2});
    expect("quaternion lerp past the end", lerp(Rotation.{2, 10, -4, 0}, Rotation.{10, 2, 4, 8}, 2), .{18, -6, 12, 16});
    expect("quaternion_nlerp", quaternion_nlerp(identity, QUARTER_ABOUT_Z, 0.5), .{0, 0, 0.38268343, 0.9238795});

    third := Rotation.{0, 0, 0.25881904, 0.9659258};
    expect("slerp start", slerp(identity, QUARTER_ABOUT_Z, 0), identity);
    expect("slerp end", slerp(identity, QUARTER_ABOUT_Z, 1), QUARTER_ABOUT_Z);
    expect("slerp midpoint", slerp(identity, QUARTER_ABOUT_Z, 0.5), .{0, 0, 0.38268343, 0.9238795});
    expect("slerp third", slerp(identity, QUARTER_ABOUT_Z, 1.0 / 3), third);
    expect("slerp opposite signs", slerp(identity, -QUARTER_ABOUT_Z, 1.0 / 3), third);
    expect("slerp other lengths", quaternion_slerp(Rotation.{w = 2}, QUARTER_ABOUT_Z * 3, 1.0 / 3), third);
    expect("slerp past the end", slerp(identity, third, 2), .{0, 0, 0.5, 0.8660254});
    expect("slerp quarter of a small turn", slerp(identity, Rotation.{0, 0, 0.17364818, 0.9848077}, 0.25), .{0, 0, 0.043619387, 0.99904823});
    expect("slerp nearly equal", slerp(identity, Rotation.{0, 0, 0.0001, 1}, 0.25).z * 10000, 0.25);
    expect("slerp equal", slerp(third, third, 0.5), third);
    expect("slerp equal with opposite signs", slerp(third, -third, 0.5), third);
    expect("slerp to zero", quaternion_slerp(third, Rotation.{w = 0}, 0.5), third);

    start, start_tangent := identity, Rotation.{8, 0, 0, 0};
    end, end_tangent := Rotation.{0, 12, 0, 0}, Rotation.{0, 0, -120, 0};
    expect("quaternion_cubic_hermite_spline start", quaternion_cubic_hermite_spline(start, start_tangent, end, end_tangent, 0), identity);
    expect("quaternion_cubic_hermite_spline end", quaternion_cubic_hermite_spline(start, start_tangent, end, end_tangent, 1), .{0, 1, 0, 0});
    expect("quaternion_cubic_hermite_spline quarter", quaternion_cubic_hermite_spline(start, start_tangent, end, end_tangent, 0.25),
        .{0.18461537, 0.30769232, 0.9230769, 0.13846155});
    print("Quaternion blends\n");
}

check_rotation_builders :: () {
    expect("quaternion_from_axis_angle x", quaternion_from_axis_angle(X_AXIS, QUARTER_TURN), QUARTER_ABOUT_X);
    expect("quaternion_from_axis_angle a long axis", quaternion_from_axis_angle(.{0, 0, 5}, QUARTER_TURN), QUARTER_ABOUT_Z);
    expect("quaternion_from_axis_angle a tiny axis", quaternion_from_axis_angle(.{0, 1.0e-30, 0}, QUARTER_TURN), QUARTER_ABOUT_Y);
    expect("quaternion_from_axis_angle a diagonal", quaternion_from_axis_angle(.{1, 1, 1}, 2.0943952), .{0.5, 0.5, 0.5, 0.5});
    expect("quaternion_from_axis_angle zero", quaternion_from_axis_angle(.{0, 0, 0}, QUARTER_TURN), .{});

    expect("quaternion_from_vector3_to_vector3 x and y", quaternion_from_vector3_to_vector3(.{2, 0, 0}, .{0, 3, 0}), QUARTER_ABOUT_Z);
    expect("quaternion_from_vector3_to_vector3 the same direction", quaternion_from_vector3_to_vector3(.{1, 2, 3}, .{2, 4, 6}), .{});
    expect("quaternion_from_vector3_to_vector3 zero and x", quaternion_from_vector3_to_vector3(.{0, 0, 0}, X_AXIS), .{});
    expect("quaternion_from_vector3_to_vector3 x and zero", quaternion_from_vector3_to_vector3(X_AXIS, .{0, 0, 0}), .{});
    expect("quaternion_from_vector3_to_vector3 large vectors", quaternion_from_vector3_to_vector3(.{1.0e30, 0, 0}, .{0, 1.0e30, 0}), QUARTER_ABOUT_Z);
    expect("quaternion_from_vector3_to_vector3 tiny vectors", quaternion_from_vector3_to_vector3(.{1.0e-30, 0, 0}, .{0, 1.0e-30, 0}), QUARTER_ABOUT_Z);
    expect("quaternion_from_vector3_to_vector3 slanted vectors", rotate(Vector3.{1, 2, 2}, quaternion_from_vector3_to_vector3(.{1, 2, 2}, .{2, 1, -2})), .{2, 1, -2});
    for from: Vector3.[X_AXIS, Y_AXIS, Z_AXIS, .{1, 2, 3}, .{3, 2, 1}, .{-1, 2, 1}] {
        expect("quaternion_from_vector3_to_vector3 opposite directions", rotate(from, quaternion_from_vector3_to_vector3(from, from * -2)), -from);
    }
    nearly_opposite := Vector3.{-1, 0.0001, 0};
    expect("quaternion_from_vector3_to_vector3 nearly opposite directions", rotate(X_AXIS, quaternion_from_vector3_to_vector3(X_AXIS, nearly_opposite)), nearly_opposite);
    print("Rotation builders\n");
}

check_axis_angles :: () {
    axis, radians := quaternion_to_axis_angle(QUARTER_ABOUT_Y);
    expect("quaternion_to_axis_angle axis", axis, Y_AXIS);
    expect("quaternion_to_axis_angle angle", radians, QUARTER_TURN);
    axis, radians = quaternion_to_axis_angle(.{0, 0, 2, 2});
    expect("quaternion_to_axis_angle axis of another length", axis, Z_AXIS);
    expect("quaternion_to_axis_angle angle of another length", radians, QUARTER_TURN);
    axis, radians = quaternion_to_axis_angle(.{0.5, 0, 0, -0.8660254});
    expect("quaternion_to_axis_angle axis past half a turn", axis, X_AXIS);
    expect("quaternion_to_axis_angle angle past half a turn", radians, 5.2359877);
    axis, radians = quaternion_to_axis_angle(.{0, 1.0e-8, 0, 1});
    expect("quaternion_to_axis_angle axis of a tiny turn", axis, Y_AXIS);
    expect("quaternion_to_axis_angle angle of a tiny turn", radians * 1.0e8, 2);
    axis, radians = quaternion_to_axis_angle(.{});
    expect("quaternion_to_axis_angle axis of the identity", axis, X_AXIS);
    expect("quaternion_to_axis_angle angle of the identity", radians, 0);
    axis, radians = quaternion_to_axis_angle(.{0, 0, 0, -1});
    expect("quaternion_to_axis_angle axis of the negated identity", axis, X_AXIS);
    expect("quaternion_to_axis_angle angle of the negated identity", radians, 6.2831855);
    axis, radians = quaternion_to_axis_angle(.{w = 0});
    expect("quaternion_to_axis_angle axis of zero", axis, X_AXIS);
    expect("quaternion_to_axis_angle angle of zero", radians, 0);
    print("Axes and angles\n");
}

check_euler_angles :: () {
    third := QUARTER_TURN * 2 / 3;
    expect("quaternion_from_euler x", quaternion_from_euler(third, 0, 0), .{0.5, 0, 0, 0.8660254});
    expect("quaternion_from_euler y", quaternion_from_euler(0, third, 0), .{0, 0.5, 0, 0.8660254});
    expect("quaternion_from_euler z", quaternion_from_euler(0, 0, third), .{0, 0, 0.5, 0.8660254});
    expect("quaternion_from_euler x then z", quaternion_from_euler(QUARTER_TURN, 0, QUARTER_TURN), .{0.5, 0.5, 0.5, 0.5});

    angles := Vector3.{0.3, -0.4, 0.5};
    rotation := Rotation.{0.1905059, -0.15409708, 0.26851547, 0.9315906};
    expect("quaternion_from_euler", quaternion_from_euler(angles.x, angles.y, angles.z), rotation);
    expect("quaternion_to_euler", quaternion_to_euler(rotation), angles);
    expect("quaternion_to_euler of the negated quaternion", quaternion_to_euler(-rotation), angles);
    expect("quaternion_to_euler of another length", quaternion_to_euler(rotation * 3), angles);
    expect("quaternion_to_euler of the identity", quaternion_to_euler(.{}), .{0, 0, 0});
    expect("quaternion_to_euler of zero", quaternion_to_euler(.{w = 0}), .{0, 0, 0});
    expect("quaternion_to_euler facing up", quaternion_to_euler(.{-0.07059289, 0.7035742, 0.07059289, 0.7035742}), .{0, QUARTER_TURN, 0.2});
    expect("quaternion_to_euler facing down", quaternion_to_euler(.{0.27536035, -0.65128845, 0.27536035, 0.65128845}), .{0, -QUARTER_TURN, 0.8});
    expect("quaternion_to_euler one rounding step from a pole", quaternion_to_euler(.{-0.07059289, 0.7035742, 0.07059289, 0.7035741}), .{0, QUARTER_TURN, 0.2});
    expect("quaternion_to_euler near a pole", quaternion_to_euler(.{-0.07045519, 0.70324844, 0.07073056, 0.70389974}),
        .{0.3, 1.5697963, 0.5}, tolerance = 0.0005);
    print("Euler angles\n");
}

check_rotation_matrices :: () {
    Case :: struct {
        rotation: Rotation;
        x_axis: Vector3;
        y_axis: Vector3;
        z_axis: Vector3;
    }
    cases := Case.[
        .{.{0, 0, 0, 1}, .{1, 0, 0}, .{0, 1, 0}, .{0, 0, 1}},
        .{.{0.5, 0.5, 0.5, 0.5}, .{0, 1, 0}, .{0, 0, 1}, .{1, 0, 0}},
        .{QUARTER_ABOUT_X, .{1, 0, 0}, .{0, 0, 1}, .{0, -1, 0}},
        .{QUARTER_ABOUT_Y, .{0, 0, -1}, .{0, 1, 0}, .{1, 0, 0}},
        .{QUARTER_ABOUT_Z, .{0, 1, 0}, .{-1, 0, 0}, .{0, 0, 1}},
        .{.{1, 0, 0, 0}, .{1, 0, 0}, .{0, -1, 0}, .{0, 0, -1}},
        .{.{0, 1, 0, 0}, .{-1, 0, 0}, .{0, 1, 0}, .{0, 0, -1}},
        .{.{0, 0, 1, 0}, .{-1, 0, 0}, .{0, -1, 0}, .{0, 0, 1}},
        .{.{0.8, 0, 0, 0.6}, .{1, 0, 0}, .{0, -0.28, 0.96}, .{0, -0.96, -0.28}},
        .{.{0, 0.8, 0, 0.6}, .{-0.28, 0, -0.96}, .{0, 1, 0}, .{0.96, 0, -0.28}},
        .{.{0, 0, 0.8, 0.6}, .{-0.28, 0.96, 0}, .{-0.96, -0.28, 0}, .{0, 0, 1}},
        .{.{0.8, 0.6, 0, 0}, .{0.28, 0.96, 0}, .{0.96, -0.28, 0}, .{0, 0, -1}},
        .{.{0.8, 0, 0.6, 0}, .{0.28, 0, 0.96}, .{0, -1, 0}, .{0.96, 0, -0.28}},
        .{.{0.6, 0.8, 0, 0}, .{-0.28, 0.96, 0}, .{0.96, 0.28, 0}, .{0, 0, -1}},
        .{.{0, 0.8, 0.6, 0}, .{-1, 0, 0}, .{0, 0.28, 0.96}, .{0, 0.96, -0.28}},
        .{.{0.6, 0, 0.8, 0}, .{-0.28, 0, 0.96}, .{0, -1, 0}, .{0.96, 0, 0.28}},
        .{.{0, 0.6, 0.8, 0}, .{-1, 0, 0}, .{0, -0.28, 0.96}, .{0, 0.96, 0.28}}
    ];
    for cases {
        matrix := from_columns(.{it.x_axis.x, it.x_axis.y, it.x_axis.z, 0}, .{it.y_axis.x, it.y_axis.y, it.y_axis.z, 0},
                               .{it.z_axis.x, it.z_axis.y, it.z_axis.z, 0}, .{0, 0, 0, 1});
        expect("quaternion_to_matrix", quaternion_to_matrix(it.rotation), matrix);
        _, rotation, _, ok := matrix_decompose(matrix);
        expect("matrix_decompose accepts a rotation", ok);
        expect("quaternion of a rotation", rotation, it.rotation);
        expect("quaternion_from_matrix", quaternion_from_matrix(matrix), it.rotation);
    }
    print("Rotation matrices\n");
}

expect_rebuilt :: (name: string, matrix: Matrix) {
    translation, rotation, scale, ok := matrix_decompose(matrix);
    expect(name, ok);
    expect(name, length(rotation), 1);
    expect(name, matrix_compose(translation, rotation, scale), matrix);
}

check_composition :: () {
    matrix := from_columns(.{0, 2, 0, 0}, .{-3, 0, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1});
    expect("matrix_compose", matrix_compose(.{1, 2, 3}, QUARTER_ABOUT_Z, .{2, 3, 4}), matrix);
    expect("matrix_compose with a longer quaternion", matrix_compose(.{1, 2, 3}, .{0, 0, 0, 2}, .{1, 2, 3}),
        from_columns(.{4, 0, 0, 0}, .{0, 8, 0, 0}, .{0, 0, 12, 0}, .{1, 2, 3, 1}));

    matrix._41 = 7;
    translation, rotation, scale, ok := matrix_decompose(matrix);
    expect("matrix_decompose accepts a model", ok);
    expect("decomposed translation", translation, .{1, 2, 3});
    expect("decomposed rotation", rotation, QUARTER_ABOUT_Z);
    expect("decomposed scale", scale, .{2, 3, 4});
    matrix._41 = 0;

    expect_rebuilt("rebuilt model", matrix);
    expect_rebuilt("rebuilt x reflection", from_columns(.{-2, 0, 0, 0}, .{0, 3, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}));
    expect_rebuilt("rebuilt y reflection", from_columns(.{2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}));
    expect_rebuilt("rebuilt z reflection", from_columns(.{2, 0, 0, 0}, .{0, 3, 0, 0}, .{0, 0, -4, 0}, .{1, 2, 3, 1}));
    expect_rebuilt("rebuilt triple reflection", from_columns(.{-2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, -4, 0}, .{1, 2, 3, 1}));
    expect_rebuilt("rebuilt turned reflection", from_columns(.{1.2, 1.6, 0, 0}, .{2.4, -1.8, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}));
    _, rotation, scale, ok = matrix_decompose(from_columns(.{0, 2.0e-30, 0, 0}, .{-3, 0, 0, 0}, .{0, 0, 4, 0}, .{0, 0, 0, 1}));
    expect("matrix_decompose accepts a tiny scale", ok);
    expect("rotation with a tiny scale", rotation, QUARTER_ABOUT_Z);
    expect("tiny scale", scale.x * 1.0e30, 2);

    _, rotation, scale, ok = matrix_decompose(matrix_scale(2, 3, -4));
    expect("matrix_decompose accepts a reflection", ok);
    expect("rotation of a reflection", rotation, .{0, 0, 1, 0});
    expect("scale of a reflection", scale, .{-2, -3, -4});

    for flat: Vector3.[.{0, 3, 4}, .{2, 0, 4}, .{2, 3, 0}, .{2, 0, 0}, .{0, 3, 0}, .{0, 0, 4}, .{0, 0, 0}] {
        translation, rotation, scale, ok = matrix_decompose(from_columns(.{flat.x, 0, 0, 0}, .{0, flat.y, 0, 0}, .{0, 0, flat.z, 0}, .{0, 0, 0, 1}));
        expect("matrix_decompose accepts a zero scale", ok);
        expect("rotation with a zero scale", rotation, .{});
        expect("zero scale", scale, flat);
        expect_rebuilt("rebuilt turned zero scale", from_columns(.{0, flat.x, 0, 0}, .{0, 0, flat.y, 0}, .{flat.z, 0, 0, 0}, .{1, 2, 3, 1}));
    }

    translation, rotation, scale, ok = matrix_decompose(from_columns(.{2, 0, 0, 0}, .{5, 3, 0, 0}, .{6, 7, 4, 0}, .{0, 0, 0, 1}));
    expect("matrix_decompose accepts shear", ok);
    expect("rotation without shear", rotation, .{});
    expect("scale without shear", scale, .{2, 3, 4});
    translation, rotation, scale, ok = matrix_decompose(from_columns(.{3, 0, 4, 0}, .{6, 0, 8, 0}, .{0, 0, 0, 0}, .{0, 0, 0, 1}));
    expect("matrix_decompose accepts parallel columns", ok);
    expect("rotation of parallel columns", rotate(X_AXIS, rotation), .{0.6, 0, 0.8});
    expect("scale of parallel columns", scale, .{5, 0, 0});

    for index: 0..11 {
        for bad: NOT_FINITE {
            translation, rotation, scale, ok = matrix_decompose(with_entry(matrix, index, bad));
            expect("matrix_decompose rejects one non-finite entry", !ok);
            expect("rejected translation", translation, .{0, 0, 0}, 0);
            expect("rejected rotation", rotation, .{}, 0);
            expect("rejected scale", scale, .{1, 1, 1}, 0);
        }
    }
    long, up, side, origin := Vector4.{HUGE, HUGE, 0, 0}, Vector4.{0, 0, 1, 0}, Vector4.{1, -1, 0, 0}, Vector4.{0, 0, 0, 1};
    for Matrix.[from_columns(long, up, side, origin), from_columns(side, long, up, origin), from_columns(up, side, long, origin)] {
        translation, rotation, scale, ok = matrix_decompose(it);
        expect("matrix_decompose rejects one scale past float32", !ok);
        expect("rejected long scale", scale, .{1, 1, 1}, 0);
    }
    print("Composition and decomposition\n");
}

main :: () {
    check_matrix_arithmetic();
    check_inverse();
    check_builders();
    check_projections();
    check_views();
    check_quaternion_arithmetic();
    check_quaternion_inverse();
    check_blends();
    check_rotation_builders();
    check_axis_angles();
    check_euler_angles();
    check_rotation_matrices();
    check_composition();
    print("PASS matrices and quaternions\n");
}
