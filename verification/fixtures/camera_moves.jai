#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

QUARTER_TURN : float32 : 1.5707963;
THREE_FOUR_FIVE : float32 : 0.6435011;
HUGE : float32 : 3.0e38;
FACING_ORIGIN :: Camera3D.{position = .{0, 0, 5}, target = .{0, 0, 0}};
UNEVEN :: Camera3D.{position = .{0.1, 1000, 7}, target = .{3.3, 0.1, -2}, up = .{0.3, 0.9, 0.1}};

expect :: (condition: bool, format: string, args: .. Any) {
    if condition return;
    print("FAIL ");
    print(format, ..args);
    print("\n");
    exit(1);
}

near :: (a: Vector3, b: Vector3, tolerance: float32) -> bool {
    return abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance && abs(a.z - b.z) <= tolerance;
}

expect_pose :: (name: string, camera: Camera3D, position: Vector3, target: Vector3, up: Vector3 = .{0, 1, 0}, tolerance: float32 = 0.000002) {
    expect(near(camera.position, position, tolerance), "%: position %, expected %", name, camera.position, position);
    expect(near(camera.target, target, tolerance), "%: target %, expected %", name, camera.target, target);
    expect(near(camera.up, up, tolerance), "%: up %, expected %", name, camera.up, up);
}

expect_untouched :: (name: string, after: Camera3D, before: Camera3D) {
    same := memcmp(*after, *before, size_of(Camera3D)) == 0;
    expect(same, "%: % became %", name, before, after);
}

check_each_argument :: () {
    camera := FACING_ORIGIN;
    move_camera(*camera, forward = 1);
    expect_pose("forward", camera, .{0, 0, 4}, .{0, 0, -1});
    camera = FACING_ORIGIN;
    move_camera(*camera, forward = -2);
    expect_pose("backward", camera, .{0, 0, 7}, .{0, 0, 2});
    camera = FACING_ORIGIN;
    move_camera(*camera, right = 3);
    expect_pose("right", camera, .{3, 0, 5}, .{3, 0, 0});
    camera = FACING_ORIGIN;
    move_camera(*camera, right = -3);
    expect_pose("left", camera, .{-3, 0, 5}, .{-3, 0, 0});
    camera = FACING_ORIGIN;
    move_camera(*camera, up = 2);
    expect_pose("up", camera, .{0, 2, 5}, .{0, 2, 0});
    camera = FACING_ORIGIN;
    move_camera(*camera, yaw = THREE_FOUR_FIVE);
    expect_pose("yaw turns right", camera, .{0, 0, 5}, .{3, 0, 1});
    camera = FACING_ORIGIN;
    move_camera(*camera, pitch = THREE_FOUR_FIVE);
    expect_pose("pitch looks down", camera, .{0, 0, 5}, .{0, -3, 1});
    camera = FACING_ORIGIN;
    move_camera(*camera, roll = THREE_FOUR_FIVE);
    expect_pose("roll leans right", camera, .{0, 0, 5}, .{0, 0, 0}, .{0.6, 0.8, 0});
    camera = FACING_ORIGIN;
    move_camera(*camera, zoom = 2);
    expect_pose("zoom moves away", camera, .{0, 0, 7}, .{0, 0, 0});
    camera = FACING_ORIGIN;
    move_camera(*camera, zoom = -2);
    expect_pose("zoom moves closer", camera, .{0, 0, 3}, .{0, 0, 0});
    for float32.[-5, -9] {
        camera = FACING_ORIGIN;
        move_camera(*camera, zoom = it);
        expect_pose("zoom past the target", camera, .{0, 0, 0.001}, .{0, 0, 0});
    }
    print("Arguments\n");
}

check_pitch_limits :: () {
    BESIDE_STRAIGHT : float32 : 4.995;
    camera := FACING_ORIGIN;
    for 1..3 {
        move_camera(*camera, pitch = -3);
        expect_pose("highest pitch", camera, .{0, 0, 5}, .{0, 4.9999975, BESIDE_STRAIGHT}, tolerance = 0.00001);
    }
    for 1..3 {
        move_camera(*camera, pitch = 4);
        expect_pose("lowest pitch", camera, .{0, 0, 5}, .{0, -4.9999975, BESIDE_STRAIGHT}, tolerance = 0.00001);
    }

    steep := Camera3D.{position = .{0, 0, 0}, target = .{0, 1, -0.0005}};
    move_camera(*steep);
    expect_pose("too steep a start", steep, .{0, 0, 0}, .{0, 0.9999995, -0.001}, tolerance = 0.0000002);
    print("Pitch limits\n");
}

check_ground :: () {
    camera := Camera3D.{position = .{0, 3, 4}, target = .{0, 0, 0}};
    move_camera(*camera, forward = 1);
    expect_pose("Y-up", camera, .{0, 3, 3}, .{0, 0, -1});

    Z_UP :: Vector3.{0, 0, 1};
    camera = .{position = .{0, 0, 4}, target = .{0, 3, 0}, up = Z_UP};
    move_camera(*camera, forward = 1, right = 2);
    expect_pose("Z-up", camera, .{2, 1, 4}, .{2, 4, 0}, Z_UP);

    X_UP :: Vector3.{1, 0, 0};
    camera = .{position = .{3, 0, 0}, target = .{0, 0, -4}, up = X_UP};
    move_camera(*camera, forward = 1, right = 2);
    expect_pose("X-up", camera, .{3, -2, -1}, .{0, -2, -5}, X_UP);

    SHORT_Z_UP :: Vector3.{0, 0, 0.5};
    camera = .{position = .{0, 0, 4}, target = .{0, 3, 0}, up = SHORT_Z_UP};
    move_camera(*camera, forward = 1, up = 2);
    expect_pose("short up", camera, .{0, 1, 6}, .{0, 4, 2}, SHORT_Z_UP);

    LEANING :: Vector3.{0.6, 0.8, 0};
    camera = .{position = .{0, 0, 5}, target = .{0, 0, 0}, up = LEANING};
    move_camera(*camera, right = 1);
    expect_pose("right stays level", camera, .{1, 0, 5}, .{1, 0, 0}, LEANING);
    move_camera(*camera, up = 5);
    expect_pose("up follows the camera", camera, .{4, 4, 5}, .{4, 4, 0}, LEANING);

    BETWEEN_Y_AND_Z :: Vector3.{0, 1, 1};
    camera = .{position = .{0, 0, 5}, target = .{0, 0, 0}, up = BETWEEN_Y_AND_Z};
    move_camera(*camera, forward = 1);
    expect_pose("no ground direction ahead", camera, .{0, 0, 5}, .{0, 0, 0}, BETWEEN_Y_AND_Z);
    print("Ground movement\n");
}

check_order :: () {
    camera := FACING_ORIGIN;
    move_camera(*camera, forward = 2, right = 3, up = 1, yaw = QUARTER_TURN, zoom = 5);
    expect_pose("turn, move, zoom", camera, .{-3, 1, 8}, .{7, 1, 8});

    camera = FACING_ORIGIN;
    move_camera(*camera, forward = 2, right = 3, up = 1, roll = QUARTER_TURN);
    expect_pose("roll before moving", camera, .{1, -3, 3}, .{1, -3, -2}, .{1, 0, 0});

    camera = FACING_ORIGIN;
    move_camera(*camera, pitch = THREE_FOUR_FIVE, roll = QUARTER_TURN);
    expect_pose("pitch before roll", camera, .{0, 0, 5}, .{0, -3, 1}, .{0.8, 0.36, 0.48});
    print("Order of steps\n");
}

expect_refused :: (name: string, before: Camera3D) {
    camera := before;
    move_camera(*camera, 1, 2, 3, 0.1, 0.2, 0.3, 4);
    expect_untouched(name, camera, before);
}

check_unusable :: () {
    camera := UNEVEN;
    move_camera(*camera);
    expect_untouched("no movement", camera, UNEVEN);

    for float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        for argument: 0..6 {
            amounts: [7] float32;
            amounts[argument] = it;
            camera = UNEVEN;
            move_camera(*camera, amounts[0], amounts[1], amounts[2], amounts[3], amounts[4], amounts[5], amounts[6]);
            expect_untouched(tprint("amounts %", amounts), camera, UNEVEN);
        }
        expect_refused(tprint("position %", it), .{position = .{0, it, 0}});
        expect_refused(tprint("target %", it), .{target = .{it, 0, -1}});
        expect_refused(tprint("up %", it), .{up = .{0, 1, it}});
    }

    expect_refused("target at the camera", .{target = .{}});
    expect_refused("zero up", .{up = .{}});
    expect_refused("up along the view", .{up = .{0, 0, -2}});
    expect_refused("up against the view", .{up = .{0, 0, 2}});
    expect_refused("slanted up along the view", .{target = .{0.1, 0.2, 0.3}, up = .{0.1, 0.2, 0.3}});

    edge := Camera3D.{position = .{HUGE, 0, 5}, target = .{HUGE, 0, 0}};
    camera = edge;
    move_camera(*camera, right = HUGE);
    expect_untouched("position overflow", camera, edge);

    distant := Camera3D.{position = .{0, 0, 1000005}, target = .{0, 0, 1000000}};
    camera = distant;
    move_camera(*camera, zoom = -9);
    expect_untouched("zoom that would land on the target", camera, distant);
    move_camera(*camera, zoom = -4);
    expect_pose("zoom far from the origin", camera, .{0, 0, 1000001}, .{0, 0, 1000000});
    print("Unusable input\n");
}

vec3 :: (v: Raylib.Vector3) -> Vector3 {
    return .{v.x, v.y, v.z};
}

stops_at_pitch_limit :: (camera: Raylib.Camera3D, degrees: float32) -> bool {
    pitched := camera;
    Raylib.UpdateCameraPro(*pitched, .{}, .{0, degrees, 0}, 0);
    away_from_up := angle_between(vec3(pitched.up), vec3(pitched.target) - vec3(pitched.position));
    return away_from_up < 0.002 || away_from_up > PI - 0.002;
}

check_raylib :: () {
    compared, limited: s64;
    for eye: Vector3.[.{0, 0, 5}, .{4, 2, 1}, .{-3, 12, 7}] for target: Vector3.[.{1, 2, -3}, .{6, -1, 2}]
    for up: Vector3.[.{0, 1, 0}, .{0, 0, 1}, .{1, 0, 0}, .{0.6, 0.8, 0}, .{0, 0.6, -0.8}]
    for movement: Vector3.[.{}, .{1, -2, 0.5}, .{-3, 1, 2}] for degrees: Vector3.[.{}, .{30, 20, 10}, .{-100, -70, 200}, .{5, 170, -40}]
    for zoom: float32.[0, 3, -2, -50] {
        camera := Camera3D.{position = eye, target = target, up = up};
        reference := Raylib.Camera3D.{position = .{eye.x, eye.y, eye.z}, target = .{target.x, target.y, target.z},
                                      up = .{up.x, up.y, up.z}, fovy = 60, projection = Raylib.CAMERA_PERSPECTIVE};
        at_limit := stops_at_pitch_limit(reference, degrees.y);
        move_camera(*camera, movement.x, movement.y, movement.z,
            degrees.x * PI / 180, degrees.y * PI / 180, degrees.z * PI / 180, zoom);
        Raylib.UpdateCameraPro(*reference, .{movement.x, movement.y, movement.z}, .{degrees.x, degrees.y, degrees.z}, zoom);
        expect_pose(tprint("UpdateCameraPro from % % % by % % %", eye, target, up, movement, degrees, zoom),
            camera, vec3(reference.position), vec3(reference.target), vec3(reference.up),
            tolerance = ifx at_limit then cast(float32) 0.0005 else 0.00001);
        compared += 1;
        if at_limit limited += 1;
    }
    print("raylib, % moves, % at a pitch limit\n", compared, limited);
}

main :: () {
    check_each_argument();
    check_pitch_limits();
    check_ground();
    check_order();
    check_unusable();
    check_raylib();
    print("PASS camera moves\n");
}
