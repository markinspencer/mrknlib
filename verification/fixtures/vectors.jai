#import "Basic";
#import "Math";
#import "mrknlib";
mrknlib :: #import "mrknlib";

QUARTER_TURN : float32 : 1.5707963;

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

expect :: (name: string, actual: Vector2, expected: Vector2) {
    expect(name, float32.[actual.x, actual.y], float32.[expected.x, expected.y], 0.000002);
}

expect :: (name: string, actual: Vector3, expected: Vector3) {
    expect(name, float32.[actual.x, actual.y, actual.z], float32.[expected.x, expected.y, expected.z], 0.000002);
}

expect :: (name: string, actual: Vector4, expected: Vector4) {
    expect(name, float32.[actual.x, actual.y, actual.z, actual.w],
        float32.[expected.x, expected.y, expected.z, expected.w], 0.000002);
}

lanes :: ($T: Type, x: float32, y: float32, z: float32, w: float32) -> T {
    #if T == Vector2 return .{x, y};
    #if T == Vector3 return .{x, y, z};
    #if T == Vector4 return .{x, y, z, w};
}

check_scalars :: () {
    expect("clamp above", clamp(cast(float32) 11, 0, 10), 10);
    expect("clamp below", clamp(cast(float32) -3, 0, 10), 0);
    expect("clamp inside", clamp(cast(float32) 4, 0, 10), 4);
    expect("lerp quarter", lerp(2.0, 10.0, 0.25), 4);
    expect("lerp past the end", lerp(2.0, 10.0, 1.5), 14);
    expect("inverse_lerp quarter", inverse_lerp(4, 2, 10), 0.25);
    expect("inverse_lerp past the end", inverse_lerp(12, 2, 10), 1.25);
    expect("inverse_lerp descending", inverse_lerp(9, 10, 6), 0.25);
    expect("inverse_lerp zero width", inverse_lerp(3, 5, 5), 0);
    expect("remap", remap(4, 2, 10, 100, 200), 125);
    expect("remap descending", remap(4, 2, 10, 200, 100), 175);
    expect("remap zero width", remap(3, 5, 5, 100, 200), 100);
    expect("wrap above", wrap(11, 0, 10), 1);
    expect("wrap below", wrap(-1, 0, 10), 9);
    expect("wrap several turns below", wrap(-25, 0, 10), 5);
    expect("wrap at the upper bound", wrap(10, 0, 10), 0);
    expect("wrap offset range", wrap(-190, -180, 180), 170);
    expect("wrap just below the range", wrap(-1.0e-9, 0, 10), 0);
    expect("wrap zero width", wrap(7, 3, 3), 3);
    print("Scalars\n");
}

check_nearly_equal :: () {
    expect("large difference inside tolerance", nearly_equal(1000000, 1000000.5));
    expect("large negative difference inside tolerance", nearly_equal(-1000000, -1000000.5));
    expect("large difference outside tolerance", !nearly_equal(1000000, 1000002));
    expect("small difference inside tolerance", nearly_equal(0, 0.0000005));
    expect("small difference outside tolerance", !nearly_equal(0, 0.000002));
    expect("caller tolerance", nearly_equal(1, 1.05, 0.1));
    expect("equal infinities", nearly_equal(FLOAT32_INFINITY, FLOAT32_INFINITY));
    expect("infinity and one", !nearly_equal(FLOAT32_INFINITY, 1));
    expect("NaN", !nearly_equal(FLOAT32_NAN, FLOAT32_NAN));

    expect("Vector2 inside tolerance", nearly_equal(Vector2.{1000000, 0}, .{1000000.5, 0.0000005}));
    expect("Vector2 x", !nearly_equal(Vector2.{1, 2}, .{1.1, 2}));
    expect("Vector2 y", !nearly_equal(Vector2.{1, 2}, .{1, 2.1}));
    expect("Vector3 inside tolerance", nearly_equal(Vector3.{1000000, 0, 3}, .{1000000.5, 0.0000005, 3}));
    expect("Vector3 x", !nearly_equal(Vector3.{1, 2, 3}, .{1.1, 2, 3}));
    expect("Vector3 y", !nearly_equal(Vector3.{1, 2, 3}, .{1, 2.1, 3}));
    expect("Vector3 z", !nearly_equal(Vector3.{1, 2, 3}, .{1, 2, 3.1}));
    expect("Vector4 inside tolerance", nearly_equal(Vector4.{1000000, 0, 3, 4}, .{1000000.5, 0.0000005, 3, 4}));
    expect("Vector4 x", !nearly_equal(Vector4.{1, 2, 3, 4}, .{1.1, 2, 3, 4}));
    expect("Vector4 y", !nearly_equal(Vector4.{1, 2, 3, 4}, .{1, 2.1, 3, 4}));
    expect("Vector4 z", !nearly_equal(Vector4.{1, 2, 3, 4}, .{1, 2, 3.1, 4}));
    expect("Vector4 w", !nearly_equal(Vector4.{1, 2, 3, 4}, .{1, 2, 3, 4.1}));
    print("Near equality\n");
}

check_components :: ($T: Type) {
    a := lanes(T, 6, -8, 12, -24);
    b := lanes(T, 2, 4, -3, 6);
    expect("vector + vector", a + b, lanes(T, 8, -4, 9, -18));
    expect("vector - vector", a - b, lanes(T, 4, -12, 15, -30));
    expect("vector * vector", a * b, lanes(T, 12, -32, -36, -144));
    expect("vector / vector", a / b, lanes(T, 3, -2, -4, -4));
    expect("vector + scalar", a + 3, lanes(T, 9, -5, 15, -21));
    expect("scalar + vector", 3 + a, lanes(T, 9, -5, 15, -21));
    expect("vector - scalar", a - 3, lanes(T, 3, -11, 9, -27));
    expect("scalar - vector", 3 - a, lanes(T, -3, 11, -9, 27));
    expect("vector * scalar", a * 3, lanes(T, 18, -24, 36, -72));
    expect("scalar * vector", 3 * a, lanes(T, 18, -24, 36, -72));
    expect("vector / scalar", a / 2, lanes(T, 3, -4, 6, -12));
    expect("scalar / vector", 24 / a, lanes(T, 4, -3, 2, -1));
    expect("reciprocal", 1 / b, lanes(T, 0.5, 0.25, -0.33333333, 0.16666667));
    expect("-vector", -a, lanes(T, -6, 8, -12, 24));

    low := lanes(T, 1, -7, 3, -8);
    high := lanes(T, 2, -5, 4, 8);
    expect("min_components", min_components(lanes(T, 1, -5, 4, -8), lanes(T, 2, -7, 3, 8)), low);
    expect("max_components", max_components(lanes(T, 1, -5, 4, -8), lanes(T, 2, -7, 3, 8)), high);
    expect("min_components NaN", min_components(lanes(T, FLOAT32_NAN, 1, 1, 1), lanes(T, 2, FLOAT32_NAN, 3, 3)), lanes(T, 2, 1, 1, 1));
    expect("max_components NaN", max_components(lanes(T, FLOAT32_NAN, 1, 1, 1), lanes(T, 2, FLOAT32_NAN, 3, 3)), lanes(T, 2, 1, 3, 3));
    expect("clamp_components", clamp_components(lanes(T, 9, -9, 3.5, 0), low, high), lanes(T, 2, -7, 3.5, 0));
    expect("clamp_components reversed bounds", clamp_components(lanes(T, 1.5, -6, 3.5, 0), high, low), low);

    start := lanes(T, 2, 10, -4, 0);
    end := lanes(T, 10, 2, 4, 8);
    expect("lerp quarter", lerp(start, end, 0.25), lanes(T, 4, 8, -2, 2));
    expect("lerp past the end", lerp(start, end, 2), lanes(T, 18, -6, 12, 16));
    print("% components\n", T);
}

check_sizes :: () {
    expect("Vector2 dot", dot(Vector2.{1, 2}, .{5, -6}), -7);
    expect("Vector3 dot", dot(Vector3.{1, 2, 3}, .{5, -6, 7}), 14);
    expect("Vector4 dot", dot(Vector4.{1, 2, 3, 4}, .{5, -6, 7, 8}), 46);
    expect("Vector2 length", length(Vector2.{3, -4}), 5);
    expect("Vector3 length", length(Vector3.{2, 3, -6}), 7);
    expect("Vector4 length", length(Vector4.{1, 2, 4, -10}), 11);
    expect("Vector2 length_squared", length_squared(Vector2.{3, -4}), 25);
    expect("Vector3 length_squared", length_squared(Vector3.{2, 3, -6}), 49);
    expect("Vector4 length_squared", length_squared(Vector4.{1, 2, 3, 4}), 30);
    expect("Vector2 distance", distance(Vector2.{1, 1}, .{4, -3}), 5);
    expect("Vector3 distance", distance(Vector3.{1, 1, 1}, .{3, 4, -5}), 7);
    expect("Vector4 distance", distance(Vector4.{1, 2, 3, 4}, .{1, 2, 3, 1}), 3);
    expect("Vector2 distance_squared", distance_squared(Vector2.{1, 1}, .{4, -3}), 25);
    expect("Vector3 distance_squared", distance_squared(Vector3.{1, 1, 1}, .{3, 4, -5}), 49);
    expect("Vector4 distance_squared", distance_squared(Vector4.{1, 2, 3, 4}, .{1, 2, 3, 1}), 9);
    expect("length of a large vector", length(Vector2.{3.0e30, 4.0e30}), 5.0e30);
    expect("length of a tiny vector", length(Vector2.{3.0e-30, 4.0e-30}) * 1.0e30, 5);

    expect("Vector2 normalize", normalize(Vector2.{3, -4}), .{0.6, -0.8});
    expect("Vector3 normalize", normalize(Vector3.{0, 3, -4}), .{0, 0.6, -0.8});
    expect("Vector4 normalize", normalize(Vector4.{1, 1, -1, 1}), .{0.5, 0.5, -0.5, 0.5});
    expect("Vector4 normalize w", normalize(Vector4.{0, 0, 0, -2}), .{0, 0, 0, -1});
    expect("Vector2 normalize zero", normalize(Vector2.{}), .{0, 0});
    expect("Vector3 normalize zero", normalize(Vector3.{}), .{0, 0, 0});
    expect("Vector4 normalize zero", normalize(Vector4.{}), .{0, 0, 0, 0});
    expect("normalize a large vector", normalize(Vector3.{0, 3.0e30, 4.0e30}), .{0, 0.6, 0.8});
    expect("normalize a tiny vector", normalize(Vector3.{0, 3.0e-30, 4.0e-30}), .{0, 0.6, 0.8});

    expect("clamp_length above", clamp_length(Vector2.{3, -4}, 1, 2), .{1.2, -1.6});
    expect("clamp_length below", clamp_length(Vector2.{3, -4}, 10, 20), .{6, -8});
    expect("clamp_length inside", clamp_length(Vector2.{3, -4}, 1, 10), .{3, -4});
    expect("clamp_length zero", clamp_length(Vector2.{}, 1, 2), .{0, 0});
    expect("Vector3 clamp_length", clamp_length(Vector3.{2, 3, 6}, 1, 3.5), .{1, 1.5, 3});
    expect("Vector4 clamp_length", clamp_length(Vector4.{1, 2, 4, 10}, 22, 30), .{2, 4, 8, 20});
    print("Lengths and distances\n");
}

check_movement :: () {
    origin := Vector2.{0, 0};
    target := Vector2.{3, 4};
    expect("move part way", move_towards(origin, target, 2), .{1.2, 1.6});
    expect("move zero distance", move_towards(origin, target, 0), origin);
    expect("move the exact distance", move_towards(origin, target, 5), target);
    expect("move past the target", move_towards(origin, target, 9), target);
    expect("move away", move_towards(origin, target, -5), .{-3, -4});
    expect("move away while on the target", move_towards(target, target, -5), target);
    expect("Vector3 move", move_towards(Vector3.{1, 1, 1}, .{3, 4, 7}, 3.5), .{2, 2.5, 4});
    expect("Vector3 stop", move_towards(Vector3.{1, 1, 1}, .{3, 4, 7}, 8), .{3, 4, 7});
    expect("Vector4 move", move_towards(Vector4.{}, .{1, 2, 4, 10}, 5.5), .{0.5, 1, 2, 5});
    expect("Vector4 stop", move_towards(Vector4.{}, .{1, 2, 4, 10}, 12), .{1, 2, 4, 10});

    start, start_tangent := Vector3.{64, 0, 0}, Vector3.{0, 64, 0};
    end, end_tangent := Vector3.{0, 0, 64}, Vector3.{64, 0, 0};
    expect("cubic_hermite start", cubic_hermite(start, start_tangent, end, end_tangent, 0), start);
    expect("cubic_hermite end", cubic_hermite(start, start_tangent, end, end_tangent, 1), end);
    expect("cubic_hermite quarter", cubic_hermite(start, start_tangent, end, end_tangent, 0.25), .{51, 9, 10});
    print("Movement\n");
}

check_directions :: () {
    expect("Vector2 cross", cross(Vector2.{1, 2}, .{3, 4}), -2);
    expect("x cross y", cross(Vector3.{1, 0, 0}, .{0, 1, 0}), .{0, 0, 1});
    expect("y cross x", cross(Vector3.{0, 1, 0}, .{1, 0, 0}), .{0, 0, -1});
    expect("Vector3 cross", cross(Vector3.{1, 2, 3}, .{4, 5, 6}), .{-3, 6, -3});

    expect("signed_angle x to y", signed_angle(.{1, 0}, .{0, 1}), QUARTER_TURN);
    expect("signed_angle y to x", signed_angle(.{0, 1}, .{1, 0}), -QUARTER_TURN);
    expect("signed_angle lengths", signed_angle(.{2, 0}, .{3, 3}), QUARTER_TURN / 2);
    expect("signed_angle opposite", signed_angle(.{1, 0}, .{-1, 0}), QUARTER_TURN * 2);
    expect("signed_angle zero", signed_angle(.{0, 0}, .{-1, -1}), 0);
    expect("line_angle down", line_angle(.{0, 0}, .{0, 1}), -QUARTER_TURN);
    expect("line_angle up right", line_angle(.{1, 1}, .{2, 0}), QUARTER_TURN / 2);
    expect("line_angle left", line_angle(.{0, 0}, .{-1, 0}), -QUARTER_TURN * 2);
    expect("line_angle same point", line_angle(.{3, 4}, .{3, 4}), 0);
    expect("angle_between x and y", angle_between(.{1, 0, 0}, .{0, 1, 0}), QUARTER_TURN);
    expect("angle_between y and x", angle_between(.{0, 1, 0}, .{1, 0, 0}), QUARTER_TURN);
    expect("angle_between lengths", angle_between(.{2, 0, 0}, .{3, 0, 3}), QUARTER_TURN / 2);
    expect("angle_between opposite", angle_between(.{1, 2, 3}, .{-1, -2, -3}), QUARTER_TURN * 2);
    expect("angle_between nearly parallel", angle_between(.{1, 0, 0}, .{1, 0.0001, 0}), 0.0001, tolerance = 1.0e-9);
    expect("angle_between zero", angle_between(.{0, 0, 0}, .{-1, -1, -1}), 0);

    expect("project_onto x", project_onto(Vector3.{2, 3, 0}, .{1, 0, 0}), .{2, 0, 0});
    expect("reject_from x", reject_from(Vector3.{2, 3, 0}, .{1, 0, 0}), .{0, 3, 0});
    expect("project_onto diagonal", project_onto(Vector3.{1, 2, 3}, .{1, 1, 0}), .{1.5, 1.5, 0});
    expect("reject_from diagonal", reject_from(Vector3.{1, 2, 3}, .{1, 1, 0}), .{-0.5, 0.5, 3});
    expect("project_onto zero", project_onto(Vector3.{1, 2, 3}, .{}), .{0, 0, 0});
    expect("reject_from zero", reject_from(Vector3.{1, 2, 3}, .{}), .{1, 2, 3});

    expect("perpendicular smallest x", perpendicular(.{1, 2, 3}), .{0, 3, -2});
    expect("perpendicular smallest y", perpendicular(.{3, 1, 2}), .{-2, 0, 3});
    expect("perpendicular smallest z", perpendicular(.{3, 2, 1}), .{2, -3, 0});
    expect("perpendicular magnitudes", perpendicular(.{-5, 1, 2}), .{-2, 0, -5});
    expect("perpendicular three-way tie", perpendicular(.{1, 1, 1}), .{0, 1, -1});
    expect("perpendicular y and z tie", perpendicular(.{2, 1, 1}), .{-1, 0, 2});

    first, second := orthonormalize(.{0, 0, 5}, .{3, 4, 9});
    expect("orthonormalize first", first, .{0, 0, 1});
    expect("orthonormalize second", second, .{0.6, 0.8, 0});
    _, second = orthonormalize(.{2, -0.5, 3}, .{2, -0.5, 3});
    expect("orthonormalize parallel", second, .{0, 0, 0});
    print("Directions and angles\n");
}

check_surfaces :: () {
    expect("Vector2 reflect", reflect(Vector2.{2, -3}, .{0, 1}), .{2, 3});
    expect("Vector2 reflect slope", reflect(Vector2.{5, 0}, .{0.6, 0.8}), .{1.4, -4.8});
    expect("Vector3 reflect", reflect(Vector3.{1, 0, 5}, .{0, 0.6, 0.8}), .{1, -4.8, -1.4});
    expect("refract same medium", refract(Vector2.{0.6, -0.8}, .{0, 1}, 1), .{0.6, -0.8});
    expect("Vector2 refract", refract(Vector2.{0.6, -0.8}, .{0, 1}, 0.5), .{0.3, -0.9539392});
    expect("Vector2 total internal reflection", refract(Vector2.{0.6, -0.8}, .{0, 1}, 2), .{0, 0});
    expect("Vector3 refract", refract(Vector3.{0, 0.6, -0.8}, .{0, 0, 1}, 0.5), .{0, 0.3, -0.9539392});
    expect("Vector3 total internal reflection", refract(Vector3.{0, 0.6, -0.8}, .{0, 0, 1}, 2), .{0, 0, 0});

    a, b, c := Vector3.{1, 1, 5}, Vector3.{5, 1, 5}, Vector3.{1, 3, 5};
    weights, ok := barycentric(.{1.4, 2, 5}, a, b, c);
    expect("barycentric accepts a triangle", ok);
    expect("barycentric inside", weights, .{0.4, 0.1, 0.5});
    expect("barycentric outside", barycentric(.{5, 3, 5}, a, b, c), .{-1, 1, 1});
    weights, ok = barycentric(.{4.0e-21, 1.0e-20, 0}, .{}, .{4.0e-20, 0, 0}, .{0, 2.0e-20, 0});
    expect("barycentric accepts a tiny triangle", ok);
    expect("barycentric tiny", weights, .{0.4, 0.1, 0.5});
    weights, ok = barycentric(.{1, 1, 1}, .{0, 0, 0}, .{0.1, 0.2, 0.3}, .{0.3, 0.6, 0.9});
    expect("barycentric rejects a line", !ok);
    expect("barycentric line weights", weights, .{0, 0, 0});
    weights, ok = barycentric(a, a, a, a);
    expect("barycentric rejects a point", !ok);
    for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY] {
        weights, ok = barycentric(.{bad, 2, 5}, a, b, c);
        expect("barycentric rejects a non-finite point", !ok);
        expect("barycentric non-finite point weights", weights, .{0, 0, 0});
        weights, ok = barycentric(a, a, b, .{1, bad, 5});
        expect("barycentric rejects a non-finite corner", !ok);
        expect("barycentric non-finite corner weights", weights, .{0, 0, 0});
    }
    weights, ok = barycentric(.{}, .{-2.0e38, 0, 0}, .{2.0e38, 0, 0}, .{0, 2.0e38, 0});
    expect("barycentric rejects a side past float32", !ok);
    expect("barycentric long side weights", weights, .{0, 0, 0});
    for far: Vector3.[.{2.0e20, 2.0e20, 0}, .{4.0e20, -3.0e20, 0}, .{-3.0e20, 4.0e20, 0}] {
        weights, ok = barycentric(far, .{}, .{1.0e-18, 0, 0}, .{0, 1.0e-18, 0});
        expect("barycentric rejects one weight past float32", !ok);
        expect("barycentric large weights", weights, .{0, 0, 0});
    }
    print("Surfaces and triangles\n");
}

check_rotations :: () {
    v := Vector3.{1, 2, 3};
    expect("Vector2 rotate", rotate(Vector2.{2, -3}, QUARTER_TURN), .{3, 2});
    expect("identity quaternion", rotate(v, mrknlib.Quaternion.{}), v);
    expect("quarter turn quaternion", rotate(v, .{0, 0, 0.70710678, 0.70710678}), .{-2, 1, 3});
    expect("third turn quaternion", rotate(v, .{0.5, 0.5, 0.5, 0.5}), .{3, 1, 2});
    expect("quaternion length scales", vector3_rotate_by_quaternion(v, .{0, 0, 0, 2}), .{4, 8, 12});
    expect("long axis", vector3_rotate_by_axis_angle(v, .{0, 0, 5}, QUARTER_TURN), .{-2, 1, 3});
    expect("diagonal axis", vector3_rotate_by_axis_angle(v, .{1, 1, 1}, 2.0943951), .{3, 1, 2});
    expect("zero axis", vector3_rotate_by_axis_angle(v, .{}, QUARTER_TURN), v);
    print("Rotations\n");
}

check_matrix :: () {
    matrix := Matrix.{1, 4, 7, 11, 2, 5, 8, 12, 3, 6, 10, 13, 9, 9, 9, 1};
    expect("vector2_transform", vector2_transform(.{1, 2}, matrix), .{20, 24});
    expect("vector3_transform", vector3_transform(.{1, 2, 3}, matrix), .{41, 48, 58});
    expect("matrix_identity keeps a point", vector3_transform(.{1, 2, 3}, matrix_identity()), .{1, 2, 3});

    v := Vector3.{1, 2, 3};
    expect("Vector3 floats", (cast(*[3] float32) *v).*, float32.[1, 2, 3], 0);
    expect("Matrix floats", transpose(matrix).floats, float32.[1, 2, 3, 9, 4, 5, 6, 9, 7, 8, 10, 9, 11, 12, 13, 1], 0);
    print("Matrix points and packed floats\n");
}

check_constants :: () {
    expect("Vector4Zeros", Vector4.{}, .{0, 0, 0, 0});
    identity := mrknlib.Quaternion.{};
    zero := mrknlib.Quaternion.{w = 0};
    expect("QuaternionUnitX", (cast(*[4] float32) *identity).*, float32.[0, 0, 0, 1], 0);
    expect("QuaternionZeros", (cast(*[4] float32) *zero).*, float32.[0, 0, 0, 0], 0);
    expect("QuaternionOnes", vector3_rotate_by_quaternion(Vector3.{1, 2, 3}, .{1, 1, 1, 1}), .{12, 4, 8});
    expect("MatrixUnit", matrix_identity().floats, float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], 0);
    expect("PI", PI, 3.1415927);
    expect("DEG2RAD", 90 * DEG2RAD, 1.5707963);
    expect("RAD2DEG", 1.0471976 * RAD2DEG, 60);
    print("Constants\n");
}

main :: () {
    check_scalars();
    check_nearly_equal();
    check_components(Vector2);
    check_components(Vector3);
    check_components(Vector4);
    check_sizes();
    check_movement();
    check_directions();
    check_surfaces();
    check_rotations();
    check_matrix();
    check_constants();
    print("PASS vector math\n");
}
