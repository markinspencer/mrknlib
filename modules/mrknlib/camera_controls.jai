CameraMode :: enum s32 {
    CUSTOM;
    FREE;
    ORBITAL;
    FIRST_PERSON;
    THIRD_PERSON;
}

update_camera :: (camera: *Camera3D, mode: CameraMode) {
    if mode == .CUSTOM return;

    seconds := get_frame_time();
    moved := camera.*;
    if mode == .ORBITAL turn_left(*moved, scaled(ORBIT_SPEED, seconds), around_target = true);
    else apply_controls(*moved, mode, seconds);
    if mode != .FIRST_PERSON {
        back_away(*moved, -get_mouse_wheel_move());
        if key_state(.KP_SUBTRACT).pressed back_away(*moved, KEYPAD_ZOOM);
        if key_state(.KP_ADD).pressed back_away(*moved, -KEYPAD_ZOOM);
    }
    keep_view(camera, moved);
}

update_camera :: (camera: *Camera3D, movement: Vector3, rotation: Vector3, zoom: float32) {
    if !is_finite(movement) || !is_finite(rotation) || !Math.is_finite(zoom) return;

    moved := camera.*;
    turn_up(*moved, -rotation.y * DEG2RAD);
    turn_left(*moved, -rotation.x * DEG2RAD);
    lean_right(*moved, rotation.z * DEG2RAD);
    shift(*moved, along_ground(moved, forward_axis(moved)), movement.x);
    shift(*moved, along_ground(moved, right_axis(moved)), movement.y);
    shift(*moved, normalize(moved.up), movement.z);
    back_away(*moved, zoom);
    keep_view(camera, moved);
}

get_camera_forward :: (camera: *Camera3D) -> Vector3 {
    return forward_axis(camera.*);
}

get_camera_up :: (camera: *Camera3D) -> Vector3 {
    return normalize(camera.up);
}

get_camera_right :: (camera: *Camera3D) -> Vector3 {
    return right_axis(camera.*);
}

camera_move_forward :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool) {
    move_along(camera, forward_axis(camera.*), distance, move_in_world_plane);
}

camera_move_up :: (camera: *Camera3D, distance: float32) {
    move_along(camera, normalize(camera.up), distance, false);
}

camera_move_right :: (camera: *Camera3D, distance: float32, move_in_world_plane: bool) {
    move_along(camera, right_axis(camera.*), distance, move_in_world_plane);
}

camera_move_to_target :: (camera: *Camera3D, delta: float32) {
    if !Math.is_finite(delta) return;
    moved := camera.*;
    back_away(*moved, delta);
    keep_view(camera, moved);
}

camera_yaw :: (camera: *Camera3D, angle: float32, rotate_around_target: bool) {
    if !Math.is_finite(angle) return;
    moved := camera.*;
    turn_left(*moved, angle, rotate_around_target);
    keep_view(camera, moved);
}

camera_pitch :: (camera: *Camera3D, angle: float32, lock_view: bool, rotate_around_target: bool, rotate_up: bool) {
    if !Math.is_finite(angle) return;
    moved := camera.*;
    turn_up(*moved, angle, rotate_around_target, lock_view, rotate_up);
    keep_view(camera, moved);
}

camera_roll :: (camera: *Camera3D, angle: float32) {
    if !Math.is_finite(angle) return;
    moved := camera.*;
    lean_right(*moved, angle);
    keep_view(camera, moved);
}

#scope_file

Math :: #import "Math";

MOVE_SPEED  : float64 : 5.4;
TURN_SPEED  : float64 : 0.03;
PAN_SPEED   : float64 : 2;
ORBIT_SPEED : float64 : 0.5;
RADIANS_PER_STICK_UPDATE : float32 : 0.006;
STICK_PRESS_POINT : float32 : 0.25;
FIRST_GAMEPAD :: 0;
RADIANS_PER_POINTER_UNIT : float32 : 0.003;
KEYPAD_ZOOM : float32 : 2;
CLOSEST_TARGET : float32 : 0.001;
PITCH_MARGIN : float32 : 0.001;
GROUND_AXIS_SHARE : float32 : 0.7071;

apply_controls :: (camera: *Camera3D, mode: CameraMode, seconds: float64) {
    around_target := mode == .THIRD_PERSON;
    turn := scaled(TURN_SPEED, seconds);
    if is_key_down(.DOWN) turn_up(camera, -turn, around_target);
    if is_key_down(.UP) turn_up(camera, turn, around_target);
    turn_left(camera, held(.LEFT, .RIGHT) * turn, around_target);
    lean_right(camera, held(.E, .Q) * turn);

    pointer := get_mouse_delta();
    x, y := pointer.x, pointer.y;
    if mode == .FREE && is_mouse_button_down(.MIDDLE) {
        pan := scaled(PAN_SPEED, seconds);
        shift(camera, right_axis(camera.*), sign(x) * pan);
        shift(camera, normalize(camera.up), -sign(y) * pan);
    } else {
        turn_left(camera, -x * RADIANS_PER_POINTER_UNIT, around_target);
        turn_up(camera, -y * RADIANS_PER_POINTER_UNIT, around_target);
    }

    step := scaled(MOVE_SPEED, seconds);
    walk(camera, mode, held(.W, .S) * step, held(.D, .A) * step);

    turn_left(camera, -get_gamepad_axis_movement(FIRST_GAMEPAD, .RIGHT_X) * RADIANS_PER_STICK_UPDATE, around_target);
    turn_up(camera, -get_gamepad_axis_movement(FIRST_GAMEPAD, .RIGHT_Y) * RADIANS_PER_STICK_UPDATE, around_target);
    walk(camera, mode, -pushed(.LEFT_Y) * step, pushed(.LEFT_X) * step);

    if mode == .FREE shift(camera, normalize(camera.up), held(.SPACE, .LEFT_CONTROL) * step);
}

walk :: (camera: *Camera3D, mode: CameraMode, forward: float32, right: float32) {
    ahead := forward_axis(camera.*);
    aside := right_axis(camera.*);
    if mode != .FREE {
        ahead = along_ground(camera.*, ahead);
        aside = along_ground(camera.*, aside);
    }
    shift(camera, ahead, forward);
    shift(camera, aside, right);
}

held :: (positive: KeyboardKey, negative: KeyboardKey) -> float32 {
    amount: float32;
    if is_key_down(positive) amount += 1;
    if is_key_down(negative) amount -= 1;
    return amount;
}

pushed :: (axis: GamepadAxis) -> float32 {
    position := get_gamepad_axis_movement(FIRST_GAMEPAD, axis);
    return ifx Math.abs(position) >= STICK_PRESS_POINT then sign(position) else 0;
}

sign :: (value: float32) -> float32 {
    if value > 0 return 1;
    if value < 0 return -1;
    return 0;
}

scaled :: (per_second: float64, seconds: float64) -> float32 {
    return cast(float32) (per_second * seconds);
}

forward_axis :: (camera: Camera3D) -> Vector3 {
    return normalize(camera.target - camera.position);
}

right_axis :: (camera: Camera3D) -> Vector3 {
    return normalize(cross(forward_axis(camera), normalize(camera.up)));
}

along_ground :: (camera: Camera3D, direction: Vector3) -> Vector3 {
    up := normalize(camera.up);
    flat := direction;
    if Math.abs(up.z) > GROUND_AXIS_SHARE flat.z = 0;
    else if Math.abs(up.x) > GROUND_AXIS_SHARE flat.x = 0;
    else flat.y = 0;
    return normalize(flat);
}

shift :: (camera: *Camera3D, direction: Vector3, distance: float32) {
    step := direction * distance;
    camera.position = camera.position + step;
    camera.target = camera.target + step;
}

turn_left :: (camera: *Camera3D, radians: float32, around_target := false) {
    turn_view(camera, camera.up, radians, around_target);
}

turn_up :: (camera: *Camera3D, radians: float32, around_target := false, lock_view := true, rotate_up := false) {
    allowed := radians;
    if lock_view {
        view := camera.target - camera.position;
        highest := angle_between(camera.up, view) - PITCH_MARGIN;
        lowest := PITCH_MARGIN - angle_between(-camera.up, view);
        if allowed > highest allowed = highest;
        if allowed < lowest allowed = lowest;
    }
    axis := right_axis(camera.*);
    turn_view(camera, axis, allowed, around_target);
    if rotate_up camera.up = vector3_rotate_by_axis_angle(camera.up, axis, allowed);
}

turn_view :: (camera: *Camera3D, axis: Vector3, radians: float32, around_target: bool) {
    if radians == 0 return;

    view := vector3_rotate_by_axis_angle(camera.target - camera.position, axis, radians);
    if around_target camera.position = camera.target - view;
    else camera.target = camera.position + view;
}

lean_right :: (camera: *Camera3D, radians: float32) {
    camera.up = vector3_rotate_by_axis_angle(camera.up, forward_axis(camera.*), radians);
}

back_away :: (camera: *Camera3D, extra: float32) {
    if extra == 0 return;

    remaining := distance(camera.position, camera.target) + extra;
    if remaining <= 0 remaining = CLOSEST_TARGET;
    camera.position = camera.target - forward_axis(camera.*) * remaining;
}

move_along :: (camera: *Camera3D, direction: Vector3, distance: float32, in_world_plane: bool) {
    if !Math.is_finite(distance) return;
    moved := camera.*;
    shift(*moved, ifx in_world_plane then along_ground(moved, direction) else direction, distance);
    keep_view(camera, moved);
}

keep_view :: (camera: *Camera3D, moved: Camera3D) {
    if has_view(camera.*) && has_view(moved) camera.* = moved;
}

has_view :: (camera: Camera3D) -> bool {
    return is_finite(camera.position) && is_finite(camera.target) && is_finite(camera.up) &&
        length(right_axis(camera)) > 0;
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}
