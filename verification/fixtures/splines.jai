#import "Basic";
#import "Math";
#import "Random";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

expect :: (name: string, actual: Vector2, expected: Vector2, tolerance: float32 = 0.000002) {
    if nearly_equal(actual, expected, tolerance) return;
    print("FAIL % expected %, got %\n", name, expected, actual);
    exit(1);
}

check_lines :: () {
    start, end := Vector2.{2, 10}, Vector2.{10, -6};
    expect("line start", lerp(start, end, 0), start);
    expect("line quarter", lerp(start, end, 0.25), .{4, 6});
    expect("line end", lerp(start, end, 1), end);
    expect("line past the end", lerp(start, end, 2), .{18, -22});
    expect("line before the start", lerp(start, end, -1), .{-6, 26});
    print("Lines\n");
}

check_quadratic_beziers :: () {
    start, control, end := Vector2.{0, 0}, Vector2.{2, 4}, Vector2.{4, 0};
    expect("example quadratic", get_spline_point_bezier_quadratic(start, control, end, 0.5), .{2, 2});
    start, control, end = Vector2.{16, 0}, Vector2.{0, 16}, Vector2.{32, -16};
    expect("quadratic start", get_spline_point_bezier_quadratic(start, control, end, 0), start);
    expect("quadratic quarter", get_spline_point_bezier_quadratic(start, control, end, 0.25), .{11, 5});
    expect("quadratic end", get_spline_point_bezier_quadratic(start, control, end, 1), end);
    expect("quadratic past the end", get_spline_point_bezier_quadratic(start, control, end, 2), .{144, -128});
    expect("quadratic before the start", get_spline_point_bezier_quadratic(start, control, end, -1), .{96, -80});
    print("Quadratic Bezier\n");
}

check_cubic_beziers :: () {
    start, start_control, end_control, end := Vector2.{0, 64}, Vector2.{64, 0}, Vector2.{0, 128}, Vector2.{64, 64};
    expect("cubic start", get_spline_point_bezier_cubic(start, start_control, end_control, end, 0), start);
    expect("cubic quarter", get_spline_point_bezier_cubic(start, start_control, end_control, end, 0.25), .{28, 46});
    expect("cubic middle", get_spline_point_bezier_cubic(start, start_control, end_control, end, 0.5), .{32, 64});
    expect("cubic end", get_spline_point_bezier_cubic(start, start_control, end_control, end, 1), end);
    expect("cubic before the start", get_spline_point_bezier_cubic(start, start_control, end_control, end, -1), .{-832, 1216});
    print("Cubic Bezier\n");
}

check_catmull_roms :: () {
    before, start, end, after := Vector2.{128, 0}, Vector2.{0, 128}, Vector2.{128, 256}, Vector2.{0, 128};
    expect("Catmull-Rom start", get_spline_point_catmull_rom(before, start, end, after, 0), start);
    expect("Catmull-Rom quarter", get_spline_point_catmull_rom(before, start, end, after, 0.25), .{20, 166});
    expect("Catmull-Rom end", get_spline_point_catmull_rom(before, start, end, after, 1), end);
    expect("Catmull-Rom past the end", get_spline_point_catmull_rom(before, start, end, after, 2), .{-512, -128});
    large := Vector2.{3.0e38, -3.0e38};
    expect("Catmull-Rom near the float32 limit", get_spline_point_catmull_rom(large, large, large, large, 0.5), large);
    print("Catmull-Rom\n");
}

check_b_splines :: () {
    first, second, third, fourth := Vector2.{384, 0}, Vector2.{0, 384}, Vector2.{384, 768}, Vector2.{0, 384};
    expect("B-spline start", get_spline_point_basis(first, second, third, fourth, 0), .{128, 384});
    expect("B-spline quarter", get_spline_point_basis(first, second, third, fourth, 0.25), .{148, 478});
    expect("B-spline end", get_spline_point_basis(first, second, third, fourth, 1), .{256, 640});
    expect("B-spline past the end", get_spline_point_basis(first, second, third, fourth, 2), .{-384, 128});
    print("B-spline\n");
}

random_point :: () -> Vector2 {
    return .{random_get_within_range(-100, 100), random_get_within_range(-100, 100)};
}

to_raylib :: (v: Vector2) -> Raylib.Vector2 { return .{v.x, v.y}; }
from_raylib :: (v: Raylib.Vector2) -> Vector2 { return .{v.x, v.y}; }

compare_with_raylib :: () {
    random_seed(20261225);
    for 1..100000 {
        a, b, c, d := random_point(), random_point(), random_point(), random_point();
        p, q, r, s := to_raylib(a), to_raylib(b), to_raylib(c), to_raylib(d);
        t := random_get_within_range(-1, 2);
        tolerance : float32 = 0.0005;
        expect("raylib line", get_spline_point_linear(a, b, t), from_raylib(Raylib.GetSplinePointLinear(p, q, t)), tolerance);
        expect("raylib quadratic", get_spline_point_bezier_quadratic(a, b, c, t), from_raylib(Raylib.GetSplinePointBezierQuadratic(p, q, r, t)), tolerance);
        expect("raylib cubic", get_spline_point_bezier_cubic(a, b, c, d, t), from_raylib(Raylib.GetSplinePointBezierCubic(p, q, r, s, t)), tolerance);
        expect("raylib Catmull-Rom", get_spline_point_catmull_rom(a, b, c, d, t), from_raylib(Raylib.GetSplinePointCatmullRom(p, q, r, s, t)), tolerance);
        expect("raylib B-spline", get_spline_point_basis(a, b, c, d, t), from_raylib(Raylib.GetSplinePointBasis(p, q, r, s, t)), tolerance);
    }
    print("raylib comparison\n");
}

main :: () {
    check_lines();
    check_quadratic_beziers();
    check_cubic_beziers();
    check_catmull_roms();
    check_b_splines();
    compare_with_raylib();
    print("PASS splines\n");
}
