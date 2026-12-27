#import "Basic";
#import "Math";
#import "Random";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

LARGEST : float32 : 3.4028235e38;
SMALLEST : float32 : 0h00000001;
HALF_DIAGONAL : float32 : 0.70710677;
SPACE_DIAGONAL : float32 : 0.57735026;

expect :: (name: string, condition: bool) {
    if condition return;
    print("FAIL %\n", name);
    exit(1);
}

is_near :: (a: float32, b: float32, tolerance: float32) -> bool {
    return abs(a - b) <= tolerance;
}

is_near :: (a: Vector3, b: Vector3, tolerance: float32) -> bool {
    return is_near(a.x, b.x, tolerance) && is_near(a.y, b.y, tolerance) && is_near(a.z, b.z, tolerance);
}

expect_hit :: (name: string, actual: RayCollision, distance: float32, point: Vector3, normal: Vector3) {
    if actual.hit && actual.distance == distance && actual.point == point && is_near(actual.normal, normal, 0.0000001) return;
    print("FAIL % expected % % %, got %\n", name, distance, point, normal, actual);
    exit(1);
}

expect_miss :: (name: string, actual: RayCollision) {
    NOTHING :: Vector3.{0, 0, 0};
    if !actual.hit && actual.distance == 0 && actual.point == NOTHING && actual.normal == NOTHING return;
    print("FAIL % expected no hit, got %\n", name, actual);
    exit(1);
}

along :: (axis: int, length: float32) -> Vector3 {
    result: Vector3;
    result.component[axis] = length;
    return result;
}

check_spheres :: () {
    A, B :: Vector3.{10, 20, 30}, Vector3.{12, 23, 36};
    expect("spheres 7 apart touch", check_collision_spheres(A, 3, B, 4));
    expect("spheres 7 apart touch in the other order", check_collision_spheres(B, 4, A, 3));
    expect("spheres 7 apart miss", !check_collision_spheres(A, 3, B, 3.999));
    expect("sphere inside a sphere", check_collision_spheres(A, 100, B, 1));
    expect("point in a sphere", check_collision_spheres(A, 7, B, 0));
    expect("two equal points", check_collision_spheres(A, 0, A, 0));
    expect("two points", !check_collision_spheres(A, 0, B, 0));
    expect("negative radius", !check_collision_spheres(A, -3, A, 4) && !check_collision_spheres(A, 4, A, -3));
    for scale: float32.[1.0e30, 1.0e-30] {
        expect("spheres of any scale overlap", check_collision_spheres(.{}, 3 * scale, B * scale, 42 * scale));
        expect("spheres of any scale miss", !check_collision_spheres(.{}, 3 * scale, B * scale, 41 * scale));
    }
}

check_boxes :: () {
    ROOM :: BoundingBox.{.{0, 0, 0}, .{2, 4, 6}};
    SIZE :: Vector3.{2, 4, 6};
    moved :: (offset: Vector3) -> BoundingBox { return .{ROOM.min + offset, ROOM.max + offset}; }
    both_ways :: (box: BoundingBox) -> bool {
        first, second := check_collision_boxes(ROOM, box), check_collision_boxes(box, ROOM);
        expect("order of the boxes", first == second);
        return first;
    }
    expect("equal boxes", both_ways(ROOM));
    expect("box inside a box", both_ways(.{.{0.5, 1, 1}, .{1, 2, 2}}));
    expect("bar through a box", both_ways(.{.{-9, 1, 1}, .{9, 2, 2}}));
    expect("flat box on a side", both_ways(.{.{0, 4, 0}, .{2, 4, 6}}));
    expect("boxes that share a corner", both_ways(moved(SIZE)));
    for axis: 0..2 for side: float32.[-1, 1] {
        size := SIZE;
        expect("boxes that share a side", both_ways(moved(along(axis, side * size.component[axis]))));
        expect("boxes beside each other", !both_ways(moved(along(axis, side * (size.component[axis] + 0.001)))));
    }
    for axis: 0..2 {
        swapped := ROOM;
        swapped.min.component[axis], swapped.max.component[axis] = swapped.max.component[axis], swapped.min.component[axis];
        expect("box with swapped corners", !both_ways(swapped) && !check_collision_boxes(swapped, swapped));
        expect("sphere in a box with swapped corners", !check_collision_box_sphere(swapped, .{1, 2, 3}, 100));
    }
}

check_box_and_sphere :: () {
    box := BoundingBox.{.{2, 10, 20}, .{6, 16, 28}};
    middle := Vector3.{4, 13, 24};
    expect("point in a box", check_collision_box_sphere(box, middle, 0));
    expect("point on a corner", check_collision_box_sphere(box, box.max, 0));
    expect("sphere around a box", check_collision_box_sphere(box, middle, 100));
    expect("negative radius in a box", !check_collision_box_sphere(box, middle, -1));
    for corner: 0..7 {
        side :: (axis: int) -> float32 #expand { return ifx corner & (1 << axis) then 1.0 else -1.0; }
        place :: (away: Vector3) -> Vector3 #expand {
            half := (box.max - box.min) / 2;
            return middle + Vector3.{side(0) * (half.x + away.x), side(1) * (half.y + away.y), side(2) * (half.z + away.z)};
        }
        expect("sphere touches a corner", check_collision_box_sphere(box, place(.{2, 3, 6}), 7));
        expect("sphere misses a corner", !check_collision_box_sphere(box, place(.{2, 3, 6}), 6.999));
        expect("sphere touches an edge", check_collision_box_sphere(box, place(.{3, 4, -1}), 5));
        expect("sphere misses an edge", !check_collision_box_sphere(box, place(.{3, 4, -1}), 4.999));
        for axis: 0..2 {
            away := Vector3.{-1, -1, -1};
            away.component[axis] = 5;
            expect("sphere touches a side", check_collision_box_sphere(box, place(away), 5));
            expect("sphere misses a side", !check_collision_box_sphere(box, place(away), 4.999));
        }
    }
}

check_ray_and_sphere :: () {
    CENTER :: Vector3.{1, 2, 3};
    ball :: (position: Vector3, direction: Vector3) -> RayCollision { return get_ray_collision_sphere(.{position, direction}, CENTER, 5); }
    UNIT_BALL :: Vector3.{0, 0, 0};
    expect_hit("ray at a unit sphere", get_ray_collision_sphere(.{.{0, 0, 3}, .{0, 0, -1}}, UNIT_BALL, 1), 2, .{0, 0, 1}, .{0, 0, 1});
    expect_miss("parallel ray beside a unit sphere", get_ray_collision_sphere(.{.{2, 0, 3}, .{0, 0, -1}}, UNIT_BALL, 1));
    expect_hit("ray at the middle of a sphere", ball(.{1, 2, 13}, .{0, 0, -1}), 5, .{1, 2, 8}, .{0, 0, 1});
    expect_hit("ray beside the middle", ball(.{1, -8, 6}, .{0, 1, 0}), 6, .{1, -2, 6}, .{0, -0.8, 0.6});
    expect_hit("ray that touches a sphere", ball(.{1, -8, 8}, .{0, 1, 0}), 10, .{1, 2, 8}, .{0, 0, 1});
    expect_miss("ray past a sphere", ball(.{1, -8, 8.001}, .{0, 1, 0}));
    expect_miss("ray away from a sphere", ball(.{1, 2, 13}, .{0, 0, 1}));
    expect_hit("ray from the center", ball(CENTER, .{0, 0, -1}), 5, .{1, 2, -2}, .{0, 0, 1});
    expect_hit("ray from inside a sphere", ball(.{1, 2, 6}, .{0, 1, 0}), 4, .{1, 6, 6}, .{0, -0.8, -0.6});
    expect_hit("ray from inside in the other direction", ball(.{1, 2, 6}, .{0, -1, 0}), 4, .{1, -2, 6}, .{0, 0.8, -0.6});
    expect_hit("ray from the surface inward", ball(.{1, 2, 8}, .{0, 0, -1}), 0, .{1, 2, 8}, .{0, 0, 1});
    expect_hit("ray along the surface", ball(.{1, 2, 8}, .{0, 1, 0}), 0, .{1, 2, 8}, .{0, 0, 1});
    expect_miss("ray from the surface outward", ball(.{1, 2, 8}, .{0, 0, 1}));
    expect_hit("long direction", ball(.{1, 2, 13}, .{0, 0, -2}), 2.5, .{1, 2, 8}, .{0, 0, 1});
    expect_hit("short direction", ball(.{1, 2, 13}, .{0, 0, -0.5}), 10, .{1, 2, 8}, .{0, 0, 1});
    expect_hit("long direction from inside", ball(.{1, 2, 6}, .{0, 8, 0}), 0.5, .{1, 6, 6}, .{0, -0.8, -0.6});
    expect_hit("slanted direction of length 5", get_ray_collision_sphere(.{.{0, 9, 12}, .{0, -3, -4}}, .{0, 0, 0}, 5), 2, .{0, 3, 4}, .{0, 0.6, 0.8});
    expect_miss("no direction outside a sphere", ball(.{1, 2, 13}, .{0, 0, 0}));
    expect_miss("no direction inside a sphere", ball(.{1, 2, 6}, .{0, 0, 0}));
    expect_miss("ray and a negative radius", get_ray_collision_sphere(.{.{1, 2, 13}, .{0, 0, -1}}, CENTER, -5));
    expect_hit("ray through a sphere without size", get_ray_collision_sphere(.{.{1, 2, 13}, .{0, 0, -1}}, CENTER, 0), 10, CENTER, .{0, 0, 0});
    expect_hit("slanted ray through a sphere without size", get_ray_collision_sphere(.{.{0, 0, 0}, .{49, 98, 147}}, .{1, 2, 3}, 0), 1.0 / 49, .{1, 2, 3}, .{0, 0, 0});
    expect_miss("ray past a sphere without size", get_ray_collision_sphere(.{.{1, 2.001, 13}, .{0, 0, -1}}, CENTER, 0));
    for shape: ([2] float32).[.[268435456, 1], .[1024, 1.0 / 262144]] {
        distance, radius := shape[0], shape[1];
        down :: (x: float32) -> RayCollision #expand { return get_ray_collision_sphere(.{.{x, 0, distance}, .{0, 0, -1}}, .{}, radius); }
        expect_miss("ray a radius beside a small or distant sphere", down(2 * radius));
        expect_miss("ray just beside a small or distant sphere", down(1.001 * radius));
        expect_hit("ray at the middle of a small or distant sphere", down(0), distance - radius, .{0, 0, radius}, .{0, 0, 1});
        expect_hit("ray at the rim of a small or distant sphere", down(radius), distance, .{radius, 0, 0}, .{1, 0, 0});
    }
    just_inside := Vector3.{0.9962342, 0.08670329, 0.000021934184};
    grazing := get_ray_collision_sphere(.{just_inside, .{0, -just_inside.z, just_inside.y}}, UNIT_BALL, 1);
    expect("ray along the surface from just inside", grazing.hit && is_near(grazing.distance, 0, 0.000001) && is_near(grazing.normal, -just_inside, 0.000001));
    expect_miss("hit too far away for a float32", get_ray_collision_sphere(.{.{0, 0, 0}, .{1.0e-30, 0, 0}}, .{1.0e20, 0, 0}, 1));
}

check_ray_and_box :: () {
    BOX :: BoundingBox.{.{0, 0, 0}, .{2, 4, 6}};
    room :: (position: Vector3, direction: Vector3) -> RayCollision { return get_ray_collision_box(.{position, direction}, BOX); }
    for axis: 0..2 for side: float32.[-1, 1] {
        size := BOX.max;
        surface := Vector3.{0.5, 1, 2};
        surface.component[axis] = ifx side > 0 then size.component[axis] else 0.0;
        outward := along(axis, side);
        expect_hit("ray at a side", room(surface + outward * 7, -outward), 7, surface, outward);
        expect_hit("ray at a side with a long direction", room(surface + outward * 7, outward * -2), 3.5, surface, outward);
        expect_hit("ray from inside", room(surface - outward, outward), 1, surface, -outward);
        expect_hit("ray from a side inward", room(surface, -outward), 0, surface, outward);
        expect_miss("ray from a side outward", room(surface, outward));
        expect_miss("ray away from a side", room(surface + outward * 7, outward));
        aside := along((axis + 1) % 3, 1);
        expect_miss("ray along a side", room(surface - aside * 20, aside));
        expect_miss("ray from a side along it", room(surface, aside));
        expect_miss("ray past a side", room(surface + outward * 0.001 - aside * 20, aside));
        expect("ray just below a side", room(surface - outward * 0.001 - aside * 20, aside).hit);
    }
    expect_hit("slanted ray", room(.{-2, -1, 3}, .{1, 1, 0}), 2, .{0, 1, 3}, .{-1, 0, 0});
    expect_hit("slanted ray from inside", room(.{1, 1, 3}, .{1, 2, 0}), 1, .{2, 3, 3}, .{-1, 0, 0});
    expect_hit("ray beside an edge", room(.{-1, 3.9921875, 3}, .{1, 0, 0}), 1, .{0, 3.9921875, 3}, .{-1, 0, 0});
    expect_hit("ray at an edge", room(.{-1, -1, 3}, .{1, 1, 0}), 1, .{0, 0, 3}, .{-HALF_DIAGONAL, -HALF_DIAGONAL, 0});
    expect_hit("ray at a corner", room(.{3, 5, 7}, .{-1, -1, -1}), 1, .{2, 4, 6}, .{SPACE_DIAGONAL, SPACE_DIAGONAL, SPACE_DIAGONAL});
    expect_hit("ray from inside at an edge", room(.{1, 3, 3}, .{1, 1, 0}), 1, .{2, 4, 3}, .{-HALF_DIAGONAL, -HALF_DIAGONAL, 0});
    expect_hit("ray that touches an edge", room(.{-1, 3, 3}, .{1, 1, 0}), 1, .{0, 4, 3}, .{-1, 0, 0});
    expect_miss("ray past an edge", room(.{-1, 3.001, 3}, .{1, 1, 0}));
    expect_miss("ray along an edge", room(.{-1, 4, 6}, .{1, 0, 0}));
    expect_miss("no direction outside a box", room(.{-1, 1, 1}, .{0, 0, 0}));
    expect_miss("no direction inside a box", room(.{1, 1, 1}, .{0, 0, 0}));

    expect_hit("ray at a very distant box", get_ray_collision_box(.{.{0, 0, 1.0e20}, .{0, 0, -1}}, .{.{-1, -1, 10}, .{1, 1, 12}}), 1.0e20, .{0, 0, 12}, .{0, 0, 1});

    FLOOR :: BoundingBox.{.{-5, 0, -5}, .{5, 0, 5}};
    expect_hit("ray down at a flat box", get_ray_collision_box(.{.{1, 3, 2}, .{0, -1, 0}}, FLOOR), 3, .{1, 0, 2}, .{0, 1, 0});
    expect_hit("ray up at a flat box", get_ray_collision_box(.{.{1, -3, 2}, .{0, 1, 0}}, FLOOR), 3, .{1, 0, 2}, .{0, -1, 0});
    expect_miss("ray along a flat box", get_ray_collision_box(.{.{-9, 0, 2}, .{1, 0, 0}}, FLOOR));
    for axis: 0..2 {
        swapped := BOX;
        swapped.min.component[axis], swapped.max.component[axis] = swapped.max.component[axis], swapped.min.component[axis];
        expect_miss("ray at a box with swapped corners", get_ray_collision_box(.{.{1, 2, 13}, .{0, 0, -1}}, swapped));
        expect_miss("ray from inside a box with swapped corners", get_ray_collision_box(.{.{1, 2, 3}, .{0, 0, -1}}, swapped));
    }
}

check_ray_and_triangle :: () {
    A, B, C :: Vector3.{0, 0, 0}, Vector3.{4, 0, 0}, Vector3.{0, 4, 0};
    triangle :: (position: Vector3, direction: Vector3) -> RayCollision { return get_ray_collision_triangle(.{position, direction}, A, B, C); }
    down :: (x: float32, y: float32) -> RayCollision { return triangle(.{x, y, 5}, .{0, 0, -1}); }
    expect_hit("ray at a triangle", down(1, 1), 5, .{1, 1, 0}, .{0, 0, 1});
    expect_hit("ray at the back of a triangle", triangle(.{1, 1, -5}, .{0, 0, 1}), 5, .{1, 1, 0}, .{0, 0, 1});
    expect_hit("clockwise corners", get_ray_collision_triangle(.{.{1, 1, 5}, .{0, 0, -1}}, A, C, B), 5, .{1, 1, 0}, .{0, 0, -1});
    expect_hit("slanted ray at a triangle", triangle(.{0, 0, 4}, .{0.5, 0.5, -2}), 2, .{1, 1, 0}, .{0, 0, 1});
    for on_the_rim: Vector2.[.{2, 0}, .{0, 2}, .{2, 2}, .{0, 0}, .{4, 0}, .{0, 4}] {
        expect_hit("edge or corner of a triangle", down(on_the_rim.x, on_the_rim.y), 5, .{on_the_rim.x, on_the_rim.y, 0}, .{0, 0, 1});
    }
    for outside: Vector2.[.{2, -0.001}, .{-0.001, 2}, .{2.001, 2}, .{-0.001, -0.001}, .{4.001, 0}, .{0, 4.001}, .{5, 5}] {
        expect_miss("ray past a triangle", down(outside.x, outside.y));
    }
    expect_miss("ray away from a triangle", triangle(.{1, 1, 5}, .{0, 0, 1}));
    expect_miss("ray from a triangle", triangle(.{1, 1, 0}, .{0, 0, 1}));
    expect_miss("ray from a triangle down", triangle(.{1, 1, 0}, .{0, 0, -1}));
    expect_miss("ray above a triangle", triangle(.{-1, 1, 1}, .{1, 0, 0}));
    expect_miss("ray in the plane of a triangle", triangle(.{-1, 1, 0}, .{1, 0, 0}));
    expect_miss("no direction at a triangle", triangle(.{1, 1, 5}, .{0, 0, 0}));
    expect_miss("corners on a line", get_ray_collision_triangle(.{.{1, 0, 5}, .{0, 0, -1}}, A, B, .{8, 0, 0}));
    expect_miss("two equal corners", get_ray_collision_triangle(.{.{1, 0, 5}, .{0, 0, -1}}, A, B, B));
    expect_hit("ray at a very distant triangle", get_ray_collision_triangle(.{.{0, 0, 1.0e20}, .{0, 0, -1}}, .{-1, -1, 12}, .{1, -1, 12}, .{0, 1, 12}), 1.0e20, .{0, 0, 12}, .{0, 0, 1});
    TINY : float32 : 1.0 / 4096;
    expect_hit("tiny triangle", get_ray_collision_triangle(.{.{TINY, TINY, 5}, .{0, 0, -1}}, A, B * TINY, C * TINY), 5, .{TINY, TINY, 0}, .{0, 0, 1});
    expect_hit("thin triangle", get_ray_collision_triangle(.{.{0.25, 1.0 / 33554432, 5}, .{0, 0, -1}}, A, .{1, 0, 0}, .{0, 1.0 / 8388608, 0}), 5, .{0.25, 1.0 / 33554432, 0}, .{0, 0, 1});
    grazing := get_ray_collision_triangle(.{.{0, 0.25, 1.0e-8}, .{1, 0, -5.0e-8}}, A, .{1, 0, 0}, .{0, 1, 0});
    expect("flat angle at a triangle", grazing.hit && is_near(grazing.distance, 0.2, 0.000001) && is_near(grazing.point, .{0.2, 0.25, 0}, 0.000001));
    expect_miss("start 0.000001 above a triangle", triangle(.{1, 1, 0.000001}, .{0, 0, -1}));
    expect("start a little farther above a triangle", triangle(.{1, 1, 0.0000011}, .{0, 0, -1}).hit);
}

check_ray_that_starts_at_a_triangle :: () {
    camera := Camera3D.{position = .{}, target = .{1, -1, 1.0e-7}};
    along_the_triangle := get_screen_to_world_ray(.{160, 120}, camera, 320, 240);
    expect_miss("camera in the middle of a triangle", get_ray_collision_triangle(along_the_triangle, .{-1000, -2000, 3000}, .{3000, -1000, -2000}, .{-2000, 3000, -1000}));
    expect_miss("tiny direction from a triangle", get_ray_collision_triangle(.{.{1, 1, 0}, .{1.0e-12, 2.0e-12, 1.0e-12}}, .{0, 0, 0}, .{4, 0, 0}, .{0, 4, 0}));
    HEIGHT : float32 : 1.0 / 524288;
    for side: 2..32 for x: 1..side - 1 for y: 1..side - x {
        down :: (steps: float32) -> RayCollision #expand {
            return get_ray_collision_triangle(.{.{xx x, xx y, HEIGHT}, .{0, 0, -steps * HEIGHT}}, .{0, 0, 0}, .{xx side, 0, 0}, .{0, xx side, 0});
        }
        expect_miss("ray exactly 0.000001 from a triangle", down(1000000));
        expect("ray a little farther from a triangle", down(999999).hit);
    }
}

check_ray_at_a_corner :: () {
    camera := Camera3D.{position = .{}, target = .{1, 1, 1}};
    through_the_camera := get_screen_to_world_ray(.{160, 120}, camera, 320, 240);
    for ray: Ray.[through_the_camera, .{.{0, 0, 0}, .{1, 0.2, 0.3}}] {
        corner := ray.direction;
        at :: (first: Vector3) -> RayCollision #expand { return get_ray_collision_triangle(ray, first, .{1.1, 0.2, corner.z}, .{0.1, 1.2, corner.z}); }
        expect_hit("ray exactly at a corner", at(corner), 1, corner, .{0, 0, 1});
        expect_miss("ray beside a corner", at(corner + .{0.0000002, 0, 0}));
        expect_miss("ray below a corner", at(corner + .{0, 0.0000002, 0}));
    }
    for 1..200000 {
        a, b, c := random_point(.RANDOM), random_point(.RANDOM), random_point(.RANDOM);
        surface := cross(b - a, c - a);
        if length(surface) < 1 || abs(dot(normalize(surface), normalize(a))) < 0.1 continue;
        expect("ray at a random corner", get_ray_collision_triangle(.{.{0, 0, 0}, a}, a, b, c).hit);
        outside := a - normalize(b + c - a * 2) * 0.0001;
        expect("ray beside a random corner", !get_ray_collision_triangle(.{.{0, 0, 0}, outside}, a, b, c).hit);
    }
}

check_corner_shared_by_triangles :: () {
    for 1..100000 {
        middle, position := random_point(.RANDOM), random_point(.RANDOM);
        if distance(middle, position) < 1 continue;
        toward := normalize(middle - position);
        right := normalize(cross(toward, Vector3.{0.3, 0.5, 0.8}));
        up := cross(right, toward);
        rim: [6] Vector3;
        for * rim it.* = middle + right * cos(TAU * it_index / 6) + up * sin(TAU * it_index / 6) + toward * random_get_within_range(-0.5, 0.5);
        target := middle + right * random_get_within_range(-0.000001, 0.000001) + up * random_get_within_range(-0.000001, 0.000001);
        hits := 0;
        for rim if get_ray_collision_triangle(.{position, target - position}, middle, it, rim[(it_index + 1) % 6]).hit hits += 1;
        expect("ray at a corner that six triangles share", hits > 0);
    }
}

check_ray_and_quad :: () {
    A, B, C, D :: Vector3.{0, 0, 0}, Vector3.{4, 0, 0}, Vector3.{4, 2, 0}, Vector3.{0, 2, 0};
    for x: 0..4 for y: 0..2 {
        ray := Ray.{.{xx x, xx y, 5}, .{0, 0, -1}};
        expect_hit("ray at a quad", get_ray_collision_quad(ray, A, B, C, D), 5, .{xx x, xx y, 0}, .{0, 0, 1});
        expect_hit("ray at a clockwise quad", get_ray_collision_quad(ray, A, D, C, B), 5, .{xx x, xx y, 0}, .{0, 0, -1});
    }
    for outside: Vector2.[.{-0.001, 1}, .{4.001, 1}, .{2, -0.001}, .{2, 2.001}] {
        expect_miss("ray past a quad", get_ray_collision_quad(.{.{outside.x, outside.y, 5}, .{0, 0, -1}}, A, B, C, D));
    }
    folded :: (ray: Ray) -> RayCollision { return get_ray_collision_quad(ray, .{4, 2, 1}, .{0, 0, 0}, .{4, 2, 3}, .{0, 4, 0}); }
    for start: float32.[100000000, 1.0e20] {
        expect("nearer half of a folded quad from far away", folded(.{.{2, 2, start}, .{0, 0, -1}}).point == Vector3.{2, 2, 1.5});
    }
    STEP : float32 : 1.0 / 262144;
    nearly_flat := get_ray_collision_quad(.{.{2, 2, 100}, .{0, 0, -1}}, .{4, 2, 1}, .{0, 0, 0}, .{4, 2, 1 + STEP}, .{0, 4, 0});
    expect("nearer half of a nearly flat quad", nearly_flat.point == Vector3.{2, 2, 0.5 + STEP / 2} && nearly_flat.normal.z > 0);
    from_above, from_below := folded(.{.{2, 2, 10}, .{0, 0, -1}}), folded(.{.{2, 2, -10}, .{0, 0, 1}});
    expect("nearer half of a folded quad from above", from_above.distance == 8.5 && from_above.point == Vector3.{2, 2, 1.5});
    expect("nearer half of a folded quad from below", from_below.distance == 10.5 && from_below.point == Vector3.{2, 2, 0.5});
}

check_seam_of_a_quad :: () {
    checked := 0;
    while checked < 200000 {
        corner, side, up := random_point(.RANDOM), random_point(.RANDOM), random_point(.RANDOM);
        if length(cross(side, up)) < 1 continue;
        part := random_get_within_range(0.1, 0.9);
        on_the_seam := corner + side * part + up * (1 - part);
        position := random_point(.RANDOM);
        direction := on_the_seam - position;
        if abs(dot(normalize(direction), normalize(cross(side, up)))) < 0.01 continue;
        hit := get_ray_collision_quad(.{position, direction}, corner, corner + side, corner + side + up, corner + up).hit;
        if !hit print("FAIL ray at % from % passes between the halves of the quad % % %\n", on_the_seam, position, corner, side, up);
        if !hit exit(1);
        checked += 1;
    }
}

Numbers :: struct {
    #as using ray: Ray;
    points: [4] Vector3;
    radius, other_radius: float32;
}

Exact_Answer :: struct {
    hit: bool;
    is_close: bool;
}

Test :: struct {
    name: string;
    ours, theirs: (n: Numbers) -> RayCollision;
    points: int;
    radii: int;
    exact_answer: (n: Numbers) -> Exact_Answer;
    lies_on_the_object: (n: Numbers, collision: RayCollision) -> bool;
}

SCALE :: 134217728;

whole :: (v: float32) -> s64 {
    scaled := cast(float64) v * SCALE;
    expect("number without a remainder", floor(scaled) == scaled);
    return cast(s64) scaled;
}

whole :: (v: Vector3) -> [3] s64 { return .[whole(v.x), whole(v.y), whole(v.z)]; }
minus :: (a: [3] s64, b: [3] s64) -> [3] s64 { return .[a[0] - b[0], a[1] - b[1], a[2] - b[2]]; }
reach :: (v: [3] s64) -> S128 { return to_s128(abs(v[0]) + abs(v[1]) + abs(v[2])); }
cross :: (a: [3] s64, b: [3] s64) -> [3] s64 { return .[a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]; }
dot :: (a: [3] s64, b: [3] s64) -> S128 { return to_s128(a[0]) * to_s128(b[0]) + to_s128(a[1]) * to_s128(b[1]) + to_s128(a[2]) * to_s128(b[2]); }

is_close :: (a: S128, b: S128, size: S128) -> bool {
    difference := ifx a < b then b - a else a - b;
    return difference <= size >> 47;
}

exact_sphere :: (n: Numbers) -> Exact_Answer {
    to_center, direction, radius := minus(whole(n.points[0]), whole(n.position)), whole(n.direction), to_s128(whole(n.radius));
    if dot(to_center, to_center) < radius * radius return .{hit = true};
    if dot(to_center, direction) < to_s128(0) return .{hit = false};
    across := cross(to_center, direction);
    passes_at, reaches_to := dot(across, across), radius * radius * dot(direction, direction);
    return .{passes_at <= reaches_to, is_close(passes_at, reaches_to, reaches_to)};
}

exact_box :: (n: Numbers) -> Exact_Answer {
    position, direction, low, high := whole(n.position), whole(n.direction), whole(n.points[0]), whole(n.points[1]);
    starts_inside, enters := true, false;
    for axis: 0..2 {
        if position[axis] <= low[axis] || position[axis] >= high[axis] starts_inside = false;
        if direction[axis] < 0 position[axis], direction[axis], low[axis], high[axis] = -position[axis], -direction[axis], -high[axis], -low[axis];
        if direction[axis] == 0 && (position[axis] <= low[axis] || position[axis] >= high[axis]) return .{hit = false};
        if direction[axis] > 0 && low[axis] >= position[axis] enters = true;
        if direction[axis] > 0 && high[axis] < position[axis] return .{hit = false};
    }
    answer := Exact_Answer.{hit = starts_inside || enters};
    if starts_inside return answer;
    for a: 0..2 for b: 0..2 {
        if direction[a] == 0 || direction[b] == 0 continue;
        entry, exit := to_s128(low[a] - position[a]) * to_s128(direction[b]), to_s128(high[b] - position[b]) * to_s128(direction[a]);
        if entry > exit answer.hit = false;
        if is_close(entry, exit, exit) answer.is_close = true;
    }
    return answer;
}

exact_triangle :: (n: Numbers, first: int, second: int, third: int) -> Exact_Answer {
    position, direction := whole(n.position), whole(n.direction);
    a, b, c := minus(whole(n.points[first]), position), minus(whole(n.points[second]), position), minus(whole(n.points[third]), position);
    NOTHING := to_s128(0);
    positive, negative, close := false, false, false;
    for edge: ([2][3] s64).[.[a, b], .[b, c], .[c, a]] {
        side := dot(direction, cross(edge[0], edge[1]));
        if side > NOTHING positive = true;
        if side < NOTHING negative = true;
        if is_close(side, NOTHING, reach(direction) * reach(edge[0]) * reach(edge[1])) close = true;
    }
    normal := cross(minus(b, a), minus(c, a));
    approach, way := dot(direction, normal), dot(a, normal);
    if approach < NOTHING approach, way = -approach, -way;
    return .{!(positive && negative) && approach > NOTHING && way * to_s128(1000000) > approach, close};
}

exact_quad :: (n: Numbers) -> Exact_Answer {
    first, second := exact_triangle(n, 0, 1, 3), exact_triangle(n, 1, 2, 3);
    return .{first.hit || second.hit, first.is_close || second.is_close};
}

lies_on_the_sphere :: (n: Numbers, collision: RayCollision) -> bool {
    center := n.points[0];
    squared_distance: float64;
    for 0..2 squared_distance += (cast(float64) n.position.component[it] - center.component[it]) * (cast(float64) n.position.component[it] - center.component[it]);
    starts_inside := squared_distance < cast(float64) n.radius * n.radius;
    tolerance := max(abs(center.x), abs(center.y), abs(center.z), n.radius) * 0.000001;
    return is_near(center + collision.normal * ifx starts_inside then -n.radius else n.radius, collision.point, tolerance);
}

lies_on_the_box :: (n: Numbers, collision: RayCollision) -> bool {
    low, high := n.points[0], n.points[1];
    starts_inside := true;
    for axis: 0..2 if n.position.component[axis] <= low.component[axis] || n.position.component[axis] >= high.component[axis] starts_inside = false;
    for axis: 0..2 {
        point, normal, direction := collision.point.component[axis], collision.normal.component[axis], n.direction.component[axis];
        if point < low.component[axis] || point > high.component[axis] return false;
        if normal == 0 continue;
        if normal > 0 && direction >= 0 || normal < 0 && direction <= 0 return false;
        if point != ifx (direction > 0) != starts_inside then low.component[axis] else high.component[axis] return false;
    }
    return true;
}

lies_between_the_corners :: (n: Numbers, collision: RayCollision, count: int) -> bool {
    for axis: 0..2 {
        lowest, highest := n.points[0].component[axis], n.points[0].component[axis];
        for corner: 1..count - 1 {
            lowest = min(lowest, n.points[corner].component[axis]);
            highest = max(highest, n.points[corner].component[axis]);
        }
        if collision.point.component[axis] < lowest || collision.point.component[axis] > highest return false;
    }
    return true;
}

to_raylib :: (v: Vector3) -> Raylib.Vector3 { return .{v.x, v.y, v.z}; }
to_raylib :: (r: Ray) -> Raylib.Ray { return .{to_raylib(r.position), to_raylib(r.direction)}; }
from_raylib :: (v: Raylib.Vector3) -> Vector3 { return .{v.x, v.y, v.z}; }
from_raylib :: (c: Raylib.RayCollision) -> RayCollision {
    if !c.hit return .{};
    return .{true, c.distance, from_raylib(c.point), from_raylib(c.normal)};
}
raylib_box :: (min: Vector3, max: Vector3) -> Raylib.BoundingBox { return .{to_raylib(min), to_raylib(max)}; }
only :: (hit: bool) -> RayCollision { return .{hit = hit}; }

raylib_sphere :: (n: Numbers) -> RayCollision {
    speed := length(n.direction);
    collision := from_raylib(Raylib.GetRayCollisionSphere(to_raylib(Ray.{n.position, n.direction / speed}), to_raylib(n.points[0]), n.radius));
    collision.distance /= speed;
    return collision;
}

TESTS :: Test.[
    .{"check_collision_spheres",
      (n: Numbers) => only(check_collision_spheres(n.points[0], n.radius, n.points[1], n.other_radius)),
      (n: Numbers) => only(Raylib.CheckCollisionSpheres(to_raylib(n.points[0]), n.radius, to_raylib(n.points[1]), n.other_radius)), 2, 2, null, null},
    .{"check_collision_boxes",
      (n: Numbers) => only(check_collision_boxes(.{n.points[0], n.points[1]}, .{n.points[2], n.points[3]})),
      (n: Numbers) => only(Raylib.CheckCollisionBoxes(raylib_box(n.points[0], n.points[1]), raylib_box(n.points[2], n.points[3]))), 4, 0, null, null},
    .{"check_collision_box_sphere",
      (n: Numbers) => only(check_collision_box_sphere(.{n.points[0], n.points[1]}, n.points[2], n.radius)),
      (n: Numbers) => only(Raylib.CheckCollisionBoxSphere(raylib_box(n.points[0], n.points[1]), to_raylib(n.points[2]), n.radius)), 3, 1, null, null},
    .{"get_ray_collision_sphere", (n: Numbers) => get_ray_collision_sphere(n.ray, n.points[0], n.radius), raylib_sphere, 1, 1, exact_sphere, lies_on_the_sphere},
    .{"get_ray_collision_box",
      (n: Numbers) => get_ray_collision_box(n.ray, .{n.points[0], n.points[1]}),
      (n: Numbers) => from_raylib(Raylib.GetRayCollisionBox(to_raylib(n.ray), raylib_box(n.points[0], n.points[1]))), 2, 0,
      exact_box, lies_on_the_box},
    .{"get_ray_collision_triangle",
      (n: Numbers) => get_ray_collision_triangle(n.ray, n.points[0], n.points[1], n.points[2]),
      (n: Numbers) => from_raylib(Raylib.GetRayCollisionTriangle(to_raylib(n.ray), to_raylib(n.points[0]), to_raylib(n.points[1]), to_raylib(n.points[2]))), 3, 0,
      (n: Numbers) => exact_triangle(n, 0, 1, 2), (n: Numbers, collision: RayCollision) => lies_between_the_corners(n, collision, 3)},
    .{"get_ray_collision_quad",
      (n: Numbers) => get_ray_collision_quad(n.ray, n.points[0], n.points[1], n.points[2], n.points[3]),
      (n: Numbers) => from_raylib(Raylib.GetRayCollisionQuad(to_raylib(n.ray), to_raylib(n.points[0]), to_raylib(n.points[1]), to_raylib(n.points[2]), to_raylib(n.points[3]))), 4, 0,
      exact_quad,
      (n: Numbers, collision: RayCollision) => lies_between_the_corners(n, collision, 4)}
];

used_numbers :: (test: Test, n: *Numbers) -> [..] *float32 {
    used: [..] *float32;
    used.allocator = temp;
    if test.exact_answer for 0..2 array_add(*used, *n.position.component[it], *n.direction.component[it]);
    for point: 0..test.points - 1 for 0..2 array_add(*used, *n.points[point].component[it]);
    if test.radii > 0 array_add(*used, *n.radius);
    if test.radii > 1 array_add(*used, *n.other_radius);
    return used;
}

check_unusable_numbers :: () {
    for test: TESTS {
        good := Numbers.{.{.{1, 1, 5}, .{0, 0, -1}}, .[.{0, 0, 0}, .{4, 0, 0}, .{4, 4, 0}, .{0, 4, 0}], 3, 3};
        if test.name == {
            case "check_collision_boxes"; good.points = .[.{0, 0, 0}, .{4, 4, 4}, .{1, 1, 1}, .{5, 5, 5}];
            case "check_collision_box_sphere"; #through;
            case "get_ray_collision_box"; good.points[1] = .{4, 4, 4};
        }
        expect(tprint("% hits before a number is replaced", test.name), test.ours(good).hit);
        for number: 0..used_numbers(test, *good).count - 1 for bad: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
            broken := good;
            used_numbers(test, *broken)[number].* = bad;
            expect_miss(tprint("% with % as number %", test.name, bad, number), test.ours(broken));
        }
        for 1..200000 {
            reset_temporary_storage();
            extreme: Numbers;
            VALUES :: float32.[0, 1, -1, 3, 1.0e-20, -1.0e20, SMALLEST, -SMALLEST, LARGEST, -LARGEST];
            for used_numbers(test, *extreme) it.* = VALUES[random_get() % VALUES.count];
            result := test.ours(extreme);
            if !result.hit || !test.exact_answer continue;
            is_a_point := test.points == 1 && extreme.radius == 0;
            if is_finite(result.distance) && result.distance >= 0 && test.lies_on_the_object(extreme, result) &&
               is_near(length(result.normal), ifx is_a_point then 0.0 else 1.0, 0.000001) continue;
            print("FAIL % gives % with %\n", test.name, result, extreme);
            exit(1);
        }
    }
}

Spacing :: enum {
    RANDOM;
    QUARTERS;
    TENTHS;
}

random_coordinate :: (spacing: Spacing) -> float32 {
    if spacing == .RANDOM return random_get_within_range(-10, 10);
    steps := cast(s64) (random_get() % 25) - 12;
    return cast(float32) (steps / ifx spacing == .QUARTERS then 4.0 else 10.0);
}

random_point :: (spacing: Spacing) -> Vector3 {
    return .{random_coordinate(spacing), random_coordinate(spacing), random_coordinate(spacing)};
}

random_numbers :: (test: Test, spacing: Spacing) -> Numbers {
    n := Numbers.{.{random_point(spacing), random_point(spacing)}, .[random_point(spacing), random_point(spacing), random_point(spacing), random_point(spacing)],
                  abs(random_coordinate(spacing)), abs(random_coordinate(spacing))};
    while n.direction == Vector3.{0, 0, 0} n.direction = random_point(spacing);
    if test.name == "get_ray_collision_quad" n.points[2] = n.points[1] + n.points[3] - n.points[0];
    if test.name == "get_ray_collision_box" || test.name == "check_collision_box_sphere" || test.name == "check_collision_boxes" {
        for first: int.[0, 2] {
            if first == 2 && test.name != "check_collision_boxes" continue;
            low, high := n.points[first], n.points[first + 1];
            for 0..2 {
                n.points[first].component[it] = min(low.component[it], high.component[it]);
                n.points[first + 1].component[it] = max(low.component[it], high.component[it]);
            }
        }
    }
    return n;
}

raylib_is_reliable :: (test: Test, n: Numbers, theirs: RayCollision) -> bool {
    if !test.exact_answer || !theirs.hit return true;
    if theirs.distance < 0 || abs(dot(theirs.normal, n.direction)) < 0.1 * length(n.direction) return false;
    if test.name == "get_ray_collision_sphere" return n.radius >= 0.1;
    return test.name != "get_ray_collision_box" || raylib_knows_the_side(theirs.point, n.points[0], n.points[1]);
}

is_same :: (n: Numbers, ours: RayCollision, theirs: RayCollision) -> bool {
    TOLERANCE :: 0.002;
    speed := length(n.direction);
    return ours.hit == theirs.hit && is_near(ours.distance * speed, theirs.distance * speed, TOLERANCE) &&
           is_near(ours.point, theirs.point, TOLERANCE) && is_near(ours.normal, theirs.normal, TOLERANCE);
}

fits_the_geometry :: (test: Test, n: Numbers, collision: RayCollision) -> bool {
    if !is_near(n.position + n.direction * collision.distance, collision.point, 0.00002) return false;
    if !test.lies_on_the_object(n, collision) return false;
    normal := collision.normal;
    if test.points < 3 return dot(normal, n.direction) <= 0.00001 * length(n.direction);
    side, other_side := n.points[1] - n.points[0], n.points[test.points - 1] - n.points[0];
    return abs(dot(normal, side)) < 0.00001 * length(side) && abs(dot(normal, other_side)) < 0.00001 * length(other_side) &&
           dot(normal, cross(side, other_side)) > 0 && abs(dot(normal, collision.point - n.points[0])) < 0.00002;
}

raylib_knows_the_side :: (point: Vector3, low: Vector3, high: Vector3) -> bool {
    sides := 0;
    for axis: 0..2 {
        size := high.component[axis] - low.component[axis];
        if size == 0 return false;
        if min(point.component[axis] - low.component[axis], high.component[axis] - point.component[axis]) <= 0.004 * size sides += 1;
    }
    return sides == 1;
}

compare_with_raylib :: (spacing: Spacing) {
    print("raylib with % input:", spacing);
    for test: TESTS {
        hits, compared, differences: int;
        for 1..200000 {
            reset_temporary_storage();
            n := random_numbers(test, spacing);
            ours, theirs := test.ours(n), test.theirs(n);
            if test.exact_answer {
                if spacing != .RANDOM {
                    exact := test.exact_answer(n);
                    if ours.hit != exact.hit && (spacing == .QUARTERS || !exact.is_close) stop("the exact answer", test, n, ours, theirs);
                }
                if ours.hit && !fits_the_geometry(test, n, ours) stop("the geometry", test, n, ours, theirs);
            }
            hits += cast(int) ours.hit;
            if ours.hit == theirs.hit && !raylib_is_reliable(test, n, theirs) continue;
            compared += cast(int) ours.hit;
            if is_same(n, ours, theirs) continue;
            differences += 1;
            if spacing == .RANDOM || !test.exact_answer stop("raylib", test, n, ours, theirs);
        }
        expect(tprint("enough hits of %", test.name), compared > 500);
        print(" % %/%/%", test.name, differences, hits, compared);
    }
    print("\n");
}

stop :: (reason: string, test: Test, n: Numbers, ours: RayCollision, theirs: RayCollision) {
    print("\nFAIL % does not match %: %, raylib %, input %\n", test.name, reason, ours, theirs, n);
    exit(1);
}

main :: () {
    random_seed(20261226);
    check_spheres();
    check_boxes();
    check_box_and_sphere();
    check_ray_and_sphere();
    check_ray_and_box();
    check_ray_and_triangle();
    check_ray_that_starts_at_a_triangle();
    check_ray_at_a_corner();
    check_corner_shared_by_triangles();
    check_ray_and_quad();
    check_seam_of_a_quad();
    check_unusable_numbers();
    compare_with_raylib(.RANDOM);
    compare_with_raylib(.QUARTERS);
    compare_with_raylib(.TENTHS);
    print("PASS 3D collisions\n");
}
