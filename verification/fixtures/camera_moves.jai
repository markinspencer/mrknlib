#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

THREE_FOUR_FIVE_DEGREES : float32 : 36.869896;
THREE_FOUR_FIVE : float32 : 0.6435011;
HUGE : float32 : 3.0e38;
NOT_FINITE :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];
STILL :: Vector3.{};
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

expect_near :: (name: string, actual: Vector3, expected: Vector3) {
    expect(near(actual, expected, 0.000001), "%: %, expected %", name, actual, expected);
}

expect_untouched :: (name: string, after: Camera3D, before: Camera3D) {
    same := memcmp(*after, *before, size_of(Camera3D)) == 0;
    expect(same, "%: % became %", name, before, after);
}

check_each_argument :: () {
    camera := FACING_ORIGIN;
    update_camera(*camera, .{1, 0, 0}, STILL, 0);
    expect_pose("forward", camera, .{0, 0, 4}, .{0, 0, -1});
    camera = FACING_ORIGIN;
    update_camera(*camera, .{-2, 0, 0}, STILL, 0);
    expect_pose("backward", camera, .{0, 0, 7}, .{0, 0, 2});
    camera = FACING_ORIGIN;
    update_camera(*camera, .{0, 3, 0}, STILL, 0);
    expect_pose("right", camera, .{3, 0, 5}, .{3, 0, 0});
    camera = FACING_ORIGIN;
    update_camera(*camera, .{0, -3, 0}, STILL, 0);
    expect_pose("left", camera, .{-3, 0, 5}, .{-3, 0, 0});
    camera = FACING_ORIGIN;
    update_camera(*camera, .{0, 0, 2}, STILL, 0);
    expect_pose("up", camera, .{0, 2, 5}, .{0, 2, 0});
    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, .{THREE_FOUR_FIVE_DEGREES, 0, 0}, 0);
    expect_pose("yaw turns right", camera, .{0, 0, 5}, .{3, 0, 1});
    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, .{0, THREE_FOUR_FIVE_DEGREES, 0}, 0);
    expect_pose("pitch looks down", camera, .{0, 0, 5}, .{0, -3, 1});
    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, .{0, 0, THREE_FOUR_FIVE_DEGREES}, 0);
    expect_pose("roll leans right", camera, .{0, 0, 5}, .{0, 0, 0}, .{0.6, 0.8, 0});
    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, STILL, 2);
    expect_pose("zoom moves away", camera, .{0, 0, 7}, .{0, 0, 0});
    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, STILL, -2);
    expect_pose("zoom moves closer", camera, .{0, 0, 3}, .{0, 0, 0});
    for float32.[-5, -9] {
        camera = FACING_ORIGIN;
        update_camera(*camera, STILL, STILL, it);
        expect_pose("zoom past the target", camera, .{0, 0, 0.001}, .{0, 0, 0});
    }
    print("Arguments\n");
}

check_pitch_limits :: () {
    BESIDE_STRAIGHT : float32 : 4.995;
    camera := FACING_ORIGIN;
    for 1..3 {
        update_camera(*camera, STILL, .{0, -170, 0}, 0);
        expect_pose("highest pitch", camera, .{0, 0, 5}, .{0, 4.9999975, BESIDE_STRAIGHT}, tolerance = 0.00001);
    }
    for 1..3 {
        update_camera(*camera, STILL, .{0, 230, 0}, 0);
        expect_pose("lowest pitch", camera, .{0, 0, 5}, .{0, -4.9999975, BESIDE_STRAIGHT}, tolerance = 0.00001);
    }

    steep := Camera3D.{position = .{0, 0, 0}, target = .{0, 1, -0.0005}};
    update_camera(*steep, STILL, STILL, 0);
    expect_pose("too steep a start", steep, .{0, 0, 0}, .{0, 0.9999995, -0.001}, tolerance = 0.0000002);
    print("Pitch limits\n");
}

check_ground :: () {
    camera := Camera3D.{position = .{0, 3, 4}, target = .{0, 0, 0}};
    update_camera(*camera, .{1, 0, 0}, STILL, 0);
    expect_pose("Y-up", camera, .{0, 3, 3}, .{0, 0, -1});

    Z_UP :: Vector3.{0, 0, 1};
    camera = .{position = .{0, 0, 4}, target = .{0, 3, 0}, up = Z_UP};
    update_camera(*camera, .{1, 2, 0}, STILL, 0);
    expect_pose("Z-up", camera, .{2, 1, 4}, .{2, 4, 0}, Z_UP);

    X_UP :: Vector3.{1, 0, 0};
    camera = .{position = .{3, 0, 0}, target = .{0, 0, -4}, up = X_UP};
    update_camera(*camera, .{1, 2, 0}, STILL, 0);
    expect_pose("X-up", camera, .{3, -2, -1}, .{0, -2, -5}, X_UP);

    SHORT_Z_UP :: Vector3.{0, 0, 0.5};
    camera = .{position = .{0, 0, 4}, target = .{0, 3, 0}, up = SHORT_Z_UP};
    update_camera(*camera, .{1, 0, 2}, STILL, 0);
    expect_pose("short up", camera, .{0, 1, 6}, .{0, 4, 2}, SHORT_Z_UP);

    LEANING :: Vector3.{0.6, 0.8, 0};
    camera = .{position = .{0, 0, 5}, target = .{0, 0, 0}, up = LEANING};
    update_camera(*camera, .{0, 1, 0}, STILL, 0);
    expect_pose("right stays level", camera, .{1, 0, 5}, .{1, 0, 0}, LEANING);
    update_camera(*camera, .{0, 0, 5}, STILL, 0);
    expect_pose("up follows the camera", camera, .{4, 4, 5}, .{4, 4, 0}, LEANING);

    BETWEEN_Y_AND_Z :: Vector3.{0, 1, 1};
    camera = .{position = .{0, 0, 5}, target = .{0, 0, 0}, up = BETWEEN_Y_AND_Z};
    update_camera(*camera, .{1, 0, 0}, STILL, 0);
    expect_pose("no ground direction ahead", camera, .{0, 0, 5}, .{0, 0, 0}, BETWEEN_Y_AND_Z);
    print("Ground movement\n");
}

check_order :: () {
    camera := FACING_ORIGIN;
    update_camera(*camera, .{2, 3, 1}, .{90, 0, 0}, 5);
    expect_pose("turn, move, zoom", camera, .{-3, 1, 8}, .{7, 1, 8});

    camera = FACING_ORIGIN;
    update_camera(*camera, .{2, 3, 1}, .{0, 0, 90}, 0);
    expect_pose("roll before moving", camera, .{1, -3, 3}, .{1, -3, -2}, .{1, 0, 0});

    camera = FACING_ORIGIN;
    update_camera(*camera, STILL, .{0, THREE_FOUR_FIVE_DEGREES, 90}, 0);
    expect_pose("pitch before roll", camera, .{0, 0, 5}, .{0, -3, 1}, .{0.8, 0.36, 0.48});
    print("Order of steps\n");
}

expect_refused :: (name: string, before: Camera3D) {
    camera := before;
    update_camera(*camera, .{1, 2, 3}, .{4, 5, 6}, 7);
    expect_untouched(name, camera, before);
    for step: ALL_STEPS {
        take(step, *camera, 0.5);
        expect_untouched(tprint("% of %", name, step), camera, before);
    }
}

check_unusable :: () {
    camera := UNEVEN;
    update_camera(*camera, STILL, STILL, 0);
    expect_untouched("no movement", camera, UNEVEN);

    for NOT_FINITE {
        for argument: 0..6 {
            amounts: [7] float32;
            amounts[argument] = it;
            camera = UNEVEN;
            update_camera(*camera, .{amounts[0], amounts[1], amounts[2]}, .{amounts[3], amounts[4], amounts[5]}, amounts[6]);
            expect_untouched(tprint("amounts %", amounts), camera, UNEVEN);
        }
        for step: ALL_STEPS {
            camera = UNEVEN;
            take(step, *camera, it);
            expect_untouched(tprint("% by %", step, it), camera, UNEVEN);
        }
        expect_refused(tprint("position %", it), .{position = .{0, it, 0}});
        expect_refused(tprint("target %", it), .{target = .{it, 0, -1}});
        expect_refused(tprint("up %", it), .{target = .{0, 0, -1}, up = .{0, 1, it}});
    }

    expect_refused("camera without values", .{});
    expect_refused("zero up", .{target = .{0, 0, -1}, up = .{}});
    expect_refused("up along the view", .{target = .{0, 0, -1}, up = .{0, 0, -2}});
    expect_refused("up against the view", .{target = .{0, 0, -1}, up = .{0, 0, 2}});
    expect_refused("slanted up along the view", .{target = .{0.1, 0.2, 0.3}, up = .{0.1, 0.2, 0.3}});

    edge := Camera3D.{position = .{HUGE, 0, 5}, target = .{HUGE, 0, 0}};
    camera = edge;
    update_camera(*camera, .{0, HUGE, 0}, STILL, 0);
    expect_untouched("position overflow", camera, edge);

    distant := Camera3D.{position = .{0, 0, 1000005}, target = .{0, 0, 1000000}};
    camera = distant;
    update_camera(*camera, STILL, STILL, -9);
    expect_untouched("zoom that would land on the target", camera, distant);
    update_camera(*camera, STILL, STILL, -4);
    expect_pose("zoom far from the origin", camera, .{0, 0, 1000001}, .{0, 0, 1000000});
    print("Unusable input\n");
}

Step :: enum {
    MOVE_FORWARD; MOVE_FORWARD_LEVEL;
    MOVE_RIGHT;   MOVE_RIGHT_LEVEL;
    MOVE_UP;      MOVE_TO_TARGET;
    YAW;          YAW_AROUND_TARGET;
    PITCH;        PITCH_AROUND_TARGET;
    PITCH_LOCKED; PITCH_WITH_UP;
    ROLL;
}
ALL_STEPS :: Step.[.MOVE_FORWARD, .MOVE_FORWARD_LEVEL, .MOVE_RIGHT, .MOVE_RIGHT_LEVEL, .MOVE_UP, .MOVE_TO_TARGET, .YAW,
                   .YAW_AROUND_TARGET, .PITCH, .PITCH_AROUND_TARGET, .PITCH_LOCKED, .PITCH_WITH_UP, .ROLL];

take :: (step: Step, camera: *Camera3D, amount: float32) {
    if #complete step == {
        case .MOVE_FORWARD;        camera_move_forward(camera, amount, false);
        case .MOVE_FORWARD_LEVEL;  camera_move_forward(camera, amount, true);
        case .MOVE_RIGHT;          camera_move_right(camera, amount, false);
        case .MOVE_RIGHT_LEVEL;    camera_move_right(camera, amount, true);
        case .MOVE_UP;             camera_move_up(camera, amount);
        case .MOVE_TO_TARGET;      camera_move_to_target(camera, amount);
        case .YAW;                 camera_yaw(camera, amount, false);
        case .YAW_AROUND_TARGET;   camera_yaw(camera, amount, true);
        case .PITCH;               camera_pitch(camera, amount, false, false, false);
        case .PITCH_AROUND_TARGET; camera_pitch(camera, amount, false, true, false);
        case .PITCH_LOCKED;        camera_pitch(camera, amount, true, false, false);
        case .PITCH_WITH_UP;       camera_pitch(camera, amount, false, false, true);
        case .ROLL;                camera_roll(camera, amount);
    }
}

expect_step :: (step: Step, before: Camera3D, amount: float32, position: Vector3, target: Vector3, up: Vector3 = .{0, 1, 0}) {
    camera := before;
    take(step, *camera, amount);
    expect_pose(tprint("% by %", step, amount), camera, position, target, up);
}

check_steps :: () {
    LOOKING_DOWN :: Camera3D.{position = .{0, 3, 4}};
    LEANING :: Camera3D.{position = .{0, 0, 5}, up = .{1.2, 1.6, 0}};
    camera := LOOKING_DOWN;
    expect_near("get_camera_forward", get_camera_forward(*camera), .{0, -0.6, -0.8});
    expect_near("get_camera_right", get_camera_right(*camera), .{1, 0, 0});
    camera = LEANING;
    expect_near("get_camera_up", get_camera_up(*camera), .{0.6, 0.8, 0});
    expect_near("get_camera_right", get_camera_right(*camera), .{0.8, -0.6, 0});

    expect_step(.MOVE_FORWARD, LOOKING_DOWN, 5, .{0, 0, 0}, .{0, -3, -4});
    expect_step(.MOVE_FORWARD_LEVEL, LOOKING_DOWN, 5, .{0, 3, -1}, .{0, 0, -5});
    expect_step(.MOVE_RIGHT, LEANING, 5, .{4, -3, 5}, .{4, -3, 0}, LEANING.up);
    expect_step(.MOVE_RIGHT_LEVEL, LEANING, 5, .{5, 0, 5}, .{5, 0, 0}, LEANING.up);
    expect_step(.MOVE_UP, LEANING, 5, .{3, 4, 5}, .{3, 4, 0}, LEANING.up);
    expect_step(.MOVE_TO_TARGET, LOOKING_DOWN, 5, .{0, 6, 8}, .{});
    expect_step(.MOVE_TO_TARGET, FACING_ORIGIN, -9, .{0, 0, 0.001}, .{});

    for * float32.[1, -1] {
        side := it.*;
        turn := side * THREE_FOUR_FIVE;
        expect_step(.YAW, FACING_ORIGIN, turn, .{0, 0, 5}, .{-3 * side, 0, 1});
        expect_step(.YAW_AROUND_TARGET, FACING_ORIGIN, turn, .{3 * side, 0, 4}, .{});
        expect_step(.PITCH, FACING_ORIGIN, turn, .{0, 0, 5}, .{0, 3 * side, 1});
        expect_step(.PITCH_LOCKED, FACING_ORIGIN, turn, .{0, 0, 5}, .{0, 3 * side, 1});
        expect_step(.PITCH_AROUND_TARGET, FACING_ORIGIN, turn, .{0, -3 * side, 4}, .{});
        expect_step(.PITCH_WITH_UP, FACING_ORIGIN, turn, .{0, 0, 5}, .{0, 3 * side, 1}, .{0, 0.8, 0.6 * side});
        expect_step(.ROLL, FACING_ORIGIN, turn, .{0, 0, 5}, .{}, .{0.6 * side, 0.8, 0});
    }
    PAST_STRAIGHT_UP :: PI / 2 + THREE_FOUR_FIVE;
    expect_step(.PITCH, FACING_ORIGIN, PAST_STRAIGHT_UP, .{0, 0, 5}, .{0, 4, 8});
    expect_step(.PITCH_LOCKED, FACING_ORIGIN, PAST_STRAIGHT_UP, .{0, 0, 5}, .{0, 4.9999976, 4.995});
    print("Steps\n");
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
        update_camera(*camera, movement, degrees, zoom);
        Raylib.UpdateCameraPro(*reference, .{movement.x, movement.y, movement.z}, .{degrees.x, degrees.y, degrees.z}, zoom);
        expect_pose(tprint("UpdateCameraPro from % % % by % % %", eye, target, up, movement, degrees, zoom),
            camera, vec3(reference.position), vec3(reference.target), vec3(reference.up),
            tolerance = ifx at_limit then cast(float32) 0.0005 else 0.00001);
        compared += 1;
        if at_limit limited += 1;
    }
    print("raylib, % moves, % at a pitch limit\n", compared, limited);
}

take_reference :: (step: Step, camera: *Raylib.Camera3D, amount: float32) {
    if #complete step == {
        case .MOVE_FORWARD;        CameraMoveForward(camera, amount, false);
        case .MOVE_FORWARD_LEVEL;  CameraMoveForward(camera, amount, true);
        case .MOVE_RIGHT;          CameraMoveRight(camera, amount, false);
        case .MOVE_RIGHT_LEVEL;    CameraMoveRight(camera, amount, true);
        case .MOVE_UP;             CameraMoveUp(camera, amount);
        case .MOVE_TO_TARGET;      CameraMoveToTarget(camera, amount);
        case .YAW;                 CameraYaw(camera, amount, false);
        case .YAW_AROUND_TARGET;   CameraYaw(camera, amount, true);
        case .PITCH;               CameraPitch(camera, amount, false, false, false);
        case .PITCH_AROUND_TARGET; CameraPitch(camera, amount, false, true, false);
        case .PITCH_LOCKED;        CameraPitch(camera, amount, true, false, false);
        case .PITCH_WITH_UP;       CameraPitch(camera, amount, false, false, true);
        case .ROLL;                CameraRoll(camera, amount);
    }
}

check_raylib_steps :: () {
    compared: s64;
    for eye: Vector3.[.{0, 0, 5}, .{4, 2, 1}, .{-3, 12, 7}] for target: Vector3.[.{1, 2, -3}, .{6, -1, 2}]
    for up: Vector3.[.{0, 1, 0}, .{0, 0, 1}, .{0, 2, 0}, .{0.6, 0.8, 0}, .{0, 0.6, -0.8}]
    for step: ALL_STEPS for amount: float32.[0, 0.3, -1.2, 2.5] {
        camera := Camera3D.{position = eye, target = target, up = up};
        reference := Raylib.Camera3D.{position = .{eye.x, eye.y, eye.z}, target = .{target.x, target.y, target.z},
                                      up = .{up.x, up.y, up.z}, fovy = 60, projection = Raylib.CAMERA_PERSPECTIVE};
        expect_near("GetCameraForward", get_camera_forward(*camera), vec3(GetCameraForward(*reference)));
        expect_near("GetCameraRight", get_camera_right(*camera), vec3(GetCameraRight(*reference)));
        expect_near("GetCameraUp", get_camera_up(*camera), vec3(GetCameraUp(*reference)));
        take(step, *camera, amount);
        take_reference(step, *reference, amount);
        expect_pose(tprint("% by % from % % %", step, amount, eye, target, up),
            camera, vec3(reference.position), vec3(reference.target), vec3(reference.up),
            tolerance = ifx step == .PITCH_LOCKED then cast(float32) 0.0005 else 0.00001);
        compared += 1;
    }
    print("raylib, % steps\n", compared);
}

raylib :: #library,system "raylib";
GetCameraForward :: (camera: *Raylib.Camera3D) -> Raylib.Vector3 #c_call #foreign raylib;
GetCameraRight :: (camera: *Raylib.Camera3D) -> Raylib.Vector3 #c_call #foreign raylib;
GetCameraUp :: (camera: *Raylib.Camera3D) -> Raylib.Vector3 #c_call #foreign raylib;
CameraMoveForward :: (camera: *Raylib.Camera3D, distance: float32, move_in_world_plane: bool) #c_call #foreign raylib;
CameraMoveRight :: (camera: *Raylib.Camera3D, distance: float32, move_in_world_plane: bool) #c_call #foreign raylib;
CameraMoveUp :: (camera: *Raylib.Camera3D, distance: float32) #c_call #foreign raylib;
CameraMoveToTarget :: (camera: *Raylib.Camera3D, delta: float32) #c_call #foreign raylib;
CameraYaw :: (camera: *Raylib.Camera3D, angle: float32, rotate_around_target: bool) #c_call #foreign raylib;
CameraPitch :: (camera: *Raylib.Camera3D, angle: float32, lock_view: bool, rotate_around_target: bool, rotate_up: bool) #c_call #foreign raylib;
CameraRoll :: (camera: *Raylib.Camera3D, angle: float32) #c_call #foreign raylib;

main :: () {
    check_each_argument();
    check_pitch_limits();
    check_ground();
    check_order();
    check_steps();
    check_unusable();
    check_raylib();
    check_raylib_steps();
    print("PASS camera moves\n");
}
