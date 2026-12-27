#import "Basic";
#import "Math";
#import "Sort";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "renderer_check.jai";

TITLE :: "mrknlib 3D shapes";
WIDTH :: 400;
HEIGHT :: 200;
CELL :: 100;
COLUMNS :: WIDTH / CELL;
ROWS :: HEIGHT / CELL;
VULKAN :: #run DRAWING_RENDERER != .D3D12;
BACKGROUND :: Color.{17, 24, 39, 255};
SOLID :: Color.{252, 216, 72, 255};
SHEER :: Color.{255, 0, 0, 128};
SHEER_OVER_BACKGROUND :: Color.{136, 12, 19, 255};
HIDDEN :: MAGENTA;
UNSURE :: Color.{1, 2, 3, 255};
CAMERA_DISTANCE :: 500;
NEAR_AN_EDGE :: 0.03;
MOST_UNSURE :: WIDTH * HEIGHT / 50;

Solid :: struct {
    name: string;
    draw: (at: Vector3, color: Color) -> bool, string;
    points: (at: Vector3) -> [] Vector3;
    flat, from_above_only: bool;
}

expected: [WIDTH * HEIGHT] Color;
output: string;

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

refuse :: (reason: string, action: Code) #expand {
    ok, error := #insert action;
    check(!ok && error == reason, tprint("expected the error '%', got % '%'", reason, ok, error));
}

expected_rgb :: (x: s64, y: s64) -> [3] u8 {
    color := expected[y * WIDTH + x];
    return .[color.r, color.g, color.b];
}

start_frame :: () {
    accept(#code begin_drawing());
    accept(#code clear_background(BACKGROUND));
    for * expected it.* = BACKGROUND;
}

show :: (name: string) {
    unsure: s64;
    for expected {
        if it != UNSURE continue;
        accept(#code draw_rectangle(.{xx (it_index % WIDTH), xx (it_index / WIDTH), 1, 1}, UNSURE));
        unsure += 1;
    }
    check(unsure <= MOST_UNSURE, tprint("% leaves % pixels out", name, unsure));
    accept(#code end_drawing());
    check(capture.check_image(TITLE, tprint("%/%.bmp", output, name), WIDTH, HEIGHT, expected_rgb), name);
}

directions :: () -> [] Vector3 {
    list: [..] Vector3;
    list.allocator = temp;
    for x: -1..1 for y: -1..1 for z: -1..1 {
        if x != 0 || y != 0 || z != 0 array_add(*list, normalize(Vector3.{xx x, xx y, xx z}));
    }
    array_add(*list, normalize(Vector3.{0.3, 0.8, -0.5}), normalize(Vector3.{-0.7, 0.2, 0.4}), normalize(Vector3.{0.1, -0.6, 0.9}));
    return list;
}

camera_from :: (direction: Vector3, projection: CameraProjection) -> Camera3D {
    camera := Camera3D.{position = direction * CAMERA_DISTANCE, fovy = HEIGHT, projection = projection};
    if direction.x == 0 && direction.z == 0 camera.up = .{0, 0, 1};
    if projection == .PERSPECTIVE camera.fovy = 2 * atan2(HEIGHT / 2, CAMERA_DISTANCE) * 180 / PI;
    return camera;
}

sides_of :: (camera: Camera3D) -> right: Vector3, up: Vector3 {
    forward := normalize(camera.target - camera.position);
    right := normalize(cross(forward, camera.up));
    return right, cross(right, forward);
}

middle_of_cell :: (camera: Camera3D, cell: s64) -> Vector3 {
    right, up := sides_of(camera);
    x := (cell % COLUMNS) * CELL + (CELL - WIDTH) / 2;
    y := (HEIGHT - CELL) / 2 - (cell / COLUMNS) * CELL;
    return right * cast(float32) x + up * cast(float32) y;
}

draw_marker :: (camera: Camera3D, at: Vector3) {
    right, up := sides_of(camera);
    right *= 3;
    up *= 3;
    accept(#code draw_triangle_3d(at - right - up, at + right - up, at + up, HIDDEN));
}

outline_of :: (points: [] Vector3, camera: Camera3D) -> [] Vector2 {
    projected: [..] Vector2;
    projected.allocator = temp;
    for points array_add(*projected, get_world_to_screen(it, camera));
    quick_sort(projected, (a, b) => ifx a.x != b.x then a.x - b.x else a.y - b.y);
    outline: [..] Vector2;
    outline.allocator = temp;
    half :: (reversed: bool) #expand {
        first := outline.count;
        for <=reversed projected {
            if outline.count > first && distance(outline[outline.count - 1], it) < 0.001 continue;
            while outline.count >= first + 2 && cross(outline[outline.count - 1] - outline[outline.count - 2],
                                                     it - outline[outline.count - 1]) <= 0 {
                pop(*outline);
            }
            array_add(*outline, it);
        }
        if outline.count > first + 1 pop(*outline);
    }
    half(false);
    half(true);
    return outline;
}

depth_inside :: (outline: [] Vector2, point: Vector2) -> float32 {
    depth := FLOAT32_INFINITY;
    for corner, index: outline {
        edge := outline[(index + 1) % outline.count] - corner;
        length := length(edge);
        if length > 0 depth = min(depth, cross(edge, point - corner) / length);
    }
    return depth;
}

expect_solid :: (outline: [] Vector2, cell: s64, color: Color) {
    left, top := (cell % COLUMNS) * CELL, (cell / COLUMNS) * CELL;
    for y: top..top + CELL - 1 for x: left..left + CELL - 1 {
        depth := depth_inside(outline, .{x + 0.5, y + 0.5});
        if depth < -NEAR_AN_EDGE continue;
        expected[y * WIDTH + x] = ifx depth > NEAR_AN_EDGE then color else UNSURE;
    }
}

check_solids :: (solids: [] Solid, color: Color, seen: Color, name: string) {
    check(solids.count <= COLUMNS * ROWS, "too many solids for the window");
    for projection: CameraProjection.[.ORTHOGRAPHIC, .PERSPECTIVE] for direction: directions() {
        camera := camera_from(direction, projection);
        start_frame();
        accept(#code begin_mode_3d(camera));
        for solid, cell: solids {
            at := middle_of_cell(camera, cell);
            if color.a == 255 && !solid.flat draw_marker(camera, at);
            ok, error := solid.draw(at, color);
            check(ok && !error, tprint("%: %", solid.name, error));
            if solid.from_above_only && camera.position.y <= at.y continue;
            expect_solid(outline_of(solid.points(at), camera), cell, seen);
        }
        accept(#code end_mode_3d());
        show(tprint("%-%", name, ifx projection == .PERSPECTIVE then "perspective" else "orthographic"));
    }
}

box_points :: (at: Vector3, width: float32, height: float32, length: float32) -> [] Vector3 {
    points := NewArray(8, Vector3, allocator = temp);
    for * points {
        side :: (bit: int, size: float32) -> float32 #expand { return ifx it_index & bit then size / 2 else -size / 2; }
        it.* = at + Vector3.{side(1, width), side(2, height), side(4, length)};
    }
    return points;
}

ball_points :: (at: Vector3, radius: float32, rings: int, slices: int) -> [] Vector3 {
    points: [..] Vector3;
    points.allocator = temp;
    for ring: 0..rings for slice: 0..slices - 1 {
        from_top, around := PI * ring / rings, TAU * slice / slices;
        array_add(*points, at + Vector3.{sin(from_top) * cos(around), cos(from_top), sin(from_top) * sin(around)} * radius);
    }
    return points;
}

SOLIDS :: Solid.[
    .{"cube", (at: Vector3, color: Color) -> bool, string { return draw_cube(at, 40, 30, 50, color); },
     (at: Vector3) => box_points(at, 40, 30, 50), false, false},
    .{"cube from a size", (at: Vector3, color: Color) -> bool, string { return draw_cube(at, .{20, 60, 30}, color); },
     (at: Vector3) => box_points(at, 20, 60, 30), false, false},
    .{"cube without height", (at: Vector3, color: Color) -> bool, string { return draw_cube(at, 50, 0, 40, color); },
     (at: Vector3) => box_points(at, 50, 0, 40), true, false},
    .{"sphere", (at: Vector3, color: Color) -> bool, string { return draw_sphere(at, 40, color); },
     (at: Vector3) => ball_points(at, 40, 16, 16), false, false},
    .{"sphere of 5 rings", (at: Vector3, color: Color) -> bool, string { return draw_sphere(at, 40, 5, 7, color); },
     (at: Vector3) => ball_points(at, 40, 5, 7), false, false},
    .{"plane", (at: Vector3, color: Color) -> bool, string { return draw_plane(at, .{60, 40}, color); },
     (at: Vector3) => box_points(at, 60, 0, 40), true, true},
    .{"triangle strip", (at: Vector3, color: Color) -> bool, string { return draw_triangle_strip_3d(strip_points(at), color); },
     strip_points, true, true},
    .{"cylinder without height", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at, 20, 35, 0, 9, color); },
     (at: Vector3) => standing_rim(at, 35, 9), true, false}
];

ROUND_SOLIDS :: Solid.[
    .{"cylinder", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at - HALF_HEIGHT, 20, 30, 50, 8, color); },
     (at: Vector3) => joined(standing_rim(at - HALF_HEIGHT, 30, 8), standing_rim(at + HALF_HEIGHT, 20, 8)), false, false},
    .{"pyramid", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at - HALF_HEIGHT, -9, 30, 50, 4, color); },
     (at: Vector3) => joined(standing_rim(at - HALF_HEIGHT, 30, 4), Vector3.[at + HALF_HEIGHT]), false, false},
    .{"tilted cylinder", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at - TILT, at + TILT, 30, 15, 6, color); },
     (at: Vector3) => joined(tilted_rim(at - TILT, 30, 6), tilted_rim(at + TILT, 15, 6)), false, false},
    .{"tilted funnel", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at - TILT, at + TILT, -9, 30, 7, color); },
     (at: Vector3) => joined(Vector3.[at - TILT], tilted_rim(at + TILT, 30, 7)), false, false},
    .{"capsule", (at: Vector3, color: Color) -> bool, string { return draw_capsule(at - TILT, at + TILT, 22, 4, 9, color); },
     (at: Vector3) => capsule_points(at, 22, 4, 9), false, false},
    .{"capsule without length", (at: Vector3, color: Color) -> bool, string { return draw_capsule(at, at, 40, 8, 16, color); },
     (at: Vector3) => ball_points(at, 40, 16, 16), false, false},
    .{"cylinder with one side", (at: Vector3, color: Color) -> bool, string { return draw_cylinder(at - HALF_HEIGHT, 30, 30, 50, 1, color); },
     (at: Vector3) => joined(standing_rim(at - HALF_HEIGHT, 30, 3), standing_rim(at + HALF_HEIGHT, 30, 3)), false, false},
    .{"capsule without rings", (at: Vector3, color: Color) -> bool, string { return draw_capsule(at - TILT, at + TILT, 30, 0, 2, color); },
     (at: Vector3) => capsule_points(at, 30, 1, 3), false, false}
];

HALF_HEIGHT :: Vector3.{0, 25, 0};
TILT :: Vector3.{6, 12, -8};

joined :: (first: [] Vector3, second: [] Vector3) -> [] Vector3 {
    points: [..] Vector3;
    points.allocator = temp;
    array_add(*points, ..first);
    array_add(*points, ..second);
    return points;
}

strip_points :: (at: Vector3) -> [] Vector3 {
    points := NewArray(5, Vector3, allocator = temp);
    for * points it.* = at + Vector3.{(it_index / 2) * 30 - 30.0, 0, ifx it_index & 1 then 20 else -20};
    return points;
}

standing_rim :: (middle: Vector3, radius: float32, sides: int) -> [] Vector3 {
    points := NewArray(sides, Vector3, allocator = temp);
    for * points it.* = middle + Vector3.{sin(TAU * it_index / sides), 0, cos(TAU * it_index / sides)} * radius;
    return points;
}

axes_of_tilt :: () -> direction: Vector3, sine_axis: Vector3, cosine_axis: Vector3 {
    direction := normalize(TILT);
    sine_axis := normalize(cross(direction, Vector3.{1, 0, 0}));
    return direction, sine_axis, cross(sine_axis, direction);
}

tilted_rim :: (middle: Vector3, radius: float32, sides: int) -> [] Vector3 {
    _, sine_axis, cosine_axis := axes_of_tilt();
    points := NewArray(sides, Vector3, allocator = temp);
    for * points it.* = middle + (sine_axis * sin(TAU * it_index / sides) + cosine_axis * cos(TAU * it_index / sides)) * radius;
    return points;
}

cap_rim :: (at: Vector3, end: float32, ring: int, radius: float32, rings: int, slices: int) -> [] Vector3 {
    direction := axes_of_tilt();
    angle := PI / 2 * ring / rings;
    return tilted_rim(at + (TILT + direction * (sin(angle) * radius)) * end, cos(angle) * radius, slices);
}

capsule_points :: (at: Vector3, radius: float32, rings: int, slices: int) -> [] Vector3 {
    points: [] Vector3;
    for end: float32.[-1, 1] for ring: 0..rings points = joined(points, cap_rim(at, end, ring, radius, rings, slices));
    return points;
}

Segment :: struct {
    from, to: Vector3;
    color: Color;
}

Reach :: enum { OUTSIDE; UNSURE; INSIDE; }

reach_of :: (depth: float32) -> Reach {
    return ifx depth > NEAR_AN_EDGE then .INSIDE else ifx depth < -NEAR_AN_EDGE then .OUTSIDE else .UNSURE;
}

ends_in_pixel :: (end: Vector2, along: s64, across: s64) -> bool {
    return abs(end.x - along - 0.5) + abs(end.y - across - 0.5) < 0.5 + NEAR_AN_EDGE;
}

expect_segment :: (segment: Segment, camera: Camera3D, last_wins: bool) {
    from, to := get_world_to_screen(segment.from, camera), get_world_to_screen(segment.to, camera);
    steep := abs(to.y - from.y) > abs(to.x - from.x);
    if steep from.x, from.y, to.x, to.y = from.y, from.x, to.y, to.x;
    if from.x > to.x from, to = to, from;
    for along: cast(s64) floor(from.x) - 1..cast(s64) ceil(to.x) + 1 {
        middle := along + 0.5;
        slope := ifx to.x > from.x then (to.y - from.y) / (to.x - from.x) else 0.0;
        height := from.y + (middle - from.x) * slope;
        length_inside := reach_of(min(middle - from.x, to.x - middle));
        for across: cast(s64) floor(height) - 1..cast(s64) floor(height) + 1 {
            reach := min(length_inside, reach_of(0.5 - abs(across + 0.5 - height)));
            if ends_in_pixel(from, along, across) || ends_in_pixel(to, along, across) reach = .UNSURE;
            x, y := along, across;
            if steep x, y = across, along;
            if reach == .OUTSIDE || x < 0 || x >= WIDTH || y < 0 || y >= HEIGHT continue;
            pixel := *expected[y * WIDTH + x];
            if pixel.* == segment.color continue;
            other_line := pixel.* != BACKGROUND;
            pixel.* = ifx reach == .INSIDE && (last_wins || !other_line) then segment.color else UNSURE;
        }
    }
}

grid_segments :: (cells: int, spacing: float32) -> [] Segment {
    LIGHT, DARK :: Color.{191, 191, 191, 255}, Color.{127, 127, 127, 255};
    segments: [..] Segment;
    segments.allocator = temp;
    edge := cells / 2 * spacing;
    for -cells / 2..cells / 2 {
        color := ifx it == 0 then DARK else LIGHT;
        array_add(*segments, .{.{it * spacing, 0, -edge}, .{it * spacing, 0, edge}, color});
        array_add(*segments, .{.{-edge, 0, it * spacing}, .{edge, 0, it * spacing}, color});
    }
    return segments;
}

check_grid :: () {
    for direction: directions() {
        if direction.y == 0 continue;
        camera := camera_from(direction, .ORTHOGRAPHIC);
        half_a_pixel := Vector3.{0.5, 0, 0.5};
        camera.position += half_a_pixel;
        camera.target += half_a_pixel;
        start_frame();
        accept(#code begin_mode_3d(camera));
        accept(#code draw_grid(10, 15));
        accept(#code draw_grid(1, 40));
        accept(#code draw_grid(0, 40));
        accept(#code draw_grid(-4, 40));
        accept(#code end_mode_3d());
        from_the_top := abs(direction.y) == 1;
        for grid_segments(10, 15) expect_segment(it, camera, last_wins = from_the_top);
        show("grid");
    }
}

Outline :: struct {
    name: string;
    draw: (at: Vector3) -> bool, string;
    add_segments: (lines: *[..] Segment, at: Vector3);
}

INK :: SOLID;

add :: (lines: *[..] Segment, from: Vector3, to: Vector3) {
    array_add(lines, .{from, to, INK});
}

add_loop :: (lines: *[..] Segment, points: [] Vector3) {
    for points add(lines, it, points[(it_index + 1) % points.count]);
}

add_box :: (lines: *[..] Segment, corners: [] Vector3) {
    for a, a_index: corners for b, b_index: corners {
        shared := cast(int) (a.x == b.x) + cast(int) (a.y == b.y) + cast(int) (a.z == b.z);
        if shared == 2 && a_index < b_index add(lines, a, b);
    }
}

add_ball :: (lines: *[..] Segment, points: [] Vector3, rings: int, slices: int) {
    for ring: 0..rings - 1 for slice: 0..slices - 1 {
        corner :: (ring_step: int, slice_step: int) -> Vector3 #expand {
            return points[(ring + ring_step) * slices + (slice + slice_step) % slices];
        }
        add(lines, corner(0, 0), corner(1, 0));
        add(lines, corner(0, 0), corner(0, 1));
        add(lines, corner(0, 0), corner(1, 1));
    }
}

add_tube :: (lines: *[..] Segment, bottom: [] Vector3, top: [] Vector3) {
    add_loop(lines, bottom);
    add_loop(lines, top);
    for bottom add(lines, it, top[it_index]);
}

add_capsule :: (lines: *[..] Segment, at: Vector3, radius: float32, rings: int, slices: int) {
    for end: float32.[-1, 1] for ring: 0..rings - 1 {
        near, far := cap_rim(at, end, ring, radius, rings, slices), cap_rim(at, end, ring + 1, radius, rings, slices);
        add_tube(lines, near, far);
        for far add(lines, it, near[(it_index + 1) % slices]);
    }
    start, end := cap_rim(at, -1, 0, radius, rings, slices), cap_rim(at, 1, 0, radius, rings, slices);
    for end {
        add(lines, it, start[it_index]);
        add(lines, it, start[(it_index + 1) % slices]);
    }
}

add_turned_circle :: (lines: *[..] Segment, at: Vector3, radius: float32) {
    points: [36] Vector3;
    for * points {
        right, up := sin(TAU * it_index / 36) * radius, cos(TAU * it_index / 36) * radius;
        it.* = at + Vector3.{right, up * cos(PI / 6), up * sin(PI / 6)};
    }
    add_loop(lines, points);
}

OUTLINES :: Outline.[
    .{"cube", (at: Vector3) -> bool, string { return draw_cube_wires(at, 40, 30, 50, INK); },
     (lines: *[..] Segment, at: Vector3) { add_box(lines, box_points(at, 40, 30, 50)); }},
    .{"cube from a negative size", (at: Vector3) -> bool, string { return draw_cube_wires(at, .{-20, 60, 30}, INK); },
     (lines: *[..] Segment, at: Vector3) { add_box(lines, box_points(at, 20, 60, 30)); }},
    .{"sphere", (at: Vector3) -> bool, string { return draw_sphere_wires(at, 45, 4, 5, INK); },
     (lines: *[..] Segment, at: Vector3) { add_ball(lines, ball_points(at, 45, 4, 5), 4, 5); }},
    .{"cylinder", (at: Vector3) -> bool, string { return draw_cylinder_wires(at - HALF_HEIGHT, 15, 30, 50, 5, INK); },
     (lines: *[..] Segment, at: Vector3) { add_tube(lines, standing_rim(at - HALF_HEIGHT, 30, 5), standing_rim(at + HALF_HEIGHT, 15, 5)); }},
    .{"tilted cylinder", (at: Vector3) -> bool, string { return draw_cylinder_wires(at - TILT, at + TILT, 30, 15, 5, INK); },
     (lines: *[..] Segment, at: Vector3) { add_tube(lines, tilted_rim(at - TILT, 30, 5), tilted_rim(at + TILT, 15, 5)); }},
    .{"capsule", (at: Vector3) -> bool, string { return draw_capsule_wires(at - TILT, at + TILT, 30, 2, 5, INK); },
     (lines: *[..] Segment, at: Vector3) { add_capsule(lines, at, 30, 2, 5); }},
    .{"circle", (at: Vector3) -> bool, string { return draw_circle_3d(at, 40, .{3, 0, 0}, 30, INK); },
     (lines: *[..] Segment, at: Vector3) { add_turned_circle(lines, at, 40); }},
    .{"short ray", (at: Vector3) -> bool, string { return draw_ray(.{at, .{0.002, 0.003, -0.001}}, INK); },
     (lines: *[..] Segment, at: Vector3) { add(lines, at, at + Vector3.{20, 30, -10}); }}
];

check_outlines :: () {
    for projection: CameraProjection.[.ORTHOGRAPHIC, .PERSPECTIVE] for direction: directions() {
        camera := camera_from(direction, projection);
        lines: [..] Segment;
        lines.allocator = temp;
        start_frame();
        accept(#code begin_mode_3d(camera));
        for outline, cell: OUTLINES {
            at := middle_of_cell(camera, cell);
            ok, error := outline.draw(at);
            check(ok && !error, tprint("%: %", outline.name, error));
            outline.add_segments(*lines, at);
        }
        accept(#code end_mode_3d());
        for lines expect_segment(it, camera, last_wins = true);
        show(tprint("outlines-%", ifx projection == .PERSPECTIVE then "perspective" else "orthographic"));
    }
}

check_corners_of_a_cube :: () {
    start_frame();
    accept(#code begin_mode_3d(camera_from(.{0, 0, 1}, .ORTHOGRAPHIC)));
    accept(#code draw_cube_wires(.{0, 0, 0}, 49, 49, 49, INK));
    accept(#code end_mode_3d());
    LEFT, RIGHT, TOP, BOTTOM :: 175, 224, 75, 124;
    for y: TOP..BOTTOM for x: LEFT..RIGHT {
        if x == LEFT || x == RIGHT || y == TOP || y == BOTTOM expected[y * WIDTH + x] = INK;
    }
    show("corners-of-a-cube");
}

check_point_and_rays :: () {
    camera := camera_from(Vector3.{1, 0, 0}, .ORTHOGRAPHIC);
    camera.fovy = 0.5;
    POINT :: Vector3.{0, 0.05125, 0.00125};
    start_frame();
    accept(#code begin_mode_3d(camera));
    accept(#code draw_point_3d(POINT, INK));
    accept(#code draw_ray(.{.{0, 0.10125, 0.20125}, .{0, 0, -1}}, INK));
    accept(#code draw_ray(.{.{0, 0, 0}, .{0, 0, 0}}, HIDDEN));
    accept(#code end_mode_3d());
    expect_segment(.{POINT, POINT + Vector3.{0, 0, 0.1}, INK}, camera, last_wins = true);
    expect_segment(.{.{0, 0.10125, 0.20125}, .{0, 0.10125, -2}, INK}, camera, last_wins = true);
    show("point-and-rays");
}

check_sizes_without_a_picture :: () {
    camera := camera_from(normalize(Vector3.{1, 1, 1}), .ORTHOGRAPHIC);
    CENTER :: Vector3.{0, 0, 0};
    start_frame();
    accept(#code begin_mode_3d(camera));
    for size: Vector3.[.{-40, 40, 40}, .{40, -40, 40}, .{40, 40, -40}, .{-40, -40, -40}, .{0, 0, 40}, .{0, 0, 0}] {
        accept(#code draw_cube(CENTER, size, HIDDEN));
    }
    accept(#code draw_sphere(CENTER, -40, HIDDEN));
    accept(#code draw_sphere(CENTER, 0, HIDDEN));
    accept(#code draw_sphere(CENTER, 40, 1, 16, HIDDEN));
    accept(#code draw_sphere(CENTER, 40, 0, 16, HIDDEN));
    accept(#code draw_sphere(CENTER, 40, 16, 0, HIDDEN));
    accept(#code draw_sphere(CENTER, 40, -3, -3, HIDDEN));
    accept(#code draw_sphere_wires(CENTER, 40, 0, 16, HIDDEN));
    accept(#code draw_sphere_wires(CENTER, 40, 16, -1, HIDDEN));
    accept(#code draw_cylinder(CENTER, 20, 20, -40, 8, HIDDEN));
    accept(#code draw_cylinder(CENTER, 0, -20, 40, 8, HIDDEN));
    accept(#code draw_cylinder(CENTER, CENTER, 20, 20, 8, HIDDEN));
    accept(#code draw_cylinder(CENTER, .{0, 40, 0}, -20, 0, 8, HIDDEN));
    accept(#code draw_cylinder_wires(CENTER, CENTER, 20, 20, 8, HIDDEN));
    accept(#code draw_capsule(CENTER, .{0, 40, 0}, -20, 8, 8, HIDDEN));
    accept(#code draw_capsule(CENTER, .{0, 40, 0}, 0, 8, 8, HIDDEN));
    accept(#code draw_capsule(CENTER, .{0, 40, 0}, 0, MOST_RINGS_WITH_3_SLICES, 2, HIDDEN));
    accept(#code draw_capsule_wires(CENTER, CENTER, 0, MOST_RINGS_WITH_3_SLICES, 2, HIDDEN));
    accept(#code draw_circle_3d(CENTER, 0, .{0, 1, 0}, 90, HIDDEN));
    accept(#code draw_plane(CENTER, .{0, 40}, HIDDEN));
    accept(#code draw_plane(CENTER, .{-40, 40}, HIDDEN));
    accept(#code end_mode_3d());
    show("sizes-without-a-picture");
}

NOT_FINITE :: "The positions, sizes and angles of a 3D shape must be finite.";
TOO_FAR :: "A 3D position must be finite and not too far away to calculate with.";
TOO_MANY :: "A 3D shape can have at most 65536 sides, or rings times slices.";
MOST_RINGS_WITH_3_SLICES :: 21845;

check_refusals :: () {
    CENTER, FAR_CORNER :: Vector3.{0, 0, 0}, Vector3.{40, 40, 40};
    start_frame();
    refuse("Call begin_mode_3d() before draw_cube().", #code draw_cube(CENTER, 40, 40, 40, HIDDEN));
    refuse("Call begin_mode_3d() before draw_sphere().", #code draw_sphere(CENTER, 40, HIDDEN));
    refuse("Call begin_mode_3d() before draw_plane().", #code draw_plane(CENTER, .{40, 40}, HIDDEN));
    refuse("Call begin_mode_3d() before draw_grid().", #code draw_grid(10, 10));
    refuse("Call begin_mode_3d() before draw_cube_wires().", #code draw_cube_wires(CENTER, 40, 40, 40, HIDDEN));
    refuse("Call begin_mode_3d() before draw_sphere_wires().", #code draw_sphere_wires(CENTER, 40, 8, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_cylinder().", #code draw_cylinder(CENTER, 40, 40, 40, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_cylinder().", #code draw_cylinder(CENTER, FAR_CORNER, 40, 40, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_cylinder_wires().", #code draw_cylinder_wires(CENTER, 40, 40, 40, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_cylinder_wires().", #code draw_cylinder_wires(CENTER, FAR_CORNER, 40, 40, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_capsule().", #code draw_capsule(CENTER, FAR_CORNER, 40, 8, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_capsule_wires().", #code draw_capsule_wires(CENTER, FAR_CORNER, 40, 8, 8, HIDDEN));
    refuse("Call begin_mode_3d() before draw_circle_3d().", #code draw_circle_3d(CENTER, 40, FAR_CORNER, 0, HIDDEN));
    refuse("Call begin_mode_3d() before draw_point_3d().", #code draw_point_3d(CENTER, HIDDEN));
    refuse("Call begin_mode_3d() before draw_ray().", #code draw_ray(.{CENTER, FAR_CORNER}, HIDDEN));
    refuse("Call begin_mode_3d() before draw_triangle_strip_3d().", #code draw_triangle_strip_3d(.[CENTER, CENTER, CENTER], HIDDEN));
    accept(#code begin_mode_3d(camera_from(normalize(Vector3.{1, 1, 1}), .ORTHOGRAPHIC)));
    for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        for axis: 0..2 {
            broken := Vector3.{40, 40, 40};
            broken.component[axis] = bad;
            refuse(NOT_FINITE, #code draw_cube(broken, 40, 40, 40, HIDDEN));
            refuse(NOT_FINITE, #code draw_cube(CENTER, broken, HIDDEN));
            refuse(NOT_FINITE, #code draw_sphere(broken, 40, HIDDEN));
            refuse(NOT_FINITE, #code draw_plane(broken, .{40, 40}, HIDDEN));
            refuse(NOT_FINITE, #code draw_cube_wires(broken, 40, 40, 40, HIDDEN));
            refuse(NOT_FINITE, #code draw_cube_wires(CENTER, broken, HIDDEN));
            refuse(NOT_FINITE, #code draw_sphere_wires(broken, 40, 8, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder(broken, 40, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder(broken, CENTER, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder(CENTER, broken, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder_wires(broken, 40, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder_wires(broken, CENTER, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, broken, 40, 40, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_capsule(broken, CENTER, 40, 8, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_capsule(CENTER, broken, 40, 8, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_capsule_wires(broken, CENTER, 40, 8, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_capsule_wires(CENTER, broken, 40, 8, 8, HIDDEN));
            refuse(NOT_FINITE, #code draw_circle_3d(broken, 40, FAR_CORNER, 0, HIDDEN));
            refuse(NOT_FINITE, #code draw_circle_3d(CENTER, 40, broken, 0, HIDDEN));
            refuse(NOT_FINITE, #code draw_point_3d(broken, HIDDEN));
            refuse(NOT_FINITE, #code draw_ray(.{broken, FAR_CORNER}, HIDDEN));
            refuse(NOT_FINITE, #code draw_ray(.{CENTER, broken}, HIDDEN));
            refuse(NOT_FINITE, #code draw_triangle_strip_3d(.[CENTER, FAR_CORNER, CENTER, broken], HIDDEN));
        }
        refuse(NOT_FINITE, #code draw_sphere_wires(CENTER, bad, 8, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder(CENTER, bad, 40, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder(CENTER, 40, bad, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder(CENTER, 40, 40, bad, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder(CENTER, FAR_CORNER, bad, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder(CENTER, FAR_CORNER, 40, bad, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, bad, 40, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, 40, bad, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, 40, 40, bad, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, FAR_CORNER, bad, 40, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_cylinder_wires(CENTER, FAR_CORNER, 40, bad, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_capsule(CENTER, FAR_CORNER, bad, 8, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_capsule_wires(CENTER, FAR_CORNER, bad, 8, 8, HIDDEN));
        refuse(NOT_FINITE, #code draw_circle_3d(CENTER, bad, FAR_CORNER, 0, HIDDEN));
        refuse(NOT_FINITE, #code draw_circle_3d(CENTER, 40, FAR_CORNER, bad, HIDDEN));
        refuse(NOT_FINITE, #code draw_cube(CENTER, bad, 40, 40, HIDDEN));
        refuse(NOT_FINITE, #code draw_sphere(CENTER, bad, HIDDEN));
        refuse(NOT_FINITE, #code draw_plane(CENTER, .{bad, 40}, HIDDEN));
        refuse(NOT_FINITE, #code draw_plane(CENTER, .{40, bad}, HIDDEN));
        refuse(NOT_FINITE, #code draw_grid(10, bad));
    }
    refuse(TOO_FAR, #code draw_cube(.{3.0e38, 0, 0}, 3.0e38, 1, 1, HIDDEN));
    refuse(TOO_FAR, #code draw_sphere(.{0, 3.0e38, 0}, 3.0e38, HIDDEN));
    refuse(TOO_FAR, #code draw_grid(10, 3.0e38));
    refuse(TOO_MANY, #code draw_sphere(CENTER, 40, 257, 256, HIDDEN));
    refuse(TOO_MANY, #code draw_sphere(CENTER, 40, 0x4000000000000000, 4, HIDDEN));
    refuse(TOO_MANY, #code draw_grid(65537, 0.001));
    refuse(TOO_FAR, #code draw_cylinder(.{0, 3.0e38, 0}, 1, 1, 3.0e38, 8, HIDDEN));
    refuse(TOO_FAR, #code draw_cylinder(CENTER, .{3.0e38, 3.0e38, 0}, 1, 3.0e38, 8, HIDDEN));
    refuse(TOO_FAR, #code draw_capsule(CENTER, .{3.0e38, 3.0e38, 0}, 3.0e38, 8, 8, HIDDEN));
    refuse(TOO_FAR, #code draw_ray(.{CENTER, .{0, 1.0e35, 0}}, HIDDEN));
    refuse(TOO_FAR, #code draw_circle_3d(.{3.0e38, 0, 0}, 3.0e38, FAR_CORNER, 0, HIDDEN));
    refuse(TOO_MANY, #code draw_sphere_wires(CENTER, 40, 257, 256, HIDDEN));
    refuse(TOO_MANY, #code draw_cylinder(CENTER, 40, 40, 40, 65537, HIDDEN));
    refuse(TOO_MANY, #code draw_cylinder(CENTER, FAR_CORNER, 40, 40, 65537, HIDDEN));
    refuse(TOO_MANY, #code draw_cylinder_wires(CENTER, 40, 40, 40, 65537, HIDDEN));
    refuse(TOO_MANY, #code draw_cylinder_wires(CENTER, FAR_CORNER, 40, 40, 65537, HIDDEN));
    refuse(TOO_MANY, #code draw_capsule(CENTER, FAR_CORNER, 40, 257, 256, HIDDEN));
    refuse(TOO_MANY, #code draw_capsule_wires(CENTER, FAR_CORNER, 40, 257, 256, HIDDEN));
    refuse(TOO_MANY, #code draw_capsule(CENTER, FAR_CORNER, 40, MOST_RINGS_WITH_3_SLICES + 1, 2, HIDDEN));
    refuse(TOO_MANY, #code draw_capsule_wires(CENTER, FAR_CORNER, 40, MOST_RINGS_WITH_3_SLICES + 1, 2, HIDDEN));
    refuse("draw_triangle_strip_3d() needs at least 3 points.", #code draw_triangle_strip_3d(.[CENTER, FAR_CORNER], HIDDEN));
    refuse("draw_triangle_strip_3d() needs at least 3 points.", #code draw_triangle_strip_3d(.[], HIDDEN));
    if !VULKAN {
        refuse("draw_cube() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
               #code draw_cube(CENTER, 40, 40, 40, SHEER));
        refuse("draw_sphere() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
               #code draw_sphere(CENTER, 40, SHEER));
        refuse("draw_plane() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
               #code draw_plane(CENTER, .{40, 40}, SHEER));
    }
    accept(#code end_mode_3d());
    show("refusals");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: shapes_3d.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    for solids: ([] Solid).[SOLIDS, ROUND_SOLIDS] {
        check_solids(solids, SOLID, SOLID, "solid");
        if VULKAN check_solids(solids, SHEER, SHEER_OVER_BACKGROUND, "sheer");
    }
    check_outlines();
    check_corners_of_a_cube();
    check_point_and_rays();
    check_grid();
    check_sizes_without_a_picture();
    check_refusals();
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    print("PASS 3D shapes\n");
}
