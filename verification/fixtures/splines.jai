#import "Basic";
#import "Math";
#import "Random";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

expect :: (name: string, actual: Vec2, expected: Vec2, tolerance: float32 = 0.000002) {
    if nearly_equal(actual, expected, tolerance) return;
    print("FAIL % expected %, got %\n", name, expected, actual);
    exit(1);
}

check_lines :: () {
    start, end := Vec2.{2, 10}, Vec2.{10, -6};
    expect("line start", lerp(start, end, 0), start);
    expect("line quarter", lerp(start, end, 0.25), .{4, 6});
    expect("line end", lerp(start, end, 1), end);
    expect("line past the end", lerp(start, end, 2), .{18, -22});
    expect("line before the start", lerp(start, end, -1), .{-6, 26});
    print("Lines\n");
}

check_quadratic_beziers :: () {
    start, control, end := Vec2.{0, 0}, Vec2.{2, 4}, Vec2.{4, 0};
    expect("example quadratic", quadratic_bezier_point(start, control, end, 0.5), .{2, 2});
    start, control, end = Vec2.{16, 0}, Vec2.{0, 16}, Vec2.{32, -16};
    expect("quadratic start", quadratic_bezier_point(start, control, end, 0), start);
    expect("quadratic quarter", quadratic_bezier_point(start, control, end, 0.25), .{11, 5});
    expect("quadratic end", quadratic_bezier_point(start, control, end, 1), end);
    expect("quadratic past the end", quadratic_bezier_point(start, control, end, 2), .{144, -128});
    expect("quadratic before the start", quadratic_bezier_point(start, control, end, -1), .{96, -80});
    print("Quadratic Bezier\n");
}

check_cubic_beziers :: () {
    start, start_control, end_control, end := Vec2.{0, 64}, Vec2.{64, 0}, Vec2.{0, 128}, Vec2.{64, 64};
    expect("cubic start", cubic_bezier_point(start, start_control, end_control, end, 0), start);
    expect("cubic quarter", cubic_bezier_point(start, start_control, end_control, end, 0.25), .{28, 46});
    expect("cubic middle", cubic_bezier_point(start, start_control, end_control, end, 0.5), .{32, 64});
    expect("cubic end", cubic_bezier_point(start, start_control, end_control, end, 1), end);
    expect("cubic before the start", cubic_bezier_point(start, start_control, end_control, end, -1), .{-832, 1216});
    print("Cubic Bezier\n");
}

check_catmull_roms :: () {
    before, start, end, after := Vec2.{128, 0}, Vec2.{0, 128}, Vec2.{128, 256}, Vec2.{0, 128};
    expect("Catmull-Rom start", catmull_rom_point(before, start, end, after, 0), start);
    expect("Catmull-Rom quarter", catmull_rom_point(before, start, end, after, 0.25), .{20, 166});
    expect("Catmull-Rom end", catmull_rom_point(before, start, end, after, 1), end);
    expect("Catmull-Rom past the end", catmull_rom_point(before, start, end, after, 2), .{-512, -128});
    large := Vec2.{3.0e38, -3.0e38};
    expect("Catmull-Rom near the float32 limit", catmull_rom_point(large, large, large, large, 0.5), large);
    print("Catmull-Rom\n");
}

check_b_splines :: () {
    first, second, third, fourth := Vec2.{384, 0}, Vec2.{0, 384}, Vec2.{384, 768}, Vec2.{0, 384};
    expect("B-spline start", b_spline_point(first, second, third, fourth, 0), .{128, 384});
    expect("B-spline quarter", b_spline_point(first, second, third, fourth, 0.25), .{148, 478});
    expect("B-spline end", b_spline_point(first, second, third, fourth, 1), .{256, 640});
    expect("B-spline past the end", b_spline_point(first, second, third, fourth, 2), .{-384, 128});
    print("B-spline\n");
}

random_point :: () -> Vec2 {
    return .{random_get_within_range(-100, 100), random_get_within_range(-100, 100)};
}

to_raylib :: (v: Vec2) -> Raylib.Vector2 { return .{v.x, v.y}; }
from_raylib :: (v: Raylib.Vector2) -> Vec2 { return .{v.x, v.y}; }

compare_with_raylib :: () {
    random_seed(20261225);
    for 1..100000 {
        a, b, c, d := random_point(), random_point(), random_point(), random_point();
        p, q, r, s := to_raylib(a), to_raylib(b), to_raylib(c), to_raylib(d);
        t := random_get_within_range(-1, 2);
        tolerance : float32 = 0.0005;
        expect("raylib line", lerp(a, b, t), from_raylib(Raylib.GetSplinePointLinear(p, q, t)), tolerance);
        expect("raylib quadratic", quadratic_bezier_point(a, b, c, t), from_raylib(Raylib.GetSplinePointBezierQuadratic(p, q, r, t)), tolerance);
        expect("raylib cubic", cubic_bezier_point(a, b, c, d, t), from_raylib(Raylib.GetSplinePointBezierCubic(p, q, r, s, t)), tolerance);
        expect("raylib Catmull-Rom", catmull_rom_point(a, b, c, d, t), from_raylib(Raylib.GetSplinePointCatmullRom(p, q, r, s, t)), tolerance);
        expect("raylib B-spline", b_spline_point(a, b, c, d, t), from_raylib(Raylib.GetSplinePointBasis(p, q, r, s, t)), tolerance);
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
