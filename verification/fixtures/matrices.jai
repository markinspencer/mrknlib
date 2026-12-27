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
DEPENDENT_AFTER_ROUNDING :: Matrix.{.{1998096, 3485717, 3282663, 1547033}, .{2551705, 3533025, 2988325, 3624462},
                                    .{3436271, 1274848, 3540069, 1055231}, .{1113530, 5743894, 2730919, 4116264}};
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
    expect(name, (cast(*[16] float32) *actual).*, (cast(*[16] float32) *expected).*, 0.000002);
}

expect_rejected :: (name: string, actual: Matrix, ok: bool) {
    expect(name, !ok);
    expect(name, (cast(*[16] float32) *actual).*, float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], 0);
}

expect_rejected :: (name: string, actual: Vector3, ok: bool) {
    expect(name, !ok);
    expect(name, actual, .{0, 0, 0}, 0);
}

with_entry :: (matrix: Matrix, index: int, value: float32) -> Matrix {
    result := matrix;
    (cast(*float32) *result)[index] = value;
    return result;
}

with_component :: (v: Vector3, index: int, value: float32) -> Vector3 {
    result := v;
    (cast(*float32) *result)[index] = value;
    return result;
}

check_matrix_arithmetic :: () {
    a := Matrix.{.{1, 2, 3, 4}, .{5, 6, 7, 8}, .{9, 10, 11, 12}, .{13, 14, 15, 16}};
    b := Matrix.{.{2, 0, 1, 0}, .{0, 3, 0, 1}, .{1, 0, 0, 2}, .{0, 1, 1, 0}};
    twice := Matrix.{.{2, 4, 6, 8}, .{10, 12, 14, 16}, .{18, 20, 22, 24}, .{26, 28, 30, 32}};
    expect("matrix + matrix", a + b, .{.{3, 2, 4, 4}, .{5, 9, 7, 9}, .{10, 10, 11, 14}, .{13, 15, 16, 16}});
    expect("matrix - matrix", a - b, .{.{-1, 2, 2, 4}, .{5, 3, 7, 7}, .{8, 10, 11, 10}, .{13, 13, 14, 16}});
    expect("matrix * scalar", a * 2, twice);
    expect("scalar * matrix", 2 * a, twice);
    expect("a * b", a * b, .{.{11, 14, 17, 20}, .{28, 32, 36, 40}, .{27, 30, 33, 36}, .{14, 16, 18, 20}});
    expect("b * a", b * a, .{.{5, 10, 5, 8}, .{17, 26, 13, 20}, .{29, 42, 21, 32}, .{41, 58, 29, 44}});
    expect("matrix applied to four components", apply(a, Vector4.{1, 2, 3, 4}), .{90, 100, 110, 120});
    expect("trace", trace(a), 34);
    expect("transpose", transpose(a), .{.{1, 5, 9, 13}, .{2, 6, 10, 14}, .{3, 7, 11, 15}, .{4, 8, 12, 16}});
    print("Matrix arithmetic\n");
}

check_inverse :: () {
    a := Matrix.{.{1, 3, -1, 1}, .{2, 7, 1, 1}, .{-1, -1, 8, -1}, .{1, 1, -4, 10}};
    a_inverse := Matrix.{.{537, -215, 82, -24}, .{-157, 63, -24, 7}, .{45, -18, 7, -2}, .{-20, 8, -3, 1}};
    expect("determinant of the scale 2, 3, 4", determinant(scaling_matrix(.{2, 3, 4})), 24);
    expect("dense determinant", determinant(a), 1);
    expect("determinant after a column swap", determinant(.{a.y_axis, a.x_axis, a.z_axis, a.offset}), -1);
    expect("determinant with an extreme partial product", determinant(scaling_matrix(.{2.0e-38, 4.0e19, 1.0e19})), 8);

    result, ok := inverse_matrix(a);
    expect("inverse accepts a dense matrix", ok);
    expect("dense inverse", result, a_inverse);
    result, ok = inverse_matrix(a_inverse);
    expect("inverse accepts the inverse", ok);
    expect("inverse of the inverse", result, a);
    result, ok = inverse_matrix(.{.{1, 0, 1, 0}, .{0, 1, 0, 0}, .{1, 0, 4097.0 / 4096, 0}, .{0, 0, 0, 1}});
    expect("inverse accepts nearly parallel columns", ok);
    expect("nearly parallel inverse", result, .{.{4097, 0, -4096, 0}, .{0, 1, 0, 0}, .{-4096, 0, 4096, 0}, .{0, 0, 0, 1}});
    result, ok = inverse_matrix(.{.{8388608, 0, 8388609, 0}, .{0, 1, 0, 0}, .{8388607, 0, 8388608, 0}, .{0, 0, 0, 1}});
    expect("inverse accepts large neighboring entries", ok);
    expect("large neighboring entries inverse", result,
        .{.{8388608, 0, -8388609, 0}, .{0, 1, 0, 0}, .{-8388607, 0, 8388608, 0}, .{0, 0, 0, 1}});
    for scale: float32.[1.0e-24, 1.0e24] {
        result, ok = inverse_matrix(scaling_matrix(.{scale, scale, scale}));
        expect("inverse accepts an extreme scale", ok);
        expect("extreme scale inverse", apply(result, Vector3.{scale, -scale, 2 * scale}), .{1, -1, 2});
    }

    result, ok = inverse_matrix(.{.{1, 2, 3, 4}, .{5, 6, 7, 8}, .{9, 10, 11, 12}, .{13, 14, 15, 16}});
    expect_rejected("inverse rejects dependent columns", result, ok);
    result, ok = inverse_matrix(DEPENDENT_AFTER_ROUNDING);
    expect_rejected("inverse rejects dependent columns that round", result, ok);
    result, ok = inverse_matrix(.{.{8698591, 7032903, 0, 0}, .{15557571, 12578461, 0, 0}, .{0, 0, 1, 0}, .{0, 0, 0, 1}});
    expect_rejected("inverse rejects a singular rounded result", result, ok);
    result, ok = inverse_matrix(scaling_matrix(.{2, 0, 2}));
    expect_rejected("inverse rejects a zero scale", result, ok);

    for index: 0..15 {
        for bad: NOT_FINITE {
            result, ok = inverse_matrix(with_entry(a, index, bad));
            expect_rejected("inverse rejects one non-finite entry", result, ok);
        }
        row, column := index % 4, index / 4;
        source := with_entry(.{}, index, SUBNORMAL);
        if row != column {
            source = with_entry(with_entry(.{}, row * 5, 1.0e-20), column * 5, 1.0e-20);
            source = with_entry(source, index, 0.04);
        }
        result, ok = inverse_matrix(source);
        expect_rejected("inverse rejects one entry past float32", result, ok);
    }
    print("Determinants and inverses\n");
}

check_builders :: () {
    v := Vector3.{1, 2, 3};
    expect("translation_matrix", translation_matrix(.{7, 5, 1}), .{offset = .{7, 5, 1, 1}});
    expect("scaling_matrix", scaling_matrix(.{2, -3, 4}), .{.{2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, 4, 0}, .{0, 0, 0, 1}});
    expect("turn about x", apply(rotation_matrix(X_AXIS, QUARTER_TURN), v), .{1, -3, 2});
    expect("turn about y", apply(rotation_matrix(Y_AXIS, QUARTER_TURN), v), .{3, 2, -1});
    expect("turn about z", apply(rotation_matrix(Z_AXIS, QUARTER_TURN), v), .{-2, 1, 3});
    expect("small turn about z", apply(rotation_matrix(Z_AXIS, QUARTER_TURN / 3), X_AXIS), .{0.8660254, 0.5, 0});
    expect("long axis", apply(rotation_matrix(.{0, 0, 5}, QUARTER_TURN), v), .{-2, 1, 3});
    expect("diagonal axis", apply(rotation_matrix(.{1, 1, 1}, 2.0943952), v), .{3, 1, 2});
    expect("zero axis", rotation_matrix(.{0, 0, 0}, QUARTER_TURN), .{});

    turn := rotation_matrix(Z_AXIS, QUARTER_TURN);
    shift := translation_matrix(.{7, 5, 1});
    expect("shift * turn", apply(shift * turn, Vector3.{2, -3, 4}), .{10, 7, 5});
    expect("turn * shift", apply(turn * shift, Vector3.{2, -3, 4}), .{-2, 9, 5});

    about_x, about_y, about_z := rotation_matrix(X_AXIS, QUARTER_TURN), rotation_matrix(Y_AXIS, QUARTER_TURN), turn;
    expect("raymath XYZ order", apply(about_x * about_y * about_z, v), .{3, -2, 1});
    expect("raymath ZYX order", apply(about_z * about_y * about_x, v), .{3, 2, -1});
    print("Matrix builders and order\n");
}

check_projections :: () {
    result, ok := frustum_matrix(-1, 3, -3, 1, 1, 3);
    expect("frustum_matrix accepts six bounds", ok);
    expect("frustum_matrix", result, .{.{0.5, 0, 0, 0}, .{0, 0.5, 0, 0}, .{0.5, -0.5, -2, -1}, .{0, 0, -3, 0}});
    expect("frustum near corner", apply(result, Vector4.{-1, -3, -1, 1}), .{-1, -1, -1, 1});
    expect("frustum far corner", apply(result, Vector4.{9, 3, -3, 1}), .{3, 3, 3, 3});
    result, ok = perspective_matrix(QUARTER_TURN, 2, 1, 3);
    expect("perspective_matrix accepts a quarter turn", ok);
    expect("perspective_matrix", result, .{.{0.5, 0, 0, 0}, .{0, 1, 0, 0}, .{0, 0, -2, -1}, .{0, 0, -3, 0}});
    result, ok = orthographic_matrix(-2, 6, 1, 5, 1, 3);
    expect("orthographic_matrix accepts six bounds", ok);
    expect("orthographic_matrix", result, .{.{0.25, 0, 0, 0}, .{0, 0.5, 0, 0}, .{0, 0, -1, 0}, .{-0.5, -1.5, -2, 1}});

    for bounds: ([6] float32).[.[2, 2, -1, 1, 1, 3], .[-1, 1, 2, 2, 1, 3], .[-1, 1, -1, 1, 2, 2]] {
        result, ok = frustum_matrix(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("frustum_matrix rejects an empty range", result, ok);
        result, ok = orthographic_matrix(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("orthographic_matrix rejects an empty range", result, ok);
    }
    for bad: NOT_FINITE for index: 0..5 {
        bounds := float32.[-1, 1, -1, 1, 1, 3];
        bounds[index] = bad;
        result, ok = frustum_matrix(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("frustum_matrix rejects one non-finite bound", result, ok);
        result, ok = orthographic_matrix(bounds[0], bounds[1], bounds[2], bounds[3], bounds[4], bounds[5]);
        expect_rejected("orthographic_matrix rejects one non-finite bound", result, ok);
        if index < 4 {
            lens := float32.[1, 1, 1, 3];
            lens[index] = bad;
            result, ok = perspective_matrix(lens[0], lens[1], lens[2], lens[3]);
            expect_rejected("perspective_matrix rejects one non-finite input", result, ok);
        }
    }
    result, ok = frustum_matrix(-1, 1, -1, 1, 0, 3);
    expect_rejected("frustum_matrix rejects a zero near distance", result, ok);
    result, ok = frustum_matrix(-2.0e-38, 2.0e-38, -1, 1, 10, 30);
    expect_rejected("frustum_matrix rejects an x scale past float32", result, ok);
    result, ok = frustum_matrix(-1, 1, -2.0e-38, 2.0e-38, 10, 30);
    expect_rejected("frustum_matrix rejects a y scale past float32", result, ok);
    result, ok = frustum_matrix(-HUGE, HUGE, -HUGE, HUGE, 2.0e38, HUGE);
    expect_rejected("frustum_matrix rejects a depth offset past float32", result, ok);
    result, ok = orthographic_matrix(-SUBNORMAL, SUBNORMAL, -1, 1, -1, 1);
    expect_rejected("orthographic_matrix rejects an x scale past float32", result, ok);
    result, ok = orthographic_matrix(-1, 1, -SUBNORMAL, SUBNORMAL, -1, 1);
    expect_rejected("orthographic_matrix rejects a y scale past float32", result, ok);
    result, ok = orthographic_matrix(-1, 1, -1, 1, -SUBNORMAL, SUBNORMAL);
    expect_rejected("orthographic_matrix rejects a z scale past float32", result, ok);
    for fov: float32.[-1, 0, PI, 4] {
        result, ok = perspective_matrix(fov, 1, 1, 3);
        expect_rejected("perspective_matrix rejects a field of view outside 0 to pi", result, ok);
    }
    result, ok = perspective_matrix(1, 0, 1, 3);
    expect_rejected("perspective_matrix rejects a zero aspect", result, ok);
    print("Projections\n");
}

check_views :: () {
    v := Vector3.{4, 6, -1};
    result, ok := look_at_matrix(.{1, 2, 3}, .{1, 2, 0}, Y_AXIS);
    expect("look_at_matrix accepts a view", ok);
    expect("look_at_matrix along -z", result, .{offset = .{-1, -2, -3, 1}});
    result, ok = look_at_matrix(.{5, 0, 0}, .{0, 0, 0}, .{3, 1, 0});
    expect("look_at_matrix accepts a slanted up", ok);
    expect("look_at_matrix along -x", apply(result, v), .{1, 6, -1});
    expect("look_at_matrix rolled", apply(look_at_matrix(.{0, 0, 5}, .{0, 0, 0}, X_AXIS), v), .{-6, 4, -6});

    result, ok = look_at_matrix(v, v, Y_AXIS);
    expect_rejected("look_at_matrix rejects the same point", result, ok);
    result, ok = look_at_matrix(v, .{}, .{});
    expect_rejected("look_at_matrix rejects a zero up", result, ok);
    result, ok = look_at_matrix(v, .{}, v * -2);
    expect_rejected("look_at_matrix rejects a parallel up", result, ok);
    for bad: NOT_FINITE for index: 0..2 {
        result, ok = look_at_matrix(with_component(v, index, bad), .{}, Y_AXIS);
        expect_rejected("look_at_matrix rejects one non-finite eye component", result, ok);
        result, ok = look_at_matrix(v, with_component(.{}, index, bad), Y_AXIS);
        expect_rejected("look_at_matrix rejects one non-finite target component", result, ok);
        result, ok = look_at_matrix(v, .{}, with_component(Y_AXIS, index, bad));
        expect_rejected("look_at_matrix rejects one non-finite up component", result, ok);
    }
    far := Vector3.{HUGE, HUGE, 0};
    result, ok = look_at_matrix(far, .{2.8e38, 3.2e38, 0}, Z_AXIS);
    expect_rejected("look_at_matrix rejects an x offset past float32", result, ok);
    result, ok = look_at_matrix(far, .{2.8e38, 3.2e38, 0}, .{1, 1, 0});
    expect_rejected("look_at_matrix rejects a y offset past float32", result, ok);
    result, ok = look_at_matrix(far, .{}, Z_AXIS);
    expect_rejected("look_at_matrix rejects a z offset past float32", result, ok);

    projection := perspective_matrix(QUARTER_TURN, 2, 1, 3);
    view := look_at_matrix(.{5, 0, 0}, .{0, 0, 0}, Y_AXIS);
    world:, ok = unproject(.{0.25, -0.5, 0.5}, projection, view);
    expect("unproject accepts a point in view", ok);
    expect("unproject", world, .{3, -1, -1});
    world, ok = unproject(.{0, 0, 2}, projection, view);
    expect_rejected("unproject rejects a point at infinity", world, ok);
    for Matrix.[scaling_matrix(.{1, 1, 0}), DEPENDENT_AFTER_ROUNDING] {
        world, ok = unproject(.{0, 0, 0}, it, view);
        expect_rejected("unproject rejects a singular projection", world, ok);
        world, ok = unproject(.{0, 0, 0}, projection, it);
        expect_rejected("unproject rejects a singular view", world, ok);
    }
    for index: 0..2 {
        narrow_view := scaling_matrix(with_component(.{1, 1, 1}, index, 2.0e-38));
        world, ok = unproject(.{10, 10, 10}, .{}, narrow_view);
        expect_rejected("unproject rejects one component past float32", world, ok);
        for bad: NOT_FINITE {
            world, ok = unproject(with_component(.{}, index, bad), projection, view);
            expect_rejected("unproject rejects one non-finite component", world, ok);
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
    result, ok := inverse_rotation(QUARTER_ABOUT_Z);
    expect("inverse_rotation accepts a unit quaternion", ok);
    expect("unit quaternion inverse", result, .{0, 0, -HALF_ROOT, HALF_ROOT});
    result, ok = inverse_rotation(.{1, 2, 3, 4});
    expect("inverse_rotation accepts another length", ok);
    expect("quaternion inverse", result, .{-0.03333333, -0.06666667, -0.1, 0.13333333});
    result, ok = inverse_rotation(.{1.0e-25, 2.0e-25, 3.0e-25, 4.0e-25});
    expect("inverse_rotation accepts a tiny quaternion", ok);
    expect("tiny quaternion inverse", result * 1.0e-25, .{-0.03333333, -0.06666667, -0.1, 0.13333333});

    result, ok = inverse_rotation(.{w = 0});
    expect("inverse_rotation rejects zero", !ok);
    expect("rejected zero quaternion", result, .{}, 0);
    for index: 0..3 {
        for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, SUBNORMAL] {
            input := Rotation.{w = 0};
            (cast(*float32) *input)[index] = bad;
            result, ok = inverse_rotation(input);
            expect("inverse_rotation rejects one component without a finite inverse", !ok);
            expect("rejected quaternion", result, .{}, 0);
        }
    }
    print("Quaternion inverses\n");
}

check_blends :: () {
    identity := Rotation.{};
    expect("quaternion lerp", lerp(Rotation.{2, 10, -4, 0}, Rotation.{10, 2, 4, 8}, 0.25), .{4, 8, -2, 2});
    expect("quaternion lerp past the end", lerp(Rotation.{2, 10, -4, 0}, Rotation.{10, 2, 4, 8}, 2), .{18, -6, 12, 16});
    expect("normalized lerp", normalize(lerp(identity, QUARTER_ABOUT_Z, 0.5)), .{0, 0, 0.38268343, 0.9238795});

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
    expect("quaternion cubic_hermite start", cubic_hermite(start, start_tangent, end, end_tangent, 0), identity);
    expect("quaternion cubic_hermite end", cubic_hermite(start, start_tangent, end, end_tangent, 1), .{0, 1, 0, 0});
    expect("quaternion cubic_hermite quarter", cubic_hermite(start, start_tangent, end, end_tangent, 0.25),
        .{0.18461537, 0.30769232, 0.9230769, 0.13846155});
    print("Quaternion blends\n");
}

check_rotation_builders :: () {
    expect("rotation_about x", rotation_about(X_AXIS, QUARTER_TURN), QUARTER_ABOUT_X);
    expect("rotation_about a long axis", rotation_about(.{0, 0, 5}, QUARTER_TURN), QUARTER_ABOUT_Z);
    expect("rotation_about a tiny axis", rotation_about(.{0, 1.0e-30, 0}, QUARTER_TURN), QUARTER_ABOUT_Y);
    expect("rotation_about a diagonal", rotation_about(.{1, 1, 1}, 2.0943952), .{0.5, 0.5, 0.5, 0.5});
    expect("rotation_about zero", rotation_about(.{0, 0, 0}, QUARTER_TURN), .{});

    expect("rotation_between x and y", rotation_between(.{2, 0, 0}, .{0, 3, 0}), QUARTER_ABOUT_Z);
    expect("rotation_between the same direction", rotation_between(.{1, 2, 3}, .{2, 4, 6}), .{});
    expect("rotation_between zero and x", rotation_between(.{0, 0, 0}, X_AXIS), .{});
    expect("rotation_between x and zero", rotation_between(X_AXIS, .{0, 0, 0}), .{});
    expect("rotation_between large vectors", rotation_between(.{1.0e30, 0, 0}, .{0, 1.0e30, 0}), QUARTER_ABOUT_Z);
    expect("rotation_between tiny vectors", rotation_between(.{1.0e-30, 0, 0}, .{0, 1.0e-30, 0}), QUARTER_ABOUT_Z);
    expect("rotation_between slanted vectors", rotate(Vector3.{1, 2, 2}, rotation_between(.{1, 2, 2}, .{2, 1, -2})), .{2, 1, -2});
    for from: Vector3.[X_AXIS, Y_AXIS, Z_AXIS, .{1, 2, 3}, .{3, 2, 1}, .{-1, 2, 1}] {
        expect("rotation_between opposite directions", rotate(from, rotation_between(from, from * -2)), -from);
    }
    nearly_opposite := Vector3.{-1, 0.0001, 0};
    expect("rotation_between nearly opposite directions", rotate(X_AXIS, rotation_between(X_AXIS, nearly_opposite)), nearly_opposite);
    print("Rotation builders\n");
}

check_axis_angles :: () {
    axis, radians := axis_angle(QUARTER_ABOUT_Y);
    expect("axis_angle axis", axis, Y_AXIS);
    expect("axis_angle angle", radians, QUARTER_TURN);
    axis, radians = axis_angle(.{0, 0, 2, 2});
    expect("axis_angle axis of another length", axis, Z_AXIS);
    expect("axis_angle angle of another length", radians, QUARTER_TURN);
    axis, radians = axis_angle(.{0.5, 0, 0, -0.8660254});
    expect("axis_angle axis past half a turn", axis, X_AXIS);
    expect("axis_angle angle past half a turn", radians, 5.2359877);
    axis, radians = axis_angle(.{0, 1.0e-8, 0, 1});
    expect("axis_angle axis of a tiny turn", axis, Y_AXIS);
    expect("axis_angle angle of a tiny turn", radians * 1.0e8, 2);
    axis, radians = axis_angle(.{});
    expect("axis_angle axis of the identity", axis, X_AXIS);
    expect("axis_angle angle of the identity", radians, 0);
    axis, radians = axis_angle(.{0, 0, 0, -1});
    expect("axis_angle axis of the negated identity", axis, X_AXIS);
    expect("axis_angle angle of the negated identity", radians, 6.2831855);
    axis, radians = axis_angle(.{w = 0});
    expect("axis_angle axis of zero", axis, X_AXIS);
    expect("axis_angle angle of zero", radians, 0);
    print("Axes and angles\n");
}

check_euler_angles :: () {
    third := QUARTER_TURN * 2 / 3;
    expect("rotation_from_euler x", rotation_from_euler(.{third, 0, 0}), .{0.5, 0, 0, 0.8660254});
    expect("rotation_from_euler y", rotation_from_euler(.{0, third, 0}), .{0, 0.5, 0, 0.8660254});
    expect("rotation_from_euler z", rotation_from_euler(.{0, 0, third}), .{0, 0, 0.5, 0.8660254});
    expect("rotation_from_euler x then z", rotation_from_euler(.{QUARTER_TURN, 0, QUARTER_TURN}), .{0.5, 0.5, 0.5, 0.5});

    angles := Vector3.{0.3, -0.4, 0.5};
    rotation := Rotation.{0.1905059, -0.15409708, 0.26851547, 0.9315906};
    expect("rotation_from_euler", rotation_from_euler(angles), rotation);
    expect("euler_angles", euler_angles(rotation), angles);
    expect("euler_angles of the negated quaternion", euler_angles(-rotation), angles);
    expect("euler_angles of another length", euler_angles(rotation * 3), angles);
    expect("euler_angles of the identity", euler_angles(.{}), .{0, 0, 0});
    expect("euler_angles of zero", euler_angles(.{w = 0}), .{0, 0, 0});
    expect("euler_angles facing up", euler_angles(.{-0.07059289, 0.7035742, 0.07059289, 0.7035742}), .{0, QUARTER_TURN, 0.2});
    expect("euler_angles facing down", euler_angles(.{0.27536035, -0.65128845, 0.27536035, 0.65128845}), .{0, -QUARTER_TURN, 0.8});
    expect("euler_angles one rounding step from a pole", euler_angles(.{-0.07059289, 0.7035742, 0.07059289, 0.7035741}), .{0, QUARTER_TURN, 0.2});
    expect("euler_angles near a pole", euler_angles(.{-0.07045519, 0.70324844, 0.07073056, 0.70389974}),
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
        matrix := Matrix.{.{it.x_axis.x, it.x_axis.y, it.x_axis.z, 0}, .{it.y_axis.x, it.y_axis.y, it.y_axis.z, 0},
                          .{it.z_axis.x, it.z_axis.y, it.z_axis.z, 0}, .{0, 0, 0, 1}};
        expect("rotation_matrix of a quaternion", rotation_matrix(it.rotation), matrix);
        _, rotation, _, ok := decompose_matrix(matrix);
        expect("decompose_matrix accepts a rotation", ok);
        expect("quaternion of a rotation", rotation, it.rotation);
    }
    print("Rotation matrices\n");
}

expect_rebuilt :: (name: string, matrix: Matrix) {
    translation, rotation, scale, ok := decompose_matrix(matrix);
    expect(name, ok);
    expect(name, length(rotation), 1);
    expect(name, compose_matrix(translation, rotation, scale), matrix);
}

check_composition :: () {
    matrix := Matrix.{.{0, 2, 0, 0}, .{-3, 0, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}};
    expect("compose_matrix", compose_matrix(.{1, 2, 3}, QUARTER_ABOUT_Z, .{2, 3, 4}), matrix);
    expect("compose_matrix with a longer quaternion", compose_matrix(.{1, 2, 3}, .{0, 0, 0, 2}, .{1, 2, 3}),
        .{.{4, 0, 0, 0}, .{0, 8, 0, 0}, .{0, 0, 12, 0}, .{1, 2, 3, 1}});

    matrix.x_axis.w = 7;
    translation, rotation, scale, ok := decompose_matrix(matrix);
    expect("decompose_matrix accepts a model", ok);
    expect("decomposed translation", translation, .{1, 2, 3});
    expect("decomposed rotation", rotation, QUARTER_ABOUT_Z);
    expect("decomposed scale", scale, .{2, 3, 4});
    matrix.x_axis.w = 0;

    expect_rebuilt("rebuilt model", matrix);
    expect_rebuilt("rebuilt x reflection", .{.{-2, 0, 0, 0}, .{0, 3, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}});
    expect_rebuilt("rebuilt y reflection", .{.{2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}});
    expect_rebuilt("rebuilt z reflection", .{.{2, 0, 0, 0}, .{0, 3, 0, 0}, .{0, 0, -4, 0}, .{1, 2, 3, 1}});
    expect_rebuilt("rebuilt triple reflection", .{.{-2, 0, 0, 0}, .{0, -3, 0, 0}, .{0, 0, -4, 0}, .{1, 2, 3, 1}});
    expect_rebuilt("rebuilt turned reflection", .{.{1.2, 1.6, 0, 0}, .{2.4, -1.8, 0, 0}, .{0, 0, 4, 0}, .{1, 2, 3, 1}});
    _, rotation, scale, ok = decompose_matrix(.{.{0, 2.0e-30, 0, 0}, .{-3, 0, 0, 0}, .{0, 0, 4, 0}, .{0, 0, 0, 1}});
    expect("decompose_matrix accepts a tiny scale", ok);
    expect("rotation with a tiny scale", rotation, QUARTER_ABOUT_Z);
    expect("tiny scale", scale.x * 1.0e30, 2);

    _, rotation, scale, ok = decompose_matrix(scaling_matrix(.{2, 3, -4}));
    expect("decompose_matrix accepts a reflection", ok);
    expect("rotation of a reflection", rotation, .{0, 0, 1, 0});
    expect("scale of a reflection", scale, .{-2, -3, -4});

    for flat: Vector3.[.{0, 3, 4}, .{2, 0, 4}, .{2, 3, 0}, .{2, 0, 0}, .{0, 3, 0}, .{0, 0, 4}, .{0, 0, 0}] {
        translation, rotation, scale, ok = decompose_matrix(.{.{flat.x, 0, 0, 0}, .{0, flat.y, 0, 0}, .{0, 0, flat.z, 0}, .{0, 0, 0, 1}});
        expect("decompose_matrix accepts a zero scale", ok);
        expect("rotation with a zero scale", rotation, .{});
        expect("zero scale", scale, flat);
        expect_rebuilt("rebuilt turned zero scale", .{.{0, flat.x, 0, 0}, .{0, 0, flat.y, 0}, .{flat.z, 0, 0, 0}, .{1, 2, 3, 1}});
    }

    translation, rotation, scale, ok = decompose_matrix(.{.{2, 0, 0, 0}, .{5, 3, 0, 0}, .{6, 7, 4, 0}, .{0, 0, 0, 1}});
    expect("decompose_matrix accepts shear", ok);
    expect("rotation without shear", rotation, .{});
    expect("scale without shear", scale, .{2, 3, 4});
    translation, rotation, scale, ok = decompose_matrix(.{.{3, 0, 4, 0}, .{6, 0, 8, 0}, .{0, 0, 0, 0}, .{0, 0, 0, 1}});
    expect("decompose_matrix accepts parallel columns", ok);
    expect("rotation of parallel columns", rotate(X_AXIS, rotation), .{0.6, 0, 0.8});
    expect("scale of parallel columns", scale, .{5, 0, 0});

    for index: 0..14 {
        if index % 4 == 3 continue;
        for bad: NOT_FINITE {
            translation, rotation, scale, ok = decompose_matrix(with_entry(matrix, index, bad));
            expect("decompose_matrix rejects one non-finite entry", !ok);
            expect("rejected translation", translation, .{0, 0, 0}, 0);
            expect("rejected rotation", rotation, .{}, 0);
            expect("rejected scale", scale, .{1, 1, 1}, 0);
        }
    }
    long, up, side := Vector4.{HUGE, HUGE, 0, 0}, Vector4.{0, 0, 1, 0}, Vector4.{1, -1, 0, 0};
    for Matrix.[.{x_axis = long, y_axis = up, z_axis = side}, .{x_axis = side, y_axis = long, z_axis = up}, .{x_axis = up, y_axis = side, z_axis = long}] {
        translation, rotation, scale, ok = decompose_matrix(it);
        expect("decompose_matrix rejects one scale past float32", !ok);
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
