#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

THREE_FOUR_FIVE_DEGREES : float32 : 36.869896;
ROOT_HALF : float32 : 0.70710677;
HUGE : float32 : 3.0e38;
NOT_FINITE :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];

VIEWPORT :: Vector2.{520, 320};
WIDE :: Vector2.{200, 100};
FACING_ORIGIN :: Camera3D.{position = .{0, 0, 5}, fovy = 90};
SIDEWAYS :: Camera3D.{position = .{0, 0, 5}, fovy = 10, projection = .ORTHOGRAPHIC};
AHEAD :: Vector3.{0, 0, -1};

expect :: (condition: bool, format: string, args: .. Any) {
    if condition return;
    print("FAIL ");
    print(format, ..args);
    print("\n");
    exit(1);
}

expect_near :: (name: string, actual: [] float32, expected: [] float32, tolerance: float32) {
    for actual expect(abs(it - expected[it_index]) <= tolerance, "%: expected %, got %", name, expected, actual);
}

expect_near :: (name: string, actual: Vector2, expected: Vector2, tolerance: float32 = 0.0001) {
    expect_near(name, float32.[actual.x, actual.y], float32.[expected.x, expected.y], tolerance);
}

expect_near :: (name: string, actual: Vector3, expected: Vector3, tolerance: float32 = 0.000001) {
    expect_near(name, float32.[actual.x, actual.y, actual.z], float32.[expected.x, expected.y, expected.z], tolerance);
}

expect_near :: (name: string, actual: Matrix, expected: [16] float32, tolerance: float32 = 0.0001) {
    expect_near(name, transpose(actual).floats, expected, tolerance);
}

expect_identity :: (name: string, matrix: Matrix, ok: bool) {
    expect(!ok, "%: accepted", name);
    for matrix.floats expect(it == ifx it_index % 5 == 0 then cast(float32) 1 else 0, "%: failure gave %", name, matrix);
}

from_middle :: (view: Camera2D, size: Vector2 = VIEWPORT) -> Camera2D {
    camera := view;
    camera.offset += size / 2;
    return camera;
}

expect_mapping :: (name: string, view: Camera2D, world: Vector2, screen: Vector2, size: Vector2 = VIEWPORT) {
    camera := from_middle(view, size);
    expect_near(name, get_world_to_screen_2d(world, camera), screen);
    expect_near(name, get_screen_to_world_2d(screen, camera), world);
    matrix, ok := get_camera_matrix_2d(camera);
    expect(ok, "%: get_camera_matrix_2d failed", name);
    expect_near(name, vector2_transform(world, matrix), screen);
}

check_view_2d :: () {
    expect_mapping("target and zoom", .{target = .{18, 4}, zoom = 2}, .{0, 0}, .{224, 152});
    expect_mapping("negative zoom mirrors", .{target = .{18, 4}, zoom = -2}, .{0, 0}, .{296, 168});
    expect_mapping("offset", .{offset = .{10, -20}}, .{3, 4}, .{273, 144});
    expect_mapping("quarter turn of +X", .{rotation = 90}, .{30, 0}, .{260, 190});
    expect_mapping("quarter turn of +Y", .{rotation = 90}, .{0, 30}, .{230, 160});
    expect_mapping("quarter turn back", .{rotation = -90}, .{30, 0}, .{260, 130});
    expect_near("same turn as Transform2", transform_point(rotation(90 * DEG2RAD), .{30, 0}), .{0, 30});

    all := Camera2D.{target = .{18, 4}, zoom = 2, rotation = 90, offset = .{10, -20}};
    expect_mapping("all four fields", all, .{0, 0}, .{278, 104});
    expect_mapping("all four fields", all, .{28, 9}, .{260, 160});
    expect_mapping("target stays on the offset", all, .{18, 4}, .{270, 140});
    expect_mapping("after a resize", all, .{0, 0}, .{338, 124}, .{640, 360});
    expect_mapping("after a resize", all, .{28, 9}, .{320, 180}, .{640, 360});

    slanted := Camera2D.{target = .{1, 2}, zoom = 5, rotation = THREE_FOUR_FIVE_DEGREES, offset = .{-7, 3}};
    expect_mapping("3-4-5 turn of +X", slanted, .{11, 2}, .{83, 63}, .{100, 60});
    expect_mapping("3-4-5 turn of +Y", slanted, .{1, 12}, .{13, 73}, .{100, 60});

    matrix, ok := get_camera_matrix_2d(from_middle(all));
    expect(ok, "2D matrix failed");
    expect_near("2D matrix", matrix, .[0, 2, 0, 0, -2, 0, 0, 0, 0, 0, 1, 0, 278, 104, 0, 1]);

    far := from_middle(.{target = .{1.0e24, -1.0e24}, zoom = 2, rotation = 28.64789, offset = .{10, -20}});
    screen := get_world_to_screen_2d(far.target, far);
    expect(screen.x == 270 && screen.y == 140, "far target maps to %", screen);

    for target: Vector2.[.{1.0e18, 0}, .{0, -1.0e18}] {
        camera := from_middle(.{target = target, zoom = 2, rotation = THREE_FOUR_FIVE_DEGREES});
        beside := Vector2.{ifx target.x then target.x else 100, ifx target.y then target.y else 100};
        expected := ifx target.x then Vector2.{140, 320} else .{420, 280};
        expect_near("beside a far target", get_world_to_screen_2d(beside, camera), expected);
        expect_near("back beside a far target", get_screen_to_world_2d(expected, camera), beside);
    }
    print("2D camera\n");
}

expect_no_view :: (name: string, view: Camera2D) {
    camera := from_middle(view);
    point := get_world_to_screen_2d(.{10, 20}, camera);
    expect(point.x == 0 && point.y == 0, "%: get_world_to_screen_2d gave %", name, point);
    point = get_screen_to_world_2d(.{10, 20}, camera);
    expect(point.x == 0 && point.y == 0, "%: get_screen_to_world_2d gave %", name, point);
    matrix, ok := get_camera_matrix_2d(camera);
    expect_identity(name, matrix, ok);
}

check_rejected_2d :: () {
    world := get_screen_to_world_2d(.{10, 20}, from_middle(.{zoom = 0}));
    expect(world.x == 0 && world.y == 0, "zoom 0: get_screen_to_world_2d gave %", world);
    for NOT_FINITE {
        expect_no_view(tprint("zoom %", it), .{zoom = it});
        expect_no_view(tprint("rotation %", it), .{rotation = it});
        expect_no_view(tprint("offset x %", it), .{offset = .{it, 0}});
        expect_no_view(tprint("offset y %", it), .{offset = .{0, it}});
        expect_no_view(tprint("target %", it), .{target = .{0, it}});
    }

    distant := from_middle(.{target = .{HUGE, 0}, zoom = 2});
    matrix, ok := get_camera_matrix_2d(distant);
    expect_identity("matrix offset overflow", matrix, ok);
    screen := get_world_to_screen_2d(distant.target, distant);
    expect(screen.x == 260 && screen.y == 160, "target of a distant view maps to %", screen);
    print("Rejected 2D cameras\n");
}

expect_pixel :: (name: string, camera: Camera3D, world: Vector3, pixel: Vector2, size: Vector2 = WIDE, tolerance: float32 = 0.0001) {
    actual, ok := get_world_to_screen(world, camera, xx size.x, xx size.y);
    expect(ok, "%: get_world_to_screen failed for %", name, world);
    expect_near(name, actual, pixel, tolerance);
}

expect_behind :: (name: string, camera: Camera3D, world: Vector3, mirrored: Vector2, tolerance: float32 = 0.0001) {
    actual, ok := get_world_to_screen(world, camera, xx WIDE.x, xx WIDE.y);
    expect(!ok, "%: get_world_to_screen reported % in front of the camera", name, world);
    expect_near(name, actual, mirrored, tolerance);
}

expect_no_pixel :: (name: string, camera: Camera3D, world: Vector3, size: Vector2 = WIDE) {
    pixel, ok := get_world_to_screen(world, camera, xx size.x, xx size.y);
    expect(!ok && pixel.x == 0 && pixel.y == 0, "%: get_world_to_screen gave %, %", name, pixel, ok);
}

expect_flag :: (name: string, camera: Camera3D, world: Vector3, expected: bool) {
    _, in_front := get_world_to_screen(world, camera, xx WIDE.x, xx WIDE.y);
    expect(in_front == expected, "%: % from % to % is % in front", name, world, camera.position, camera.target, ifx in_front then "" else "not");
}

check_camera_plane :: () {
    slanted := Camera3D.{target = .{4, 0, -3}, fovy = 90};
    slanted_flat := Camera3D.{target = .{4, 0, -3}, fovy = 10, projection = .ORTHOGRAPHIC};
    expect_no_pixel("on the slanted camera plane", slanted, .{3, 0, 4});
    expect_pixel("in front of the slanted camera plane", slanted, .{3.8, 0, 3.4}, .{350, 50}, tolerance = 0.001);
    expect_behind("behind the slanted camera plane", slanted, .{2.2, 0, 4.6}, .{-150, 50}, tolerance = 0.001);
    expect_behind("orthographic, on the slanted camera plane", slanted_flat, .{3, 0, 4}, .{150, 50});
    expect_pixel("orthographic, in front of the slanted camera plane", slanted_flat, .{3.8, 0, 3.4}, .{150, 50});
    expect_behind("orthographic, behind the slanted camera plane", slanted_flat, .{2.2, 0, 4.6}, .{150, 50});

    ONE_STEP_PAST_THREE   : float32 : 3.0000002;
    ONE_STEP_BEFORE_THREE : float32 : 2.9999998;
    for projection: CameraProjection.[.PERSPECTIVE, .ORTHOGRAPHIC] {
        camera := slanted;
        camera.projection = projection;
        expect_flag("nearest point in front", camera, .{ONE_STEP_PAST_THREE, 0, 4}, true);
        expect_flag("nearest point behind", camera, .{ONE_STEP_BEFORE_THREE, 0, 4}, false);
        for x: -9..9 for z: -9..9 if x != 0 || z != 0 {
            camera.target = .{xx x, 0, xx z};
            for steps: 1..9 expect_flag("point on the camera plane", camera, .{xx(steps * -z), 0, xx(steps * x)}, false);
        }
    }
}

check_projection :: () {
    expect_pixel("target", FACING_ORIGIN, .{0, 0, 0}, .{100, 50});
    expect_pixel("+X goes right", FACING_ORIGIN, .{1, 0, 0}, .{110, 50});
    expect_pixel("+Y goes up", FACING_ORIGIN, .{0, 1, 0}, .{100, 40});
    expect_pixel("twice as deep", FACING_ORIGIN, .{10, 0, -5}, .{150, 50});
    expect_pixel("tall viewport", FACING_ORIGIN, .{1, 1, 0}, .{70, 80}, .{100, 200});
    expect_pixel("outside the viewport", FACING_ORIGIN, .{60, 0, 0}, .{700, 50});
    set_clip_planes(1, 8);
    expect_pixel("nearer than the near plane", FACING_ORIGIN, .{0.25, 0, 4.5}, .{125, 50});
    expect_pixel("past the far plane", FACING_ORIGIN, .{0, 20, -95}, .{100, 40});
    set_clip_planes(0.05, 4000);

    above := FACING_ORIGIN;
    above.position = .{0, -5, 0};
    above.up = .{0, 0, 1};
    expect_pixel("Z-up", above, .{1, 0, 2}, .{110, 30});
    rolled := FACING_ORIGIN;
    rolled.up = .{3, 0, 0};
    expect_pixel("X-up", rolled, .{1, 0, 0}, .{100, 40});
    expect_pixel("X-up", rolled, .{0, 1, 0}, .{90, 50});
    tilted := FACING_ORIGIN;
    tilted.up = .{0, 1, 7};
    expect_pixel("up need not be perpendicular", tilted, .{1, 1, 0}, .{110, 40});
    distant := FACING_ORIGIN;
    distant.position.x = 1000000;
    distant.target.x = 1000000;
    expect_pixel("far from the origin", distant, .{1000001, 0, 0}, .{110, 50});
    distant = .{position = .{1000001, 0, 0}, target = .{1000004, 0, -4}, fovy = 90};
    expect_pixel("far from the origin at an angle", distant, .{1000008, 0, -1}, .{150, 50});

    rendered := Camera3D.{position = .{4, 2, 1}, target = .{0, 2, 1}, fovy = 90};
    expect_pixel("rendered orange triangle", rendered, .{2, 1.5, 1.5}, .{224, 160}, .{512, 256});
    expect_pixel("rendered orange triangle", rendered, .{2, 2.5, 1}, .{256, 96}, .{512, 256});
    expect_pixel("rendered blue triangle", rendered, .{0, 0, -1}, .{320, 192}, .{512, 256});
    expect_pixel("rendered teal base", rendered, .{2, 1.25, 3.75}, .{80, 176}, .{512, 256});
    expect_pixel("rendered teal base after a resize", rendered, .{2, 1.25, 3.75}, .{24, 264}, .{576, 384});

    expect_behind("behind", FACING_ORIGIN, .{0, 0, 6}, .{100, 50});
    expect_behind("behind and to the side", FACING_ORIGIN, .{3, 2, 6}, .{-50, 150});
    check_camera_plane();
    expect_no_pixel("on the camera plane", FACING_ORIGIN, .{3, 2, 5});
    expect_no_pixel("at the camera", FACING_ORIGIN, .{0, 0, 5});
    for NOT_FINITE for axis: 0..2 {
        point: [3] float32;
        point[axis] = it;
        expect_no_pixel(tprint("point %", point), FACING_ORIGIN, .{point[0], point[1], point[2]});
    }
    expect_no_pixel("pixel overflow", FACING_ORIGIN, .{HUGE, 0, 4});

    for z: float32.[4.9, 0, -5000] {
        expect_pixel("orthographic, any depth", SIDEWAYS, .{1, 2, z}, .{110, 30});
        expect_pixel("orthographic, tall viewport", SIDEWAYS, .{1, 2, z}, .{70, 60}, .{100, 200});
    }
    expect_behind("orthographic, level with the camera", SIDEWAYS, .{1, 2, 5}, .{110, 30});
    expect_behind("orthographic, behind", SIDEWAYS, .{1, 2, 6}, .{110, 30});
    print("Projection\n");
}

expect_ray :: (name: string, camera: Camera3D, pixel: Vector2, direction: Vector3, start: Vector3, size: Vector2 = WIDE) {
    ray, ok := get_screen_to_world_ray(pixel, camera, xx size.x, xx size.y);
    expect(ok, "%: get_screen_to_world_ray failed", name);
    expect_near(name, ray.direction, direction);
    expect_near(name, ray.position, start);
}

expect_ray :: (name: string, camera: Camera3D, pixel: Vector2, direction: Vector3, size: Vector2 = WIDE) {
    expect_ray(name, camera, pixel, direction, camera.position, size);
}

check_rays :: () {
    ROOT_FIFTH    : float32 : 0.4472136;
    ROOT_SIXTH    : float32 : 0.4082483;
    ROOT_TENTH    : float32 : 0.3162278;
    SINE_22_5     : float32 : 0.38268343;
    COSINE_22_5   : float32 : 0.9238795;
    expect_ray("middle", FACING_ORIGIN, .{100, 50}, .{0, 0, -1});
    expect_ray("top left", FACING_ORIGIN, .{0, 0}, Vector3.{-2, 1, -1} * ROOT_SIXTH);
    expect_ray("top right", FACING_ORIGIN, .{200, 0}, Vector3.{2, 1, -1} * ROOT_SIXTH);
    expect_ray("bottom left", FACING_ORIGIN, .{0, 100}, Vector3.{-2, -1, -1} * ROOT_SIXTH);
    expect_ray("bottom right", FACING_ORIGIN, .{200, 100}, Vector3.{2, -1, -1} * ROOT_SIXTH);
    expect_ray("right edge", FACING_ORIGIN, .{200, 50}, Vector3.{2, 0, -1} * ROOT_FIFTH);
    expect_ray("top edge", FACING_ORIGIN, .{100, 0}, Vector3.{0, 1, -1} * ROOT_HALF);
    expect_ray("past the right edge", FACING_ORIGIN, .{250, 50}, Vector3.{3, 0, -1} * ROOT_TENTH);
    expect_ray("tall right edge", FACING_ORIGIN, .{100, 100}, Vector3.{1, 0, -2} * ROOT_FIFTH, .{100, 200});
    expect_ray("default camera, top edge", .{position = .{0, 0, 5}}, .{260, 0}, .{0, SINE_22_5, -COSINE_22_5}, VIEWPORT);

    slanted := Camera3D.{position = .{1, 2, 3}, target = .{4, 6, 15}};
    expect_ray("middle points at the target", slanted, .{260, 160}, Vector3.{3, 4, 12} / 13, VIEWPORT);

    for camera: Camera3D.[FACING_ORIGIN, slanted, .{position = .{-6, 1, 2}, target = .{3, -2, 4}, up = .{0, 0.2, 1}}] {
        for pixel: Vector2.[.{0, 0}, .{260, 160}, .{519.5, 0.5}, .{12, 300}, .{-80, 400}] {
            ray, ok := get_screen_to_world_ray(pixel, camera, xx VIEWPORT.x, xx VIEWPORT.y);
            expect(ok, "ray through % failed", pixel);
            for distance: float32.[2, 30, 900] {
                expect_pixel("point on a ray", camera, ray.position + ray.direction * distance, pixel, VIEWPORT, 0.002);
            }
        }
    }

    expect_ray("orthographic, middle", SIDEWAYS, .{100, 50}, AHEAD, .{0, 0, 4.95});
    expect_ray("orthographic, top right", SIDEWAYS, .{200, 0}, AHEAD, .{10, 5, 4.95});
    expect_ray("orthographic, tall viewport", SIDEWAYS, .{100, 200}, AHEAD, .{2.5, -5, 4.95}, .{100, 200});
    set_clip_planes(2, 8);
    expect_ray("orthographic, moved near plane", SIDEWAYS, .{110, 50}, AHEAD, .{1, 0, 3});
    expect_ray("perspective, moved near plane", FACING_ORIGIN, .{100, 50}, AHEAD);
    set_clip_planes(0.05, 4000);
    print("Rays\n");
}

expect_near_view :: (name: string, camera: Camera3D, expected: [16] float32) {
    matrix, ok := get_camera_matrix(camera);
    expect(ok, "%: get_camera_matrix failed", name);
    expect_near(name, matrix, expected, 0.000002);
    matrix, ok = get_camera_view_matrix(*camera);
    expect(ok, "%: get_camera_view_matrix failed", name);
    expect_near(name, matrix, expected, 0.000002);
}

check_view_matrix :: () {
    for Camera3D.[FACING_ORIGIN, SIDEWAYS] expect_near_view("facing the origin", it, .[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, -5, 1]);
    side := Camera3D.{position = .{4, 2, 1}, target = .{0, 2, 1}};
    expect_near_view("facing -X", side, .[0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0, 1, -2, -4, 1]);
    above := Camera3D.{position = .{0, -5, 0}, target = .{0, 0, 0}, up = .{0, 1, 2}};
    expect_near_view("facing +Y", above, .[1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 0, 0, -5, 1]);

    distant := Camera3D.{position = .{HUGE, HUGE, HUGE}, target = .{0, 0, 0}};
    matrix, ok := get_camera_matrix(distant);
    expect_identity("view offset overflow", matrix, ok);
    print("View matrix\n");
}

expect_projection :: (name: string, camera: Camera3D, aspect: float32, expected: [16] float32) {
    matrix, ok := get_camera_projection_matrix(*camera, aspect);
    expect(ok, "%: get_camera_projection_matrix failed", name);
    expect_near(name, matrix, expected, 0.000001);
}

check_projection_matrix :: () {
    set_clip_planes(1, 3);
    expect_projection("perspective", FACING_ORIGIN, 2, .[0.5, 0, 0, 0, 0, 1, 0, 0, 0, 0, -2, -1, 0, 0, -3, 0]);
    expect_projection("orthographic", SIDEWAYS, 2, .[0.1, 0, 0, 0, 0, 0.2, 0, 0, 0, 0, -1, 0, 0, 0, -2, 1]);
    expect_projection("orthographic, tall", SIDEWAYS, 0.5, .[0.4, 0, 0, 0, 0, 0.2, 0, 0, 0, 0, -1, 0, 0, 0, -2, 1]);
    set_clip_planes(0.05, 4000);
    print("Projection matrix\n");
}

check_clip_planes :: () {
    set_clip_planes(2, 8);
    Planes :: struct { near, far: float64; }
    for Planes.[.{0, 8}, .{-1, 8}, .{3, 3}, .{3, 2}, .{FLOAT64_NAN, 8}, .{1, FLOAT64_NAN}, .{1, FLOAT64_INFINITY}] {
        ok, error := set_clip_planes(it.near, it.far);
        expect(!ok && error == "The clip planes must be finite and satisfy 0 < near < far.", "planes % gave %, %", it, ok, error);
        expect_ray("planes stay after a mistake", SIDEWAYS, .{100, 50}, AHEAD, .{0, 0, 3});
    }
    set_clip_planes(0.05, 4000);
    print("Clip planes\n");
}

expect_no_camera :: (name: string, camera: Camera3D) {
    matrix, ok := get_camera_matrix(camera);
    expect_identity(name, matrix, ok);
    expect_no_pixel(name, camera, .{0.5, 0.25, -3});
    expect_no_ray(name, camera, .{100, 50}, WIDE);
}

expect_no_lens :: (name: string, camera: Camera3D) {
    matrix, ok := get_camera_projection_matrix(*camera, 2);
    expect_identity(name, matrix, ok);
    expect_no_camera(name, camera);
}

expect_no_ray :: (name: string, camera: Camera3D, pixel: Vector2, size: Vector2) {
    ray, ok := get_screen_to_world_ray(pixel, camera, xx size.x, xx size.y);
    expect(!ok, "%: get_screen_to_world_ray accepted", name);
    expect(ray.position.x == 0 && ray.position.y == 0 && ray.position.z == 0 &&
        ray.direction.x == 0 && ray.direction.y == 0 && ray.direction.z == 0, "%: failure gave %", name, ray);
}

check_rejected_3d :: () {
    expect_no_camera("camera without values", .{});
    expect_no_camera("up along the view", .{target = AHEAD, up = .{0, 0, 1}});
    expect_no_camera("up against the view", .{target = AHEAD, up = .{0, 0, -4}});
    expect_no_camera("zero up", .{target = AHEAD, up = .{}});
    for projection: CameraProjection.[.PERSPECTIVE, .ORTHOGRAPHIC] {
        for float32.[0, -1, FLOAT32_NAN, FLOAT32_INFINITY] {
            expect_no_lens(tprint("fovy %, %", it, projection), .{target = AHEAD, fovy = it, projection = projection});
        }
    }
    expect_no_lens("fovy 180", .{target = AHEAD, fovy = 180});
    expect_no_lens("unknown projection", .{target = AHEAD, projection = cast(CameraProjection) 2});
    for NOT_FINITE {
        expect_no_camera(tprint("position %", it), .{position = .{0, it, 0}, target = AHEAD});
        expect_no_camera(tprint("target %", it), .{target = .{it, 0, -1}});
        expect_no_camera(tprint("up %", it), .{target = AHEAD, up = .{0, 1, it}});
        expect_no_ray(tprint("pixel x %", it), FACING_ORIGIN, .{it, 50}, WIDE);
        expect_no_ray(tprint("pixel y %", it), FACING_ORIGIN, .{100, it}, WIDE);
    }
    for float32.[0, -1] {
        for size: Vector2.[.{it, 100}, .{200, it}] {
            expect_no_pixel(tprint("size %", size), FACING_ORIGIN, .{}, size);
            expect_no_ray(tprint("size %", size), FACING_ORIGIN, .{100, 50}, size);
        }
        for * Camera3D.[FACING_ORIGIN, SIDEWAYS] {
            matrix, ok := get_camera_projection_matrix(it, 0);
            expect_identity("no width", matrix, ok);
        }
    }

    pixel, ok := get_world_to_screen(AHEAD, .{target = AHEAD, fovy = 179.99998}, xx WIDE.x, xx WIDE.y);
    expect(ok && pixel.x == 100 && pixel.y == 50, "widest view gave %, %", pixel, ok);
    print("Rejected 3D cameras\n");
}

reference_vector :: (v: Vector3) -> Raylib.Vector3 {
    return .{v.x, v.y, v.z};
}

from_reference :: (v: Raylib.Vector3) -> Vector3 {
    return .{v.x, v.y, v.z};
}

by_columns :: (m: Raylib.Matrix) -> [16] float32 {
    return .[m.m0, m.m1, m.m2, m.m3, m.m4, m.m5, m.m6, m.m7, m.m8, m.m9, m.m10, m.m11, m.m12, m.m13, m.m14, m.m15];
}

check_raylib_2d :: () {
    compared: s64;
    for target: Vector2.[.{0, 0}, .{18, 4}, .{-90, 70}] for zoom: float32.[0.25, 1, 3.5]
    for degrees: float32.[0, 30, 90, -135, 200] for offset: Vector2.[.{0, 0}, .{40, -25}] {
        camera := from_middle(.{target = target, zoom = zoom, rotation = degrees, offset = offset});
        reference := Raylib.Camera2D.{offset = .{VIEWPORT.x / 2 + offset.x, VIEWPORT.y / 2 + offset.y},
                                      target = .{target.x, target.y}, rotation = degrees, zoom = zoom};
        matrix, ok := get_camera_matrix_2d(camera);
        expect(ok, "matrix of % failed", camera);
        expect_near(tprint("GetCameraMatrix2D for %", camera), matrix, by_columns(Raylib.GetCameraMatrix2D(reference)), 0.0005);
        for point: Vector2.[.{0, 0}, .{100, -30}, .{-77, 61}, .{520, 320}] {
            on_screen := Raylib.GetWorldToScreen2D(.{point.x, point.y}, reference);
            in_world := Raylib.GetScreenToWorld2D(.{point.x, point.y}, reference);
            screen := get_world_to_screen_2d(point, camera);
            world := get_screen_to_world_2d(point, camera);
            expect_near(tprint("GetWorldToScreen2D for %", camera), screen, .{on_screen.x, on_screen.y}, 0.0005);
            expect_near(tprint("GetScreenToWorld2D for %", camera), world, .{in_world.x, in_world.y}, 0.0005);
            compared += 1;
        }
    }
    print("raylib 2D, % points\n", compared);
}

Clip_Planes :: struct {
    near, far: float64;
    ray_tolerance: float32;
}

check_raylib_3d :: () {
    compared: s64;
    for planes: Clip_Planes.[.{0.05, 4000, 0.0002}, .{1, 100, 0.00001}] {
        Raylib.rlSetClipPlanes(planes.near, planes.far);
        set_clip_planes(planes.near, planes.far);
        for eye: Vector3.[.{0, 0, 5}, .{4, 2, 1}, .{-30, 12, 45}] for target: Vector3.[.{1, 2, -3}, .{60, -10, 20}]
        for up: Vector3.[.{0, 1, 0}, .{0, 0, 1}, .{1, 2, 0.5}] for fovy: float32.[20, 60, 130]
        for projection: CameraProjection.[.PERSPECTIVE, .ORTHOGRAPHIC] for size: Vector2.[.{520, 320}, .{300, 700}] {
            camera := Camera3D.{eye, target, up, fovy, projection};
            reference := Raylib.Camera3D.{position = reference_vector(eye), target = reference_vector(target),
                                          up = reference_vector(up), fovy = fovy, projection = cast(s32) projection};
            matrix, ok := get_camera_matrix(camera);
            expect(ok, "matrix of % failed", camera);
            expect_near(tprint("GetCameraMatrix for %", camera), matrix, by_columns(Raylib.GetCameraMatrix(reference)), 0.00002);
            if planes.near == RAYLIB_PROJECTION_NEAR {
                matrix, ok = get_camera_projection_matrix(*camera, size.x / size.y);
                expect(ok, "projection of % failed", camera);
                expect_near(tprint("GetCameraProjectionMatrix for %", camera), matrix,
                    by_columns(GetCameraProjectionMatrix(*reference, size.x / size.y)), 0.00002);
            }

            width, height := cast(s32) size.x, cast(s32) size.y;
            for share: Vector2.[.{0, 0}, .{0.5, 0.5}, .{1, 1}, .{0.25, 0.8}, .{1.5, -0.5}] {
                pixel := share * size;
                ray, ray_ok := get_screen_to_world_ray(pixel, camera, width, height);
                expect(ray_ok, "ray of % failed", camera);
                expected_ray := Raylib.GetScreenToWorldRayEx(.{pixel.x, pixel.y}, reference, width, height);
                name := tprint("GetScreenToWorldRayEx for %", camera);
                expect_near(name, ray.direction, from_reference(expected_ray.direction), planes.ray_tolerance);
                expect_near(name, ray.position, from_reference(expected_ray.position), 0.0005);

                for distance: float32.[10, -10] {
                    point := ray.position + ray.direction * distance;
                    expected_pixel := Raylib.GetWorldToScreenEx(reference_vector(point), reference, width, height);
                    actual, in_front := get_world_to_screen(point, camera, width, height);
                    expect(in_front == (distance > 0), "% in front of %: %", point, camera, in_front);
                    expect_near(tprint("GetWorldToScreenEx for %", camera), actual, .{expected_pixel.x, expected_pixel.y}, 0.005);
                    compared += 1;
                }
            }
        }
    }
    set_clip_planes(0.05, 4000);
    print("raylib 3D, % points\n", compared);
}

RAYLIB_PROJECTION_NEAR :: 0.05;
GetCameraProjectionMatrix :: (camera: *Raylib.Camera3D, aspect: float32) -> Raylib.Matrix #c_call #foreign raylib;
raylib :: #library,system "raylib";

main :: () {
    check_view_2d();
    check_rejected_2d();
    check_projection();
    check_rays();
    check_view_matrix();
    check_projection_matrix();
    check_clip_planes();
    check_rejected_3d();
    check_raylib_2d();
    check_raylib_3d();
    print("PASS camera math\n");
}
