#import "Basic";
#import "Math";
#import "Random";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

LARGEST : float32 : 3.4028235e38;
SMALLEST : float32 : 0h00000001;

expect :: (name: string, condition: bool) {
    if condition return;
    print("FAIL %\n", name);
    exit(1);
}

expect_point :: (name: string, actual: Vector2, hit: bool, expected: Vector2) {
    if hit && actual.x == expected.x && actual.y == expected.y return;
    print("FAIL % expected %, got % %\n", name, expected, actual, hit);
    exit(1);
}

expect_no_point :: (name: string, actual: Vector2, hit: bool) {
    if !hit && actual.x == 0 && actual.y == 0 return;
    print("FAIL % expected no point, got % %\n", name, actual, hit);
    exit(1);
}

expect_rectangle :: (name: string, actual: Rectangle, hit: bool, expected: Rectangle) {
    if hit && same_rectangle(actual, expected) return;
    print("FAIL % expected %, got % %\n", name, expected, actual, hit);
    exit(1);
}

expect_no_rectangle :: (name: string, actual: Rectangle, hit: bool) {
    if !hit && same_rectangle(actual, .{0, 0, 0, 0}) return;
    print("FAIL % expected no rectangle, got % %\n", name, actual, hit);
    exit(1);
}

same_rectangle :: (a: Rectangle, b: Rectangle) -> bool {
    return a.x == b.x && a.y == b.y && a.width == b.width && a.height == b.height;
}

check_rectangles :: () {
    expect("Rectangle defaults", same_rectangle(.{}, .{0, 0, 0, 0}));

    room := Rectangle.{2, 10, 4, 3};
    expect("point inside a rectangle", check_collision_point_rec(.{3, 11}, room));
    expect("point on the left edge", check_collision_point_rec(.{2, 11}, room));
    expect("point on the top edge", check_collision_point_rec(.{3, 10}, room));
    expect("point on the top left corner", check_collision_point_rec(.{2, 10}, room));
    expect("point just inside the far corner", check_collision_point_rec(.{5.999, 12.999}, room));
    expect("point on the right edge", !check_collision_point_rec(.{6, 11}, room));
    expect("point on the bottom edge", !check_collision_point_rec(.{3, 13}, room));
    expect("point left of a rectangle", !check_collision_point_rec(.{1.999, 11}, room));
    expect("point above a rectangle", !check_collision_point_rec(.{3, 9.999}, room));

    box := Rectangle.{0, 0, 4, 4};
    shared, hit := overlap_of(box, .{3, 2, 4, 4});
    expect("example overlap", check_collision_recs(box, .{3, 2, 4, 4}));
    expect_rectangle("example intersection", shared, hit, .{3, 2, 1, 2});
    for Rectangle.[.{5, 2, 4, 4}, .{4, 0, 4, 4}, .{-4, 0, 4, 4}, .{0, 4, 4, 4}, .{0, -4, 4, 4}, .{4, 4, 4, 4}, .{0, 9, 4, 4}] {
        expect("rectangles that touch or miss", !check_collision_recs(box, it));
        shared, hit = overlap_of(box, it);
        expect_no_rectangle("intersection of rectangles that touch or miss", shared, hit);
    }
    Neighbor :: struct { other, expected: Rectangle; }
    for Neighbor.[.{.{3.75, 0, 4, 4}, .{3.75, 0, 0.25, 4}}, .{.{-3.75, 0, 4, 4}, .{0, 0, 0.25, 4}},
                  .{.{0, 3.75, 4, 4}, .{0, 3.75, 4, 0.25}}, .{.{0, -3.75, 4, 4}, .{0, 0, 4, 0.25}},
                  .{.{1, 2, 2, 1}, .{1, 2, 2, 1}}, .{.{-1, -2, 9, 8}, .{0, 0, 4, 4}},
                  .{.{1, -5, 2, 20}, .{1, 0, 2, 4}}] {
        expect("rectangles that share an area", check_collision_recs(box, it.other));
        shared, hit = overlap_of(box, it.other);
        expect_rectangle("intersection of rectangles that share an area", shared, hit, it.expected);
        shared, hit = overlap_of(it.other, box);
        expect_rectangle("intersection in the other order", shared, hit, it.expected);
    }

    expect("empty rectangle strictly inside", check_collision_recs(box, .{2, 2, 0, 0}));
    expect("empty rectangle on the edge", !check_collision_recs(box, .{0, 2, 0, 0}));
    shared, hit = overlap_of(box, .{2, 2, 0, 0});
    expect_no_rectangle("intersection with an empty rectangle", shared, hit);
    expect("point in an empty rectangle", !check_collision_point_rec(.{2, 2}, .{2, 2, 0, 0}));
    for Rectangle.[.{3, 1, -2, 2}, .{1, 3, 2, -2}] {
        expect("point in a negative rectangle", !check_collision_point_rec(.{2, 2}, it));
        expect("overlap with a negative rectangle", !check_collision_recs(box, it));
        expect("overlap from a negative rectangle", !check_collision_recs(it, box));
        shared, hit = overlap_of(box, it);
        expect_no_rectangle("intersection with a negative rectangle", shared, hit);
        expect("circle on a negative rectangle", !check_collision_circle_rec(.{2, 2}, 1, it));
    }

    tile := Rectangle.{0.1, 0.1, 0.3, 0.3};
    next := Rectangle.{tile.x + tile.width, 0.1, 0.3, 0.3};
    below := Rectangle.{0.1, tile.y + tile.height, 0.3, 0.3};
    expect("tile laid to the right", !check_collision_recs(tile, next));
    expect("tile laid below", !check_collision_recs(tile, below));
    expect("shared edge belongs to the next tile", !check_collision_point_rec(.{next.x, 0.2}, tile) && check_collision_point_rec(.{next.x, 0.2}, next));

    far := Rectangle.{3.0e38, 3.0e38, 3.0e38, 3.0e38};
    expect("point in a rectangle past the float32 range", check_collision_point_rec(.{3.2e38, 3.2e38}, far));
    shared, hit = overlap_of(far, far);
    expect_rectangle("rectangle past the float32 range", shared, hit, far);
    wide := Rectangle.{-8.507062e37, -8.507062e37, LARGEST, LARGEST};
    shared, hit = overlap_of(wide, wide);
    expect_rectangle("largest rectangle", shared, hit, wide);
    print("Rectangles\n");
}

check_circles :: () {
    center := Vector2.{10, 20};
    expect("point at the center", check_collision_point_circle(center, center, 5));
    expect("point on the rim", check_collision_point_circle(.{13, 24}, center, 5));
    expect("point on the left of the rim", check_collision_point_circle(.{5, 20}, center, 5));
    expect("point past the rim", !check_collision_point_circle(.{13, 24.001}, center, 5));
    expect("point past the rim along x", !check_collision_point_circle(.{15.001, 20}, center, 5));
    expect("point on an empty circle", check_collision_point_circle(center, center, 0));
    expect("point beside an empty circle", !check_collision_point_circle(.{10, 20.001}, center, 0));
    expect("point in a negative circle", !check_collision_point_circle(center, center, -5));
    expect("decimal point on the rim", check_collision_point_circle(.{0.3, 0.4}, .{0, 0}, 0.5));

    expect("circles touching along a diagonal", check_collision_circles(center, 2, .{13, 24}, 3));
    expect("circles just apart", !check_collision_circles(center, 2, .{13, 24}, 2.999));
    expect("circle inside a circle", check_collision_circles(center, 9, .{11, 20}, 1));
    expect("points as circles", check_collision_circles(center, 0, center, 0));
    expect("negative first circle", !check_collision_circles(center, -1, .{11, 20}, 4));
    expect("negative second circle", !check_collision_circles(.{11, 20}, 4, center, -1));

    for scale: float32.[1.0e-30, 1.0e30] {
        expect("point inside at an extreme scale", check_collision_point_circle(Vector2.{2, 4} * scale, .{}, 5 * scale));
        expect("point outside at an extreme scale", !check_collision_point_circle(Vector2.{4, 4} * scale, .{}, 5 * scale));
        expect("circles apart at an extreme scale", !check_collision_circles(.{}, 2 * scale, Vector2.{4, 4} * scale, 3 * scale));
        expect("circles overlapping at an extreme scale", check_collision_circles(.{}, 2 * scale, Vector2.{2, 4} * scale, 3 * scale));
    }
    expect("circles across the float32 range", check_collision_circles(.{-3.0e38, 0}, 3.0e38, .{3.0e38, 0}, 3.1e38));
    expect("circles apart across the float32 range", !check_collision_circles(.{-3.0e38, 0}, 2.0e38, .{3.0e38, 0}, 3.0e38));

    room := Rectangle.{2, 10, 4, 6};
    expect("circle inside a rectangle", check_collision_circle_rec(.{4, 12}, 0.5, room));
    expect("circle around a rectangle", check_collision_circle_rec(.{4, 12}, 50, room));
    for Vector2.[.{-3, 12}, .{11, 12}, .{4, 5}, .{4, 21}, .{-1, 6}, .{9, 6}, .{-1, 20}, .{9, 20}] {
        expect("circle touching a side or corner", check_collision_circle_rec(it, 5, room));
        expect("circle short of a side or corner", !check_collision_circle_rec(it, 4.999, room));
    }
    expect("circle in the corner of the bounds", !check_collision_circle_rec(.{-2, 6}, 5, room));
    expect("empty circle on the far corner", check_collision_circle_rec(.{6, 16}, 0, room));
    expect("empty circle past the far edge", !check_collision_circle_rec(.{6.001, 16}, 0, room));
    expect("circle touching an empty rectangle", check_collision_circle_rec(.{0, 0}, 5, .{3, 4, 0, 0}));
    expect("negative circle on a rectangle", !check_collision_circle_rec(.{4, 12}, -1, room));

    distant := Rectangle.{16777216, 0, 6, 2};
    expect("circle touching a distant left edge", check_collision_circle_rec(.{16777214, 1}, 2, distant));
    expect("circle one unit short of a distant right edge", !check_collision_circle_rec(.{16777226, 1}, 3, distant));
    expect("circle past the float32 range", check_collision_circle_rec(.{-3.0e38, 0}, 3.4e38, .{1.0e37, 0, 3.0e38, 1}));
    print("Circles\n");
}

check_near_segments :: () {
    start, end := Vector2.{0, 0}, Vector2.{8, 6};
    expect("circle touching a slope", check_collision_circle_line(.{1, 7}, 5, start, end));
    expect("circle short of a slope", !check_collision_circle_line(.{1, 7}, 4.999, start, end));
    expect("circle touching a slope at a third", check_collision_circle_line(.{1, 3}, 2, .{-6, -3}, .{0, 5}));
    expect("circle over a segment", check_collision_circle_line(.{4, 3}, 1, start, end));
    expect("circle around a segment", check_collision_circle_line(.{4, 3}, 50, start, end));
    expect("circle touching the start", check_collision_circle_line(.{-3, -4}, 5, start, end));
    expect("circle short of the start", !check_collision_circle_line(.{-3, -4}, 4.999, start, end));
    expect("circle touching the end", check_collision_circle_line(.{11, 10}, 5, start, end));
    expect("circle short of the end", !check_collision_circle_line(.{11, 10}, 4.999, start, end));
    expect("circle on the line past the end", !check_collision_circle_line(.{16, 12}, 9.999, start, end));
    expect("empty circle on a segment", check_collision_circle_line(.{4, 3}, 0, start, end));
    expect("negative circle on a segment", !check_collision_circle_line(.{4, 3}, -1, start, end));
    expect("circle touching a point", check_collision_circle_line(.{3, 4}, 5, start, start));
    expect("circle short of a point", !check_collision_circle_line(.{3, 4}, 4.999, start, start));
    expect("circle on the end of a tiny segment", check_collision_circle_line(.{3.0e-8, 0}, 1.0e-8, start, .{2.0e-8, 0}));
    expect("circle touching a decimal segment", check_collision_circle_line(.{0.5, 0.8}, 0.7, .{0.1, 0.1}, .{0.9, 0.1}));
    expect("circle on a long segment", check_collision_circle_line(.{16777215, 0}, 0, .{-1, 0}, .{16777216, 0}));
    expect("circle on a long slope", check_collision_circle_line(.{16777119, 172960}, 0, .{-1, 0}, .{16777216, 172961}));
    expect("circle on a long reversed segment", check_collision_circle_line(.{16777215, 0}, 0, .{16777216, 0}, .{-1, 0}));
    expect("circle short of a huge segment", !check_collision_circle_line(.{0, 4.0e30}, 3.0e30, .{-1.0e30, 0}, .{1.0e30, 0}));

    left, right := Vector2.{2, 5}, Vector2.{8, 5};
    for reversed: 0..1 {
        expect("point on a flat segment", check_collision_point_line(.{4, 5}, left, right, 0.5));
        expect("point beside a flat segment", check_collision_point_line(.{4, 6.5}, left, right, 2));
        expect("point at the threshold below", !check_collision_point_line(.{4, 7}, left, right, 2));
        expect("point at the threshold above", !check_collision_point_line(.{4, 3}, left, right, 2));
        expect("point beside the first end", check_collision_point_line(.{2, 6}, left, right, 2));
        expect("point beside the second end", check_collision_point_line(.{8, 6}, left, right, 2));
        expect("point past the first end", !check_collision_point_line(.{1.999, 5}, left, right, 2));
        expect("point past the second end", !check_collision_point_line(.{8.001, 5}, left, right, 2));
        left, right = right, left;
    }
    top, bottom := Vector2.{5, 2}, Vector2.{5, 8};
    for reversed: 0..1 {
        expect("point beside an upright segment", check_collision_point_line(.{6.5, 2}, top, bottom, 2));
        expect("point at the threshold of an upright segment", !check_collision_point_line(.{7, 4}, top, bottom, 2));
        expect("point above an upright segment", !check_collision_point_line(.{5, 1.999}, top, bottom, 2));
        expect("point below an upright segment", !check_collision_point_line(.{5, 8.001}, top, bottom, 2));
        top, bottom = bottom, top;
    }
    expect("shallow slope at the vertical threshold", !check_collision_point_line(.{4, 4}, .{0, 0}, .{8, 4}, 2));
    expect("shallow slope inside the vertical threshold", check_collision_point_line(.{4, 4}, .{0, 0}, .{8, 4}, 2.001));
    expect("steep slope at the horizontal threshold", !check_collision_point_line(.{4, 4}, .{0, 0}, .{4, 8}, 2));
    expect("steep slope inside the horizontal threshold", check_collision_point_line(.{4, 4}, .{0, 0}, .{4, 8}, 2.001));
    expect("zero threshold", !check_collision_point_line(.{4, 5}, left, right, 0));
    expect("negative threshold", !check_collision_point_line(left, left, left, -2));
    expect("point on a point", check_collision_point_line(left, left, left, 1));
    expect("point near a point", check_collision_point_line(.{3, 4}, .{0, 0}, .{0, 0}, 5.001));
    expect("point at the threshold of a point", !check_collision_point_line(.{3, 4}, .{0, 0}, .{0, 0}, 5));
    print("Near segments\n");
}

check_distant_endpoint :: () {
    a, b := Vector2.{-1.0e20, 0}, Vector2.{0, 0};
    c, d := Vector2.{-2, -1}, Vector2.{0, 1};
    far := Vector2.{1.0e20, 1.0e20};
    shared, meets := meeting_of(.{0, 0}, far, .{0, 1}, far);
    expect_point("nearly parallel segments share their far endpoint", shared, meets, far);
    for 1..2 {
        expect("circle near the end of a long segment", check_collision_circle_line(.{-1, 0}, 0.25, a, b));
        expect("circle beyond the end", !check_collision_circle_line(.{1, 0}, 0.25, a, b));
        expect("circle beside a long slope", !check_collision_circle_line(.{-1, 0}, 0.25, .{a.x, a.x}, .{b.x, b.x}));
        for 1..2 {
            point, hit := meeting_of(a, b, c, d);
            expect_point("diagonal across a long segment", point, hit, .{-1, 0});
            point, hit = meeting_of(c, d, a, b);
            expect_point("long segment across a diagonal", point, hit, .{-1, 0});
            swap(*c, *d);
        }
        swap(*a, *b);
    }
    long_near, long_far := Vector2.{0, 0}, Vector2.{2863644672, 8590934016};
    short_near, short_far := Vector2.{0.16668606, 0.5000582}, Vector2.{1.2815294, 3.8445883};
    for 1..2 {
        for 1..2 {
            nearest := ifx long_near.x < long_far.x then Vector2.{0.16668606, 0.5000582} else Vector2.{1.2815294, 3.8445883};
            point, hit := meeting_of(long_near, long_far, short_near, short_far);
            expect_point("short segment on a long one", point, hit, nearest);
            point, hit = meeting_of(short_near, short_far, long_near, long_far);
            expect_point("long segment over a short one", point, hit, short_near);
            swap(*short_near, *short_far);
        }
        swap(*long_near, *long_far);
    }
    apart, crosses := meeting_of(.{-1.0e9, -3.0e9}, .{1.0e9, 3.0e9}, .{0, 1}, .{1, 4});
    expect_no_point("parallel segment one unit beside a long one", apart, crosses);
    apart, crosses = meeting_of(.{1, 4}, .{0, 1}, .{-1.0e9, -3.0e9}, .{1.0e9, 3.0e9});
    expect_no_point("long segment one unit beside a parallel one", apart, crosses);
}

check_segment_intersections :: () {
    Crossing :: struct { first_start, first_end, second_start, second_end, expected: Vector2; }
    for Crossing.[.{.{0, 0}, .{8, 4}, .{2, 5}, .{6, -1}, .{4, 2}},
                  .{.{0, 0}, .{8, 4}, .{0, 0}, .{1, -5}, .{0, 0}},
                  .{.{0, 0}, .{8, 4}, .{8, 4}, .{9, -5}, .{8, 4}},
                  .{.{0, 0}, .{8, 4}, .{4, 2}, .{4, 9}, .{4, 2}},
                  .{.{0, 0}, .{8, 4}, .{4, 9}, .{4, 2}, .{4, 2}},
                  .{.{0, 0}, .{8, 4}, .{8, 4}, .{16, 8}, .{8, 4}},
                  .{.{0, 0}, .{8, 4}, .{4, 2}, .{16, 8}, .{4, 2}},
                  .{.{0, 0}, .{8, 4}, .{16, 8}, .{4, 2}, .{4, 2}},
                  .{.{0, 0}, .{8, 4}, .{6, 3}, .{2, 1}, .{2, 1}},
                  .{.{2, 1}, .{6, 3}, .{0, 0}, .{8, 4}, .{2, 1}},
                  .{.{0, 3}, .{8, 3}, .{5, 3}, .{9, 3}, .{5, 3}},
                  .{.{3, 0}, .{3, 8}, .{3, -9}, .{3, 5}, .{3, 0}},
                  .{.{0, 0}, .{8, 4}, .{4, 2}, .{4, 2}, .{4, 2}},
                  .{.{4, 2}, .{4, 2}, .{0, 0}, .{8, 4}, .{4, 2}},
                  .{.{4, 2}, .{4, 2}, .{4, 2}, .{4, 2}, .{4, 2}},
                  .{.{0, 0}, .{0.0002, 0.0002}, .{0, 0.0002}, .{0.0002, 0}, .{0.0001, 0.0001}},
                  .{.{0.1, 0.7}, .{1000.3, 0.9}, .{-77.7, 5000.1}, .{1000.3, 0.9}, .{1000.3, 0.9}}] {
        point, hit := meeting_of(it.first_start, it.first_end, it.second_start, it.second_end);
        expect_point("segments that meet", point, hit, it.expected);
    }
    point, hit := meeting_of(.{8, 4}, .{0, 0}, .{2, 1}, .{6, 3});
    expect_point("shared stretch from the other end", point, hit, .{6, 3});
    point, hit = meeting_of(.{-3.0e38, -3.0e38}, .{3.0e38, 3.0e38}, .{-3.0e38, 3.0e38}, .{3.0e38, -3.0e38});
    expect_point("segments across the float32 range", point, hit, .{0, 0});

    Miss :: struct { first_start, first_end, second_start, second_end: Vector2; }
    for Miss.[.{.{0, 0}, .{8, 4}, .{9, 0}, .{9, 9}},
              .{.{0, 0}, .{8, 4}, .{-1, 9}, .{-1, -9}},
              .{.{0, 0}, .{8, 4}, .{4, 2.001}, .{4, 9}},
              .{.{0, 0}, .{8, 4}, .{4, 9}, .{4, 2.001}},
              .{.{0, 0}, .{8, 4}, .{0, 1}, .{8, 5}},
              .{.{0, 0}, .{8, 4}, .{10, 5}, .{16, 8}},
              .{.{0, 3}, .{8, 3}, .{8.001, 3}, .{9, 3}},
              .{.{3, 0}, .{3, 8}, .{3, 8.001}, .{3, 9}},
              .{.{0, 0}, .{8, 4}, .{5, 2}, .{5, 2}},
              .{.{5, 2}, .{5, 2}, .{0, 0}, .{8, 4}},
              .{.{4, 2}, .{4, 2}, .{4, 3}, .{4, 3}},
              .{.{4, 2}, .{4, 2}, .{5, 2}, .{5, 2}}] {
        point, hit = meeting_of(it.first_start, it.first_end, it.second_start, it.second_end);
        expect_no_point("segments apart", point, hit);
    }
    print("Segment intersections\n");
}

check_triangles :: () {
    a, b, c := Vector2.{0, 0}, Vector2.{8, 0}, Vector2.{0, 4};
    for winding: 0..1 {
        expect("point inside a triangle", check_collision_point_triangle(.{2, 1}, a, b, c));
        for Vector2.[.{4, 0}, .{4, 2}, .{0, 2}, a, b, c]
            expect("point on an edge or corner", !check_collision_point_triangle(it, a, b, c));
        for Vector2.[.{4, 0.001}, .{3.999, 2}, .{0.001, 2}]
            expect("point just inside an edge", check_collision_point_triangle(it, a, b, c));
        for Vector2.[.{4, -1}, .{5, 2}, .{-1, 2}, .{9, 0}, .{0, 5}]
            expect("point outside a triangle", !check_collision_point_triangle(it, a, b, c));
        b, c = c, b;
    }
    expect("edge that raylib reports as inside", !check_collision_point_triangle(.{3, 0}, .{3, -1}, .{3, 5}, .{-4, 5}));
    expect("point on a flat triangle", !check_collision_point_triangle(.{2, 2}, .{0, 0}, .{3, 3}, .{6, 6}));
    expect("point beside a flat triangle", !check_collision_point_triangle(.{2, 3}, .{0, 0}, .{3, 3}, .{6, 6}));
    expect("triangle with a repeated corner", !check_collision_point_triangle(.{2, 1}, .{0, 0}, .{4, 2}, .{4, 2}));
    expect("triangle with one corner", !check_collision_point_triangle(.{2, 1}, .{2, 1}, .{2, 1}, .{2, 1}));
    for scale: float32.[1.0e-30, 1.0e30] {
        expect("point inside at an extreme scale", check_collision_point_triangle(Vector2.{2, 1} * scale, a * scale, b * scale, c * scale));
        expect("point outside at an extreme scale", !check_collision_point_triangle(Vector2.{6, 3} * scale, a * scale, b * scale, c * scale));
    }
    print("Triangles\n");
}

check_polygons :: () {
    square := Vector2.[.{0, 0}, .{4, 0}, .{4, 4}, .{0, 4}];
    backwards := Vector2.[.{0, 4}, .{4, 4}, .{4, 0}, .{0, 0}];
    closed := Vector2.[.{0, 0}, .{4, 0}, .{4, 4}, .{0, 4}, .{0, 0}];
    for vertices: ([] Vector2).[square, backwards, closed] {
        for Vector2.[.{2, 2}, .{0, 2}, .{2, 0}, .{0, 0}]
            expect("point inside a square or on its left or top", check_collision_point_poly(it, vertices));
        for Vector2.[.{4, 2}, .{2, 4}, .{4, 0}, .{4, 4}, .{0, 4}, .{-1, 2}, .{5, 2}, .{2, -1}, .{2, 5}, .{-1, 0}, .{-1, 4}]
            expect("point outside a square or on its right or bottom", !check_collision_point_poly(it, vertices));
    }

    diamond := Vector2.[.{0, -4}, .{4, 0}, .{0, 4}, .{-4, 0}];
    expect("point level with two corners", check_collision_point_poly(.{0, 0}, diamond));
    expect("left corner", check_collision_point_poly(.{-4, 0}, diamond));
    expect("right corner", !check_collision_point_poly(.{4, 0}, diamond));
    for Vector2.[.{-5, 0}, .{5, 0}, .{-5, -4}, .{5, -4}, .{-5, 4}, .{5, 4}]
        expect("point outside and level with a corner", !check_collision_point_poly(it, diamond));

    notched := Vector2.[.{0, 0}, .{6, 0}, .{6, 6}, .{4, 6}, .{4, 2}, .{2, 2}, .{2, 6}, .{0, 6}];
    expect("point in the left arm", check_collision_point_poly(.{1, 4}, notched));
    expect("point in the right arm", check_collision_point_poly(.{5, 4}, notched));
    expect("point in the notch", !check_collision_point_poly(.{3, 4}, notched));
    expect("point left of an edge on its level", !check_collision_point_poly(.{-1, 2}, notched));
    expect("point in the left arm level with an edge", check_collision_point_poly(.{1, 2}, notched));
    expect("point in the right arm level with an edge", check_collision_point_poly(.{5, 2}, notched));

    star := Vector2.[.{0, -10}, .{6, 8}, .{-10, -3}, .{10, -3}, .{-6, 8}];
    expect("point in the tip of a star", check_collision_point_poly(.{0, -8}, star));
    expect("point in the twice enclosed center", !check_collision_point_poly(.{0, 0}, star));

    upper := Vector2.[.{0.1, 0.1}, .{0.9, 0.3}, .{0.9, -0.5}];
    lower := Vector2.[.{0.9, 0.3}, .{0.1, 0.1}, .{0.1, 0.9}];
    for 1..99 {
        point := lerp(upper[0], upper[1], it / 100.0);
        expect("shared slope belongs to one polygon", check_collision_point_poly(point, upper) != check_collision_point_poly(point, lower));
    }

    none: [] Vector2;
    expect("no vertices", !check_collision_point_poly(.{0, 0}, none));
    expect("two vertices", !check_collision_point_poly(.{0, 1}, Vector2.[.{0, 0}, .{0, 2}]));
    expect("three vertices on a line", !check_collision_point_poly(.{1, 1}, Vector2.[.{0, 0}, .{2, 2}, .{4, 4}]));
    expect("polygon across the float32 range", check_collision_point_poly(.{1, 1}, Vector2.[.{-3.0e38, -3.0e38}, .{3.0e38, -3.0e38}, .{0, 3.0e38}]));
    print("Polygons\n");
}

check_unusable_numbers :: () {
    Probe :: struct {
        name: string;
        hit: [] float32;
        test: (v: [] float32) -> bool;
    }
    probes := Probe.[
        .{"check_collision_point_rec", .[1, 1, 0, 0, 4, 4], (v: [] float32) -> bool {
            return check_collision_point_rec(.{v[0], v[1]}, .{v[2], v[3], v[4], v[5]});
        }},
        .{"check_collision_recs", .[0, 0, 4, 4, 3, 2, 4, 4], (v: [] float32) -> bool {
            return check_collision_recs(.{v[0], v[1], v[2], v[3]}, .{v[4], v[5], v[6], v[7]});
        }},
        .{"get_collision_rec", .[0, 0, 4, 4, 3, 2, 4, 4], (v: [] float32) -> bool {
            shared, hit := overlap_of(.{v[0], v[1], v[2], v[3]}, .{v[4], v[5], v[6], v[7]});
            return hit || !same_rectangle(shared, .{});
        }},
        .{"check_collision_point_circle", .[1, 1, 0, 0, 5], (v: [] float32) -> bool {
            return check_collision_point_circle(.{v[0], v[1]}, .{v[2], v[3]}, v[4]);
        }},
        .{"check_collision_circles", .[1, 1, 3, 0, 0, 5], (v: [] float32) -> bool {
            return check_collision_circles(.{v[0], v[1]}, v[2], .{v[3], v[4]}, v[5]);
        }},
        .{"check_collision_circle_rec", .[1, 1, 3, 0, 0, 4, 4], (v: [] float32) -> bool {
            return check_collision_circle_rec(.{v[0], v[1]}, v[2], .{v[3], v[4], v[5], v[6]});
        }},
        .{"check_collision_circle_line", .[1, 1, 3, 0, 0, 4, 4], (v: [] float32) -> bool {
            return check_collision_circle_line(.{v[0], v[1]}, v[2], .{v[3], v[4]}, .{v[5], v[6]});
        }},
        .{"check_collision_point_line", .[1, 1, 0, 0, 4, 4, 2], (v: [] float32) -> bool {
            return check_collision_point_line(.{v[0], v[1]}, .{v[2], v[3]}, .{v[4], v[5]}, v[6]);
        }},
        .{"check_collision_point_triangle", .[1, 1, 0, 0, 8, 0, 0, 8], (v: [] float32) -> bool {
            return check_collision_point_triangle(.{v[0], v[1]}, .{v[2], v[3]}, .{v[4], v[5]}, .{v[6], v[7]});
        }},
        .{"check_collision_point_poly", .[1, 1, 0, 0, 8, 0, 8, 8, 0, 8], (v: [] float32) -> bool {
            return check_collision_point_poly(.{v[0], v[1]}, Vector2.[.{v[2], v[3]}, .{v[4], v[5]}, .{v[6], v[7]}, .{v[8], v[9]}]);
        }},
        .{"check_collision_lines", .[0, 0, 4, 4, 0, 4, 4, 0], (v: [] float32) -> bool {
            point, hit := meeting_of(.{v[0], v[1]}, .{v[2], v[3]}, .{v[4], v[5]}, .{v[6], v[7]});
            return hit || point.x != 0 || point.y != 0;
        }},
    ];
    for probe: probes {
        expect(tprint("% hits before a number is replaced", probe.name), probe.test(probe.hit));
        for * probe.hit for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
            usable := it.*;
            it.* = bad;
            expect(tprint("% with % in place %", probe.name, bad, it_index), !probe.test(probe.hit));
            it.* = usable;
        }
    }

    extremes := float32.[0, 1, -1, 3, SMALLEST, -SMALLEST, 1.0e-20, 1.0e20, -1.0e20, 2.0e38, -2.0e38, LARGEST, -LARGEST];
    rectangle_hits, point_hits: int;
    for 1..200000 {
        v: [8] float32;
        for * v it.* = extremes[random_get() % extremes.count];
        shared, overlaps := overlap_of(.{v[0], v[1], abs(v[2]), abs(v[3])}, .{v[4], v[5], abs(v[6]), abs(v[7])});
        if overlaps {
            rectangle_hits += 1;
            expect("finite x", is_finite(shared.x));
            expect("finite y", is_finite(shared.y));
            expect("finite positive width", is_finite(shared.width) && shared.width > 0);
            expect("finite positive height", is_finite(shared.height) && shared.height > 0);
        }
        point, meets := meeting_of(.{v[0], v[1]}, .{v[2], v[3]}, .{v[4], v[5]}, .{v[6], v[7]});
        if meets {
            point_hits += 1;
            expect("finite point x", is_finite(point.x));
            expect("finite point y", is_finite(point.y));
            for segment: 0..1 {
                from, to := Vector2.{v[segment * 4], v[segment * 4 + 1]}, Vector2.{v[segment * 4 + 2], v[segment * 4 + 3]};
                expect("shared x inside the bounds of a segment", min(from.x, to.x) <= point.x && point.x <= max(from.x, to.x));
                expect("shared y inside the bounds of a segment", min(from.y, to.y) <= point.y && point.y <= max(from.y, to.y));
            }
        }
    }
    expect("extreme rectangles overlap", rectangle_hits > 1000);
    expect("extreme segments meet", point_hits > 1000);
    print("Unusable and extreme numbers\n");
}

Case :: struct {
    point: Vector2;
    radius, other_radius: float32;
    first, second: Rectangle;
    vertices: [5] Vector2;
    threshold: s32;
}

Spacing :: enum {
    RANDOM;
    QUARTERS;
    TENTHS;
}

random_coordinate :: (spacing: Spacing) -> float32 {
    if spacing == .RANDOM return random_get_within_range(-100, 100);
    steps := cast(s64) (random_get() % 25) - 12;
    return cast(float32) (steps / ifx spacing == .QUARTERS then 4.0 else 10.0);
}

random_point :: (spacing: Spacing) -> Vector2 {
    return .{random_coordinate(spacing), random_coordinate(spacing)};
}

random_rectangle :: (spacing: Spacing) -> Rectangle {
    return .{random_coordinate(spacing), random_coordinate(spacing),
             abs(random_coordinate(spacing)), abs(random_coordinate(spacing))};
}

random_case :: (spacing: Spacing) -> Case {
    result: Case;
    result.point = random_point(spacing);
    result.radius = abs(random_coordinate(spacing));
    result.other_radius = abs(random_coordinate(spacing));
    result.first = random_rectangle(spacing);
    result.second = random_rectangle(spacing);
    for * result.vertices it.* = random_point(spacing);
    result.threshold = cast(s32) (random_get() % 5);
    return result;
}

to_raylib :: (v: Vector2) -> Raylib.Vector2 { return .{v.x, v.y}; }
to_raylib :: (r: Rectangle) -> Raylib.Rectangle { return .{r.x, r.y, r.width, r.height}; }

Comparison :: struct {
    name: string;
    ours, theirs: (c: Case) -> bool;
    exact_on_quarters := true;
    comparable: (c: Case) -> bool;
}

has_length :: (c: Case) -> bool {
    return c.vertices[0].x != c.vertices[1].x || c.vertices[0].y != c.vertices[1].y;
}

is_not_parallel :: (c: Case) -> bool {
    first_x := cast(float64) c.vertices[0].x - c.point.x;
    first_y := cast(float64) c.vertices[0].y - c.point.y;
    second_x := cast(float64) c.vertices[2].x - c.vertices[1].x;
    second_y := cast(float64) c.vertices[2].y - c.vertices[1].y;
    return abs(first_x * second_y - first_y * second_x) > 0.000001;
}

COMPARISONS :: Comparison.[
    .{name = "check_collision_point_rec",
      ours = (c: Case) -> bool { return check_collision_point_rec(c.point, c.first); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionPointRec(to_raylib(c.point), to_raylib(c.first)); }},
    .{name = "check_collision_recs",
      ours = (c: Case) -> bool { return check_collision_recs(c.first, c.second); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionRecs(to_raylib(c.first), to_raylib(c.second)); }},
    .{name = "check_collision_point_circle",
      ours = (c: Case) -> bool { return check_collision_point_circle(c.point, c.vertices[0], c.radius); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionPointCircle(to_raylib(c.point), to_raylib(c.vertices[0]), c.radius); }},
    .{name = "check_collision_circles",
      ours = (c: Case) -> bool { return check_collision_circles(c.point, c.radius, c.vertices[0], c.other_radius); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionCircles(to_raylib(c.point), c.radius, to_raylib(c.vertices[0]), c.other_radius); }},
    .{name = "check_collision_circle_rec",
      ours = (c: Case) -> bool { return check_collision_circle_rec(c.point, c.radius, c.first); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionCircleRec(to_raylib(c.point), c.radius, to_raylib(c.first)); }},
    .{name = "check_collision_circle_line", exact_on_quarters = false,
      ours = (c: Case) -> bool { return check_collision_circle_line(c.point, c.radius, c.vertices[0], c.vertices[1]); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionCircleLine(to_raylib(c.point), c.radius, to_raylib(c.vertices[0]), to_raylib(c.vertices[1])); }},
    .{name = "check_collision_point_line", comparable = has_length,
      ours = (c: Case) -> bool { return check_collision_point_line(c.point, c.vertices[0], c.vertices[1], cast(float32) c.threshold); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionPointLine(to_raylib(c.point), to_raylib(c.vertices[0]), to_raylib(c.vertices[1]), c.threshold); }},
    .{name = "check_collision_point_triangle", exact_on_quarters = false,
      ours = (c: Case) -> bool { return check_collision_point_triangle(c.point, c.vertices[0], c.vertices[1], c.vertices[2]); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionPointTriangle(to_raylib(c.point), to_raylib(c.vertices[0]), to_raylib(c.vertices[1]), to_raylib(c.vertices[2])); }},
    .{name = "check_collision_point_poly",
      ours = (c: Case) -> bool { return check_collision_point_poly(c.point, c.vertices); },
      theirs = (c: Case) -> bool { return Raylib.CheckCollisionPointPoly(to_raylib(c.point), cast(*Raylib.Vector2) c.vertices.data, 5); }},
    .{name = "check_collision_lines", comparable = is_not_parallel,
      ours = (c: Case) -> bool { _, hit := meeting_of(c.point, c.vertices[0], c.vertices[1], c.vertices[2]); return hit; },
      theirs = (c: Case) -> bool {
          point: Raylib.Vector2;
          return Raylib.CheckCollisionLines(to_raylib(c.point), to_raylib(c.vertices[0]), to_raylib(c.vertices[1]), to_raylib(c.vertices[2]), *point);
      }},
];

raylib_agrees_nearby :: (comparison: Comparison, c: Case, answer: bool) -> bool {
    for step: 0..719 {
        nudge := rotate(Vector2.{0.0001, 0}, TAU * step / 720);
        moved := c;
        moved.point = c.point + nudge;
        if answer moved.radius = c.radius + 0.0002;
        moved.vertices[0] = c.vertices[0] + rotate(nudge, TAU / 4);
        moved.first.x = c.first.x - nudge.x;
        moved.first.y = c.first.y - nudge.y;
        if comparison.theirs(moved) == answer return true;
    }
    return false;
}

compare_values :: (c: Case) {
    theirs := Raylib.GetCollisionRec(to_raylib(c.first), to_raylib(c.second));
    ours, overlaps := overlap_of(c.first, c.second);
    expect("raylib overlap found", overlaps == (theirs.width > 0 && theirs.height > 0));
    expect("raylib overlap bounds", same_rectangle(ours, .{theirs.x, theirs.y, theirs.width, theirs.height}));

    point: Raylib.Vector2;
    if !is_not_parallel(c) return;
    if !Raylib.CheckCollisionLines(to_raylib(c.point), to_raylib(c.vertices[0]), to_raylib(c.vertices[1]), to_raylib(c.vertices[2]), *point) return;
    shared, meets := meeting_of(c.point, c.vertices[0], c.vertices[1], c.vertices[2]);
    if meets expect("raylib intersection point", nearly_equal(shared, .{point.x, point.y}, 0.0001));
}

compare_with_raylib :: (spacing: Spacing) {
    hits, differences: [COMPARISONS.count] int;
    for 1..200000 {
        c := random_case(spacing);
        compare_values(c);
        for comparison: COMPARISONS {
            if comparison.comparable && !comparison.comparable(c) continue;
            ours := comparison.ours(c);
            hits[it_index] += cast(int) ours;
            if ours == comparison.theirs(c) continue;
            differences[it_index] += 1;
            if spacing == .QUARTERS && comparison.exact_on_quarters || !raylib_agrees_nearby(comparison, c, ours) {
                print("FAIL % differs from raylib with % %\n", comparison.name, ours, c);
                exit(1);
            }
        }
    }
    print("raylib with % input:", spacing);
    for comparison: COMPARISONS {
        expect(tprint("% hits", comparison.name), hits[it_index] > 500);
        print(" % %/%", comparison.name, differences[it_index], hits[it_index]);
    }
    print("\n");
}

main :: () {
    random_seed(20261225);
    check_rectangles();
    check_circles();
    check_near_segments();
    check_distant_endpoint();
    check_segment_intersections();
    check_triangles();
    check_polygons();
    check_unusable_numbers();
    compare_with_raylib(.RANDOM);
    compare_with_raylib(.QUARTERS);
    compare_with_raylib(.TENTHS);
    print("PASS collisions\n");
}

overlap_of :: (first: Rectangle, second: Rectangle) -> Rectangle, bool {
    shared := get_collision_rec(first, second);
    return shared, shared.width > 0 && shared.height > 0;
}
meeting_of :: (a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Vector2, bool {
    hit, point := check_collision_lines(a, b, c, d);
    return point, hit;
}
