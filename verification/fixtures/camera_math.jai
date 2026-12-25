#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

QUARTER_TURN : float32 : 1.5707963;
THREE_FOUR_FIVE : float32 : 0.6435011;
ROOT_HALF : float32 : 0.70710677;
HUGE : float32 : 3.0e38;
NOT_FINITE :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];

VIEWPORT :: Vec2.{520, 320};
WIDE :: Vec2.{200, 100};
FACING_ORIGIN :: Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}, fov_y = QUARTER_TURN, near = 1, far = 8};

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

expect_near :: (name: string, actual: Vec2, expected: Vec2, tolerance: float32 = 0.0001) {
    expect_near(name, float32.[actual.x, actual.y], float32.[expected.x, expected.y], tolerance);
}

expect_near :: (name: string, actual: Vec3, expected: Vec3, tolerance: float32 = 0.000001) {
    expect_near(name, float32.[actual.x, actual.y, actual.z], float32.[expected.x, expected.y, expected.z], tolerance);
}

expect_near :: (name: string, actual: Matrix, expected: [16] float32, tolerance: float32 = 0.0001) {
    expect_near(name, (cast(*[16] float32) *actual).*, expected, tolerance);
}

expect_identity :: (name: string, matrix: Matrix, ok: bool) {
    entries := (cast(*[16] float32) *matrix).*;
    expect(!ok, "%: accepted", name);
    for entries expect(it == ifx it_index % 5 == 0 then cast(float32) 1 else 0, "%: failure gave %", name, matrix);
}

expect_mapping :: (name: string, camera: Camera2, world: Vec2, screen: Vec2, size: Vec2 = VIEWPORT) {
    projected, ok := world_to_screen(camera, world, size);
    expect(ok, "%: world_to_screen failed", name);
    expect_near(name, projected, screen);
    restored: Vec2;
    restored, ok = screen_to_world(camera, screen, size);
    expect(ok, "%: screen_to_world failed", name);
    expect_near(name, restored, world);
    matrix: Matrix;
    matrix, ok = camera_matrix(camera, size);
    expect(ok, "%: camera_matrix failed", name);
    expect_near(name, apply(matrix, world), screen);
}

check_view_2d :: () {
    expect_mapping("center and zoom", .{center = .{18, 4}, zoom = 2}, .{0, 0}, .{224, 152});
    expect_mapping("offset", .{offset = .{10, -20}}, .{3, 4}, .{273, 144});
    expect_mapping("quarter turn of +X", .{rotation = QUARTER_TURN}, .{30, 0}, .{260, 190});
    expect_mapping("quarter turn of +Y", .{rotation = QUARTER_TURN}, .{0, 30}, .{230, 160});
    expect_mapping("quarter turn back", .{rotation = -QUARTER_TURN}, .{30, 0}, .{260, 130});
    expect_near("same turn as Transform2", transform_point(rotation(QUARTER_TURN), .{30, 0}), .{0, 30});

    all := Camera2.{center = .{18, 4}, zoom = 2, rotation = QUARTER_TURN, offset = .{10, -20}};
    expect_mapping("all four fields", all, .{0, 0}, .{278, 104});
    expect_mapping("all four fields", all, .{28, 9}, .{260, 160});
    expect_mapping("center stays on the offset", all, .{18, 4}, .{270, 140});
    expect_mapping("after a resize", all, .{0, 0}, .{338, 124}, .{640, 360});
    expect_mapping("after a resize", all, .{28, 9}, .{320, 180}, .{640, 360});

    slanted := Camera2.{center = .{1, 2}, zoom = 5, rotation = THREE_FOUR_FIVE, offset = .{-7, 3}};
    expect_mapping("3-4-5 turn of +X", slanted, .{11, 2}, .{83, 63}, .{100, 60});
    expect_mapping("3-4-5 turn of +Y", slanted, .{1, 12}, .{13, 73}, .{100, 60});

    matrix, ok := camera_matrix(all, VIEWPORT);
    expect(ok, "2D matrix failed");
    expect_near("2D matrix", matrix, .[0, 2, 0, 0, -2, 0, 0, 0, 0, 0, 1, 0, 278, 104, 0, 1]);

    far := Camera2.{center = .{1.0e24, -1.0e24}, zoom = 2, rotation = 0.5, offset = .{10, -20}};
    screen, projected := world_to_screen(far, far.center, VIEWPORT);
    expect(projected && screen.x == 270 && screen.y == 140, "far center maps to %", screen);

    for center: Vec2.[.{1.0e18, 0}, .{0, -1.0e18}] {
        view := Camera2.{center = center, zoom = 2, rotation = THREE_FOUR_FIVE};
        beside := Vec2.{ifx center.x then center.x else 100, ifx center.y then center.y else 100};
        expected := ifx center.x then Vec2.{140, 320} else .{420, 280};
        pixel, found := world_to_screen(view, beside, VIEWPORT);
        expect(found, "beside a far center: world_to_screen failed");
        expect_near("beside a far center", pixel, expected);
        world, restored := screen_to_world(view, expected, VIEWPORT);
        expect(restored, "beside a far center: screen_to_world failed");
        expect_near("back beside a far center", world, beside);
    }
    print("2D camera\n");
}

expect_no_view :: (name: string, camera: Camera2, size: Vec2 = VIEWPORT) {
    point, ok := world_to_screen(camera, .{10, 20}, size);
    expect(!ok && point.x == 0 && point.y == 0, "%: world_to_screen gave %, %", name, point, ok);
    point, ok = screen_to_world(camera, .{10, 20}, size);
    expect(!ok && point.x == 0 && point.y == 0, "%: screen_to_world gave %, %", name, point, ok);
    matrix: Matrix;
    matrix, ok = camera_matrix(camera, size);
    expect_identity(name, matrix, ok);
}

check_rejected_2d :: () {
    for float32.[0, -1] {
        expect_no_view(tprint("zoom %", it), .{zoom = it});
        expect_no_view(tprint("width %", it), .{}, .{it, 320});
        expect_no_view(tprint("height %", it), .{}, .{520, it});
    }
    for NOT_FINITE {
        expect_no_view(tprint("zoom %", it), .{zoom = it});
        expect_no_view(tprint("rotation %", it), .{rotation = it});
        expect_no_view(tprint("offset x %", it), .{offset = .{it, 0}});
        expect_no_view(tprint("offset y %", it), .{offset = .{0, it}});
        expect_no_view(tprint("center %", it), .{center = .{0, it}});
        expect_no_view(tprint("width %", it), .{}, .{it, 320});
        expect_no_view(tprint("height %", it), .{}, .{520, it});
    }

    distant := Camera2.{center = .{HUGE, 0}, zoom = 2};
    matrix, ok := camera_matrix(distant, VIEWPORT);
    expect_identity("matrix offset overflow", matrix, ok);
    screen, projected := world_to_screen(distant, distant.center, VIEWPORT);
    expect(projected && screen.x == 260 && screen.y == 160, "center of a distant view maps to %", screen);
    print("Rejected 2D cameras\n");
}

expect_pixel :: (name: string, camera: Camera3, world: Vec3, pixel: Vec2, size: Vec2 = WIDE, tolerance: float32 = 0.0001) {
    actual, ok := project_to_screen(camera, world, size);
    expect(ok, "%: project_to_screen failed for %", name, world);
    expect_near(name, actual, pixel, tolerance);
}

expect_hidden :: (name: string, camera: Camera3, world: Vec3, size: Vec2 = WIDE) {
    pixel, ok := project_to_screen(camera, world, size);
    expect(!ok && pixel.x == 0 && pixel.y == 0, "%: project_to_screen gave %, %", name, pixel, ok);
}

check_projection :: () {
    expect_pixel("target", FACING_ORIGIN, .{0, 0, 0}, .{100, 50});
    expect_pixel("+X goes right", FACING_ORIGIN, .{1, 0, 0}, .{110, 50});
    expect_pixel("+Y goes up", FACING_ORIGIN, .{0, 1, 0}, .{100, 40});
    expect_pixel("twice as deep", FACING_ORIGIN, .{10, 0, -5}, .{150, 50});
    expect_pixel("tall viewport", FACING_ORIGIN, .{1, 1, 0}, .{70, 80}, .{100, 200});
    expect_pixel("outside the viewport", FACING_ORIGIN, .{60, 0, 0}, .{700, 50});
    expect_pixel("nearer than near", FACING_ORIGIN, .{0.25, 0, 4.5}, .{125, 50});
    expect_pixel("past far", FACING_ORIGIN, .{0, 20, -95}, .{100, 40});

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
    distant = .{position = .{1000001, 0, 0}, target = .{1000004, 0, -4}, fov_y = QUARTER_TURN};
    expect_pixel("far from the origin at an angle", distant, .{1000008, 0, -1}, .{150, 50});

    rendered := Camera3.{position = .{4, 2, 1}, target = .{0, 2, 1}, fov_y = QUARTER_TURN, near = 1, far = 8};
    expect_pixel("rendered orange triangle", rendered, .{2, 1.5, 1.5}, .{224, 160}, .{512, 256});
    expect_pixel("rendered orange triangle", rendered, .{2, 2.5, 1}, .{256, 96}, .{512, 256});
    expect_pixel("rendered blue triangle", rendered, .{0, 0, -1}, .{320, 192}, .{512, 256});
    expect_pixel("rendered teal base", rendered, .{2, 1.25, 3.75}, .{80, 176}, .{512, 256});
    expect_pixel("rendered teal base after a resize", rendered, .{2, 1.25, 3.75}, .{24, 264}, .{576, 384});

    expect_hidden("behind", FACING_ORIGIN, .{0, 0, 6});
    expect_hidden("behind and to the side", FACING_ORIGIN, .{3, 2, 5.001});
    expect_hidden("on the camera plane", FACING_ORIGIN, .{3, 2, 5});
    expect_hidden("at the camera", FACING_ORIGIN, .{0, 0, 5});
    for NOT_FINITE for axis: 0..2 {
        point: [3] float32;
        point[axis] = it;
        expect_hidden(tprint("point %", point), FACING_ORIGIN, .{point[0], point[1], point[2]});
    }
    expect_hidden("pixel overflow", FACING_ORIGIN, .{HUGE, 0, 4});
    print("Projection\n");
}

expect_ray :: (name: string, camera: Camera3, pixel: Vec2, direction: Vec3, size: Vec2 = WIDE) {
    ray, ok := screen_to_ray(camera, pixel, size);
    expect(ok, "%: screen_to_ray failed", name);
    expect_near(name, ray.direction, direction);
    expect(ray.position.x == camera.position.x && ray.position.y == camera.position.y &&
        ray.position.z == camera.position.z, "%: ray starts at %", name, ray.position);
}

check_rays :: () {
    ROOT_FIFTH    : float32 : 0.4472136;
    ROOT_SIXTH    : float32 : 0.4082483;
    ROOT_TENTH    : float32 : 0.3162278;
    HALF_ROOT_3   : float32 : 0.8660254;
    expect_ray("middle", FACING_ORIGIN, .{100, 50}, .{0, 0, -1});
    expect_ray("top left", FACING_ORIGIN, .{0, 0}, Vec3.{-2, 1, -1} * ROOT_SIXTH);
    expect_ray("top right", FACING_ORIGIN, .{200, 0}, Vec3.{2, 1, -1} * ROOT_SIXTH);
    expect_ray("bottom left", FACING_ORIGIN, .{0, 100}, Vec3.{-2, -1, -1} * ROOT_SIXTH);
    expect_ray("bottom right", FACING_ORIGIN, .{200, 100}, Vec3.{2, -1, -1} * ROOT_SIXTH);
    expect_ray("right edge", FACING_ORIGIN, .{200, 50}, Vec3.{2, 0, -1} * ROOT_FIFTH);
    expect_ray("top edge", FACING_ORIGIN, .{100, 0}, Vec3.{0, 1, -1} * ROOT_HALF);
    expect_ray("past the right edge", FACING_ORIGIN, .{250, 50}, Vec3.{3, 0, -1} * ROOT_TENTH);
    expect_ray("tall right edge", FACING_ORIGIN, .{100, 100}, Vec3.{1, 0, -2} * ROOT_FIFTH, .{100, 200});
    expect_ray("60 degree top edge", .{}, .{260, 0}, .{0, 0.5, -HALF_ROOT_3}, VIEWPORT);

    slanted := Camera3.{position = .{1, 2, 3}, target = .{4, 6, 15}};
    expect_ray("middle points at the target", slanted, .{260, 160}, Vec3.{3, 4, 12} / 13, VIEWPORT);

    for camera: Camera3.[FACING_ORIGIN, slanted, .{position = .{-6, 1, 2}, target = .{3, -2, 4}, up = .{0, 0.2, 1}}] {
        for pixel: Vec2.[.{0, 0}, .{260, 160}, .{519.5, 0.5}, .{12, 300}, .{-80, 400}] {
            ray, ok := screen_to_ray(camera, pixel, VIEWPORT);
            expect(ok, "ray through % failed", pixel);
            for distance: float32.[2, 30, 900] {
                expect_pixel("point on a ray", camera, ray.position + ray.direction * distance, pixel, VIEWPORT, 0.002);
            }
        }
    }
    print("Rays\n");
}

expect_near_view :: (name: string, camera: Camera3, expected: [16] float32) {
    matrix, ok := camera_matrix(camera);
    expect(ok, "%: camera_matrix failed", name);
    expect_near(name, matrix, expected, 0.000002);
}

check_view_matrix :: () {
    expect_near_view("facing the origin", FACING_ORIGIN, .[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, -5, 1]);
    side := Camera3.{position = .{4, 2, 1}, target = .{0, 2, 1}};
    expect_near_view("facing -X", side, .[0, 0, 1, 0, 0, 1, 0, 0, -1, 0, 0, 0, 1, -2, -4, 1]);
    above := Camera3.{position = .{0, -5, 0}, target = .{0, 0, 0}, up = .{0, 1, 2}};
    expect_near_view("facing +Y", above, .[1, 0, 0, 0, 0, 0, -1, 0, 0, 1, 0, 0, 0, 0, -5, 1]);

    distant := Camera3.{position = .{HUGE, HUGE, HUGE}, target = .{0, 0, 0}};
    matrix, ok := camera_matrix(distant);
    expect_identity("view offset overflow", matrix, ok);
    print("View matrix\n");
}

expect_no_camera :: (name: string, camera: Camera3) {
    matrix, ok := camera_matrix(camera);
    expect_identity(name, matrix, ok);
    expect_hidden(name, camera, .{0.5, 0.25, -3});
    expect_no_ray(name, camera, .{100, 50}, WIDE);
}

expect_no_ray :: (name: string, camera: Camera3, pixel: Vec2, size: Vec2) {
    ray, ok := screen_to_ray(camera, pixel, size);
    expect(!ok, "%: screen_to_ray accepted", name);
    expect(ray.position.x == 0 && ray.position.y == 0 && ray.position.z == 0 &&
        ray.direction.x == 0 && ray.direction.y == 0 && ray.direction.z == -1, "%: failure gave %", name, ray);
}

check_rejected_3d :: () {
    expect_no_camera("target at the camera", .{target = .{}});
    expect_no_camera("up along the view", .{up = .{0, 0, 1}});
    expect_no_camera("up against the view", .{up = .{0, 0, -4}});
    expect_no_camera("zero up", .{up = .{}});
    expect_no_camera("equal distances", .{near = 2, far = 2});
    expect_no_camera("reversed distances", .{near = 2, far = 1});
    for float32.[0, -1] {
        expect_no_camera(tprint("near %", it), .{near = it});
        expect_no_camera(tprint("field of view %", it), .{fov_y = it});
    }
    expect_no_camera("half turn field of view", .{fov_y = PI});
    for NOT_FINITE {
        expect_no_camera(tprint("position %", it), .{position = .{0, it, 0}});
        expect_no_camera(tprint("target %", it), .{target = .{it, 0, -1}});
        expect_no_camera(tprint("up %", it), .{up = .{0, 1, it}});
        expect_no_camera(tprint("field of view %", it), .{fov_y = it});
        expect_no_camera(tprint("near %", it), .{near = it});
        expect_no_camera(tprint("far %", it), .{far = it});
        expect_no_ray(tprint("pixel x %", it), FACING_ORIGIN, .{it, 50}, WIDE);
        expect_no_ray(tprint("pixel y %", it), FACING_ORIGIN, .{100, it}, WIDE);
    }
    for float32.[0, -1, FLOAT32_NAN, FLOAT32_INFINITY] for size: Vec2.[.{it, 100}, .{200, it}] {
        expect_hidden(tprint("size %", size), FACING_ORIGIN, .{}, size);
        expect_no_ray(tprint("size %", size), FACING_ORIGIN, .{100, 50}, size);
    }

    widest := Camera3.{fov_y = 3.1415925, near = 1.0e-30, far = 1.1e-30};
    pixel, ok := project_to_screen(widest, .{0, 0, -1}, WIDE);
    expect(ok && pixel.x == 100 && pixel.y == 50, "widest view gave %, %", pixel, ok);
    print("Rejected 3D cameras\n");
}

reference_vector :: (v: Vec3) -> Raylib.Vector3 {
    return .{v.x, v.y, v.z};
}

by_columns :: (m: Raylib.Matrix) -> [16] float32 {
    return .[m.m0, m.m1, m.m2, m.m3, m.m4, m.m5, m.m6, m.m7, m.m8, m.m9, m.m10, m.m11, m.m12, m.m13, m.m14, m.m15];
}

check_raylib_2d :: () {
    compared: s64;
    for center: Vec2.[.{0, 0}, .{18, 4}, .{-90, 70}] for zoom: float32.[0.25, 1, 3.5]
    for degrees: float32.[0, 30, 90, -135, 200] for offset: Vec2.[.{0, 0}, .{40, -25}] {
        camera := Camera2.{center = center, zoom = zoom, rotation = degrees * PI / 180, offset = offset};
        reference := Raylib.Camera2D.{offset = .{VIEWPORT.x / 2 + offset.x, VIEWPORT.y / 2 + offset.y},
                                      target = .{center.x, center.y}, rotation = degrees, zoom = zoom};
        matrix, ok := camera_matrix(camera, VIEWPORT);
        expect(ok, "matrix of % failed", camera);
        expect_near(tprint("GetCameraMatrix2D for %", camera), matrix, by_columns(Raylib.GetCameraMatrix2D(reference)), 0.0005);
        for point: Vec2.[.{0, 0}, .{100, -30}, .{-77, 61}, .{520, 320}] {
            on_screen := Raylib.GetWorldToScreen2D(.{point.x, point.y}, reference);
            in_world := Raylib.GetScreenToWorld2D(.{point.x, point.y}, reference);
            screen, projected := world_to_screen(camera, point, VIEWPORT);
            world, restored := screen_to_world(camera, point, VIEWPORT);
            expect(projected && restored, "conversion of % failed for %", point, camera);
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
        for eye: Vec3.[.{0, 0, 5}, .{4, 2, 1}, .{-30, 12, 45}] for target: Vec3.[.{1, 2, -3}, .{60, -10, 20}]
        for up: Vec3.[.{0, 1, 0}, .{0, 0, 1}, .{1, 2, 0.5}] for degrees: float32.[20, 60, 130]
        for size: Vec2.[.{520, 320}, .{300, 700}] {
            camera := Camera3.{position = eye, target = target, up = up, fov_y = degrees * PI / 180};
            reference := Raylib.Camera3D.{position = reference_vector(eye), target = reference_vector(target),
                                          up = reference_vector(up), fovy = degrees, projection = Raylib.CAMERA_PERSPECTIVE};
            matrix, ok := camera_matrix(camera);
            expect(ok, "matrix of % failed", camera);
            expect_near(tprint("GetCameraMatrix for %", camera), matrix, by_columns(Raylib.GetCameraMatrix(reference)), 0.00002);

            width, height := cast(s32) size.x, cast(s32) size.y;
            for share: Vec2.[.{0, 0}, .{0.5, 0.5}, .{1, 1}, .{0.25, 0.8}, .{1.5, -0.5}] {
                pixel := share * size;
                ray, ray_ok := screen_to_ray(camera, pixel, size);
                expect(ray_ok, "ray of % failed", camera);
                expected_ray := Raylib.GetScreenToWorldRayEx(.{pixel.x, pixel.y}, reference, width, height);
                expect_near(tprint("GetScreenToWorldRayEx for %", camera), ray.direction,
                    .{expected_ray.direction.x, expected_ray.direction.y, expected_ray.direction.z}, planes.ray_tolerance);

                point := ray.position + ray.direction * 10;
                expected_pixel := Raylib.GetWorldToScreenEx(reference_vector(point), reference, width, height);
                expect_pixel(tprint("GetWorldToScreenEx for %", camera), camera, point,
                    .{expected_pixel.x, expected_pixel.y}, size, 0.005);
                compared += 1;
            }
        }
    }
    print("raylib 3D, % points\n", compared);
}

main :: () {
    check_view_2d();
    check_rejected_2d();
    check_projection();
    check_rays();
    check_view_matrix();
    check_rejected_3d();
    check_raylib_2d();
    check_raylib_3d();
    print("PASS camera math\n");
}
