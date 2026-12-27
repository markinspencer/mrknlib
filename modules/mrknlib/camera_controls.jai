Camera_Mode :: enum {
    CUSTOM;
    FREE;
    ORBITAL;
    FIRST_PERSON;
    THIRD_PERSON;
}

move_camera :: (camera: *Camera3D, forward: float32 = 0, right: float32 = 0, up: float32 = 0,
                yaw: float32 = 0, pitch: float32 = 0, roll: float32 = 0, zoom: float32 = 0) {
    if !has_view(camera.*) return;
    for float32.[forward, right, up, yaw, pitch, roll, zoom] if !Math.is_finite(it) return;

    moved := camera.*;
    turn_up(*moved, -pitch);
    turn_left(*moved, -yaw);
    lean_right(*moved, roll);
    shift(*moved, along_ground(moved, forward_axis(moved)), forward);
    shift(*moved, along_ground(moved, right_axis(moved)), right);
    shift(*moved, normalize(moved.up), up);
    back_away(*moved, zoom);
    if has_view(moved) camera.* = moved;
}

update_camera :: (camera: *Camera3D, mode: Camera_Mode, seconds: float64) {
    if mode == .CUSTOM || !has_view(camera.*) return;

    moved := camera.*;
    if mode == .ORBITAL turn_left(*moved, scaled(ORBIT_SPEED, seconds), around_target = true);
    else apply_controls(*moved, mode, seconds);
    if mode != .FIRST_PERSON {
        back_away(*moved, -get_mouse_wheel_move());
        if key_state(.KP_SUBTRACT).pressed back_away(*moved, KEYPAD_ZOOM);
        if key_state(.KP_ADD).pressed back_away(*moved, -KEYPAD_ZOOM);
    }
    if has_view(moved) camera.* = moved;
}

#scope_file

Math :: #import "Math";

MOVE_SPEED  : float64 : 5.4;
TURN_SPEED  : float64 : 0.03;
PAN_SPEED   : float64 : 2;
ORBIT_SPEED : float64 : 0.5;
STICK_TURN_SPEED : float64 : 0.36;
STICK_PRESS_POINT : float32 : 0.25;
FIRST_GAMEPAD :: 0;
RADIANS_PER_POINTER_UNIT : float32 : 0.003;
KEYPAD_ZOOM : float32 : 2;
CLOSEST_TARGET : float32 : 0.001;
PITCH_MARGIN : float32 : 0.001;
GROUND_AXIS_SHARE : float32 : 0.7071;

apply_controls :: (camera: *Camera3D, mode: Camera_Mode, seconds: float64) {
    around_target := mode == .THIRD_PERSON;
    turn := scaled(TURN_SPEED, seconds);
    turn_up(camera, held(.UP, .DOWN) * turn, around_target);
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

    stick_turn := scaled(STICK_TURN_SPEED, seconds);
    turn_left(camera, -get_gamepad_axis_movement(FIRST_GAMEPAD, .RIGHT_X) * stick_turn, around_target);
    turn_up(camera, -get_gamepad_axis_movement(FIRST_GAMEPAD, .RIGHT_Y) * stick_turn, around_target);
    walk(camera, mode, -pushed(.LEFT_Y) * step, pushed(.LEFT_X) * step);

    if mode == .FREE shift(camera, normalize(camera.up), held(.SPACE, .LEFT_CONTROL) * step);
}

walk :: (camera: *Camera3D, mode: Camera_Mode, forward: float32, right: float32) {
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

turn_up :: (camera: *Camera3D, radians: float32, around_target := false) {
    view := camera.target - camera.position;
    highest := angle_between(camera.up, view) - PITCH_MARGIN;
    lowest := PITCH_MARGIN - angle_between(-camera.up, view);
    allowed := radians;
    if allowed > highest allowed = highest;
    if allowed < lowest allowed = lowest;
    turn_view(camera, right_axis(camera.*), allowed, around_target);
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

has_view :: (camera: Camera3D) -> bool {
    return is_finite(camera.position) && is_finite(camera.target) && is_finite(camera.up) &&
        length(right_axis(camera)) > 0;
}

is_finite :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}
