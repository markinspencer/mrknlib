#load "dummy_input.jai";
#load "key_usages.jai";
#load "virtual_gamepads.jai";
#import "Math";
Raylib :: #import "Extensions/Raylib";

Vec3 :: m.Vector3;
Camera3 :: m.Camera3D;
Mode :: m.CameraMode;

FACING_ORIGIN :: Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}};
LEANING :: Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}, up = .{0.6, 0.8, 0}};
LOOKING_DOWN :: Camera3.{position = .{0, 3, 4}, target = .{0, 0, 0}};
AT_HIGHEST_VIEW :: Camera3.{position = .{0, 0, 5}, target = .{0, 4.9999976, 4.995}};
AT_LOWEST_VIEW :: Camera3.{position = .{0, 0, 5}, target = .{0, -4.9999976, 4.995}};
UNEVEN :: Camera3.{position = .{0.1, 1000, 7}, target = .{3.3, 0.1, -2}, up = .{0.3, 0.9, 0.1}};
ALL_MODES :: Mode.[.CUSTOM, .FREE, .ORBITAL, .FIRST_PERSON, .THIRD_PERSON];
KEYBOARD_MODES :: Mode.[.FREE, .FIRST_PERSON, .THIRD_PERSON];
FIXED_MODES :: Mode.[.CUSTOM, .ORBITAL];

MOVE_SPEED :: 5.4;
KEY_TURN_SPEED :: 0.03;
PITCH_MARGIN :: 0.001;
PAN_SPEED :: 2;
ORBIT_SPEED :: 0.5;
STICK_TURN : float32 : 0.006;
POINTER_3_4_5 : float32 : 214.50037;
POINTER_QUARTER_TURN : float32 : 523.59878;
MIDDLE_BUTTON :: 2;

STICK_Y :: 1;
LOOK_X :: 2;
LOOK_Y :: 3;
FAINT :: 8191;
FIRM :: 8192;

seconds: float32;

let_time_pass :: () {
    m.end_drawing();
    sleep_milliseconds(200);
    m.end_drawing();
    seconds = m.get_frame_time();
    check(seconds > 0.1, "the frame took % seconds", seconds);
}

queue_motion :: (dx: float32, dy: float32) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_MOTION;
    event.motion.windowID = fixture_id;
    event.motion.xrel = dx;
    event.motion.yrel = dy;
    queue_event(event);
}

queue_wheel :: (x: float32, y: float32) {
    event: SDL.SDL_Event;
    event.type = SDL.SDL_EVENT_MOUSE_WHEEL;
    event.wheel.windowID = fixture_id;
    event.wheel.x = x;
    event.wheel.y = y;
    queue_event(event);
}

queue_middle_button :: (down: bool) {
    event: SDL.SDL_Event;
    event.type = ifx down then SDL.SDL_EVENT_MOUSE_BUTTON_DOWN else SDL.SDL_EVENT_MOUSE_BUTTON_UP;
    event.button.windowID = fixture_id;
    event.button.button = MIDDLE_BUTTON;
    event.button.down = down;
    queue_event(event);
}

set_keys :: (down: bool, keys: [] m.KeyboardKey) {
    for keys queue_key(usage_of(it), down);
    poll_snapshot();
}

near :: (a: Vec3, b: Vec3, tolerance: float32) -> bool {
    return abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance && abs(a.z - b.z) <= tolerance;
}

expect_update :: (name: string, mode: Mode, before: Camera3,
                  position: Vec3, target: Vec3, up: Vec3 = .{0, 1, 0}, tolerance: float32 = 0.000005) {
    camera := before;
    m.update_camera(*camera, mode);
    check(near(camera.position, position, tolerance), "% in %: position %, expected %", name, mode, camera.position, position);
    check(near(camera.target, target, tolerance), "% in %: target %, expected %", name, mode, camera.target, target);
    check(near(camera.up, up, tolerance), "% in %: up %, expected %", name, mode, camera.up, up);
}

expect_untouched :: (name: string, mode: Mode, before: Camera3) {
    camera := before;
    m.update_camera(*camera, mode);
    check(memcmp(*camera, *before, size_of(Camera3)) == 0, "% in %: % became %", name, mode, before, camera);
}

expect_step :: (keys: .. m.KeyboardKey, mode: Mode, before: Camera3, direction: Vec3) {
    step := direction * (MOVE_SPEED * seconds);
    set_keys(true, keys);
    for poll: 1..3 {
        expect_update(tprint("% held for % polls", keys, poll), mode, before, before.position + step, before.target + step, before.up);
        poll_snapshot();
    }
    set_keys(false, keys);
    expect_untouched(tprint("% let go", keys), mode, UNEVEN);
}

check_movement_keys :: () {
    expect_step(.W, mode = .FREE, before = LOOKING_DOWN, direction = .{0, -0.6, -0.8});
    expect_step(.S, mode = .FREE, before = LOOKING_DOWN, direction = .{0, 0.6, 0.8});
    for Mode.[.FIRST_PERSON, .THIRD_PERSON] {
        expect_step(.W, mode = it, before = LOOKING_DOWN, direction = .{0, 0, -1});
        expect_step(.S, mode = it, before = LOOKING_DOWN, direction = .{0, 0, 1});
        expect_step(.SPACE, mode = it, before = LOOKING_DOWN, direction = .{});
        expect_step(.LEFT_CONTROL, mode = it, before = LOOKING_DOWN, direction = .{});
    }
    for KEYBOARD_MODES {
        expect_step(.D, mode = it, before = LOOKING_DOWN, direction = .{1, 0, 0});
        expect_step(.A, mode = it, before = LOOKING_DOWN, direction = .{-1, 0, 0});
        expect_step(.W, .D, mode = it, before = FACING_ORIGIN, direction = .{1, 0, -1});
        expect_step(.W, .S, .A, .D, mode = it, before = LOOKING_DOWN, direction = .{});
    }
    expect_step(.SPACE, mode = .FREE, before = LOOKING_DOWN, direction = .{0, 1, 0});
    expect_step(.LEFT_CONTROL, mode = .FREE, before = LOOKING_DOWN, direction = .{0, -1, 0});

    expect_step(.D, mode = .FREE, before = LEANING, direction = .{0.8, -0.6, 0});
    expect_step(.D, mode = .FIRST_PERSON, before = LEANING, direction = .{1, 0, 0});
    expect_step(.SPACE, mode = .FREE, before = LEANING, direction = .{0.6, 0.8, 0});
    expect_step(.LEFT_CONTROL, mode = .FREE, before = LEANING, direction = .{-0.6, -0.8, 0});
}

expect_look :: (name: string, eye: Vec3, target: Vec3) {
    expect_update(name, .FREE, FACING_ORIGIN, FACING_ORIGIN.position, target);
    expect_update(name, .FIRST_PERSON, FACING_ORIGIN, FACING_ORIGIN.position, target);
    expect_update(name, .THIRD_PERSON, FACING_ORIGIN, eye, FACING_ORIGIN.target);
}

expect_look_right :: (name: string, radians: float32) {
    aside, ahead := 5 * sin(radians), 5 * cos(radians);
    expect_look(name, .{-aside, 0, ahead}, .{aside, 0, 5 - ahead});
}

expect_look_up :: (name: string, radians: float32) {
    above, ahead := 5 * sin(radians), 5 * cos(radians);
    expect_look(name, .{0, -above, ahead}, .{0, above, 5 - ahead});
}

expect_stop_at_limit :: (name: string, limit: Camera3) {
    for Mode.[.FREE, .FIRST_PERSON] expect_update(name, it, limit, limit.position, limit.target);
}

check_turn_keys :: () {
    turn := KEY_TURN_SPEED * seconds;
    Turn :: struct { key: m.KeyboardKey; right, up: float32; }
    for Turn.[.{.RIGHT, 1, 0}, .{.LEFT, -1, 0}, .{.UP, 0, 1}, .{.DOWN, 0, -1}] {
        set_keys(true, .[it.key]);
        for poll: 1..2 {
            name := tprint("% held for % polls", it.key, poll);
            if it.right expect_look_right(name, it.right * turn);
            else expect_look_up(name, it.up * turn);
            poll_snapshot();
        }
        set_keys(false, .[it.key]);
    }

    Lean :: struct { key: m.KeyboardKey; right: float32; }
    for lean: Lean.[.{.E, 1}, .{.Q, -1}] {
        set_keys(true, .[lean.key]);
        for poll: 1..2 {
            up := Vec3.{lean.right * sin(turn), cos(turn), 0};
            for KEYBOARD_MODES expect_update(tprint("% held for % polls", lean.key, poll), it, FACING_ORIGIN, .{0, 0, 5}, .{}, up);
            poll_snapshot();
        }
        set_keys(false, .[lean.key]);
    }
    set_keys(true, .[.UP, .E]);
    s, c := sin(turn), cos(turn);
    expect_update("E leans around the new view", .FREE, FACING_ORIGIN, .{0, 0, 5}, .{0, 5 * s, 5 - 5 * c},
                  .{c * s, c + s * s * (1 - c), -c * s * (1 - c)});
    set_keys(false, .[.UP, .E]);

    set_keys(true, .[.UP]);
    expect_stop_at_limit("UP at the limit", AT_HIGHEST_VIEW);
    set_keys(false, .[.UP]);
    set_keys(true, .[.DOWN]);
    expect_stop_at_limit("DOWN at the limit", AT_LOWEST_VIEW);
    set_keys(false, .[.DOWN]);

    set_keys(true, .[.UP, .DOWN]);
    expect_look("UP and DOWN", .{0, 0, 5}, .{});
    expect_stop_at_limit("UP and DOWN at the highest view", AT_HIGHEST_VIEW);
    from_straight_down := PITCH_MARGIN + turn;
    lifted := Vec3.{0, -5 * cos(from_straight_down), 5 - 5 * sin(from_straight_down)};
    for Mode.[.FREE, .FIRST_PERSON] {
        expect_update("UP and DOWN at the lowest view", it, AT_LOWEST_VIEW, AT_LOWEST_VIEW.position, lifted);
    }
    set_keys(false, .[.UP, .DOWN]);
}

check_pointer :: () {
    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_look("pointer to the right", .{-3, 0, 4}, .{3, 0, 1});
    queue_motion(0, POINTER_3_4_5);
    poll_snapshot();
    expect_look("pointer down", .{0, 3, 4}, .{0, -3, 1});
    queue_motion(0, -900);
    poll_snapshot();
    expect_look("pointer up past the limit", .{0, -4.9999976, 0.005}, .{0, 4.9999976, 4.995});
    queue_motion(0, 900);
    poll_snapshot();
    expect_look("pointer down past the limit", .{0, 4.9999976, 0.005}, .{0, -4.9999976, 4.995});

    transform_mouse(50, 60, 0.5, 1);
    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_look("scaled pointer", .{-3, 0, 4}, .{3, 0, 1});
    transform_mouse();
}

check_pointer_and_keys :: () {
    step := MOVE_SPEED * seconds;
    queue_key(usage_of(.W), true);
    queue_motion(POINTER_QUARTER_TURN, 0);
    poll_snapshot();
    expect_update("turn before moving", .FREE, FACING_ORIGIN, .{step, 0, 5}, .{5 + step, 0, 5});
    expect_update("turn before moving", .FIRST_PERSON, FACING_ORIGIN, .{step, 0, 5}, .{5 + step, 0, 5});
    expect_update("turn before moving", .THIRD_PERSON, FACING_ORIGIN, .{step - 5, 0, 0}, .{step, 0, 0});
    set_keys(false, .[.W]);
}

check_pan :: () {
    pan := PAN_SPEED * seconds;
    queue_middle_button(true);
    queue_motion(700, -2);
    poll_snapshot();
    expect_update("pan right and up", .FREE, LOOKING_DOWN, .{pan, 3 + pan, 4}, .{pan, pan, 0});
    expect_update("pan while leaning", .FREE, LEANING, .{1.4 * pan, 0.2 * pan, 5}, .{1.4 * pan, 0.2 * pan, 0}, LEANING.up);
    queue_motion(-1, 900);
    poll_snapshot();
    expect_update("pan left and down", .FREE, LOOKING_DOWN, .{-pan, 3 - pan, 4}, .{-pan, -pan, 0});
    poll_snapshot();
    expect_untouched("pan without motion", .FREE, UNEVEN);

    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_update("middle button", .FIRST_PERSON, FACING_ORIGIN, .{0, 0, 5}, .{3, 0, 1});
    expect_update("middle button", .THIRD_PERSON, FACING_ORIGIN, .{-3, 0, 4}, .{});
    queue_middle_button(false);
    poll_snapshot();
}

push_stick :: (pad: Virtual_Pad, axis: s32, raw: s64) {
    set_axis(pad, axis, raw);
    poll_snapshot();
}

expect_stick_step :: (pad: Virtual_Pad, axis: s32, raw: s64, mode: Mode, before: Camera3, direction: Vec3) {
    step := direction * (MOVE_SPEED * seconds);
    push_stick(pad, axis, raw);
    expect_update(tprint("stick axis % at %", axis, raw), mode, before, before.position + step, before.target + step, before.up);
    push_stick(pad, axis, 0);
}

check_sticks :: () {
    pad := plug_in("First pad");
    poll_snapshot();
    for ALL_MODES if it != .ORBITAL expect_untouched("sticks at rest", it, UNEVEN);

    push_stick(pad, LOOK_X, MOST);
    expect_look_right("right stick right", STICK_TURN);
    expect_untouched("right stick right", .CUSTOM, UNEVEN);
    push_stick(pad, LOOK_X, LEAST / 2);
    expect_look_right("right stick half left", -STICK_TURN / 2);
    push_stick(pad, LOOK_X, 0);
    push_stick(pad, LOOK_Y, MOST);
    expect_look_up("right stick down", -STICK_TURN);
    expect_stop_at_limit("right stick down at the limit", AT_LOWEST_VIEW);
    push_stick(pad, LOOK_Y, LEAST);
    expect_look_up("right stick up", STICK_TURN);
    expect_stop_at_limit("right stick up at the limit", AT_HIGHEST_VIEW);
    push_stick(pad, LOOK_Y, 0);

    for amount: s64.[FIRM, MOST] {
        expect_stick_step(pad, STICK_Y, -amount, .FREE, LOOKING_DOWN, .{0, -0.6, -0.8});
        expect_stick_step(pad, STICK_Y, amount, .FREE, LOOKING_DOWN, .{0, 0.6, 0.8});
        expect_stick_step(pad, STICK_X, amount, .FREE, LEANING, .{0.8, -0.6, 0});
        for Mode.[.FIRST_PERSON, .THIRD_PERSON] {
            expect_stick_step(pad, STICK_Y, -amount, it, LOOKING_DOWN, .{0, 0, -1});
            expect_stick_step(pad, STICK_Y, amount, it, LOOKING_DOWN, .{0, 0, 1});
            expect_stick_step(pad, STICK_X, -amount, it, LEANING, .{-1, 0, 0});
            expect_stick_step(pad, STICK_X, amount, it, LEANING, .{1, 0, 0});
        }
    }
    Beside :: struct { key: m.KeyboardKey; direction: Vec3; }
    for Beside.[.{.W, .{0, -1.2, -1.6}}, .{.S, .{}}, .{.SPACE, .{0, 0.4, -0.8}}, .{.LEFT_CONTROL, .{0, -1.6, -0.8}}] {
        set_keys(true, .[it.key]);
        expect_stick_step(pad, STICK_Y, LEAST, .FREE, LOOKING_DOWN, it.direction);
        set_keys(false, .[it.key]);
    }
    for axis: s32.[STICK_X, STICK_Y] for raw: s64.[-FAINT, FAINT] {
        for KEYBOARD_MODES expect_stick_step(pad, axis, raw, it, LOOKING_DOWN, .{});
    }
    push_stick(pad, STICK_Y, LEAST);
    expect_untouched("left stick up", .CUSTOM, UNEVEN);
    expect_orbit("left stick up");

    step := MOVE_SPEED * seconds;
    aside, ahead := sin(STICK_TURN), cos(STICK_TURN);
    push_stick(pad, LOOK_X, MOST);
    expect_update("the stick turns before it moves", .FREE, FACING_ORIGIN,
                  .{aside * step, 0, 5 - ahead * step}, .{aside * (5 + step), 0, 5 - ahead * (5 + step)});
    push_stick(pad, STICK_Y, 0);
    set_keys(true, .[.W]);
    expect_update("keys move before the stick turns", .FREE, FACING_ORIGIN,
                  .{0, 0, 5 - step}, .{5 * aside, 0, 5 - step - 5 * ahead});
    set_keys(false, .[.W]);
    push_stick(pad, LOOK_X, 0);

    second := plug_in("Second pad");
    push_stick(second, STICK_Y, LEAST);
    push_stick(second, LOOK_X, MOST);
    for KEYBOARD_MODES expect_untouched("only the first pad moves the camera", it, UNEVEN);
    unplug(*second);
    push_stick(pad, STICK_Y, LEAST);
    unplug(*pad);
    poll_snapshot();
    for KEYBOARD_MODES expect_untouched("the pad is gone", it, UNEVEN);
}

expect_distance :: (name: string, z: float32) {
    for Mode.[.FREE, .ORBITAL, .THIRD_PERSON] expect_update(name, it, FACING_ORIGIN, .{0, 0, z}, .{});
    for Mode.[.FIRST_PERSON, .CUSTOM] expect_untouched(name, it, UNEVEN);
}

check_zoom :: () {
    queue_wheel(0, 2);
    poll_snapshot();
    expect_distance("wheel up", 3);
    queue_wheel(0, -1.5);
    poll_snapshot();
    expect_distance("wheel down", 6.5);
    queue_wheel(3, 1);
    poll_snapshot();
    expect_distance("wheel right", 2);
    queue_wheel(0, 5);
    poll_snapshot();
    expect_distance("wheel to the target", 0.001);
    queue_wheel(0, 50);
    poll_snapshot();
    expect_distance("wheel past the target", 0.001);

    set_keys(true, .[.KP_SUBTRACT]);
    expect_distance("keypad minus", 7);
    poll_snapshot();
    for ALL_MODES expect_untouched("keypad minus stays down", it, UNEVEN);
    set_keys(false, .[.KP_SUBTRACT]);
    set_keys(true, .[.KP_ADD]);
    expect_distance("keypad plus", 3);
    poll_snapshot();
    for ALL_MODES expect_untouched("keypad plus stays down", it, UNEVEN);
    set_keys(false, .[.KP_ADD]);

    queue_wheel(0, 9);
    set_keys(true, .[.KP_SUBTRACT]);
    expect_distance("wheel stops before the keypad moves back", 2.001);
    set_keys(false, .[.KP_SUBTRACT]);
}

expect_orbit :: (name: string) {
    aside, ahead := sin(ORBIT_SPEED * seconds), cos(ORBIT_SPEED * seconds);
    expect_update(name, .ORBITAL, FACING_ORIGIN, .{5 * aside, 0, 5 * ahead}, .{});
    expect_update(name, .ORBITAL, LOOKING_DOWN, .{4 * aside, 3, 4 * ahead}, .{});
    z_up := Camera3.{position = .{0, -5, 2}, target = .{0, 0, 2}, up = .{0, 0, 1}};
    expect_update(name, .ORBITAL, z_up, .{5 * aside, -5 * ahead, 2}, .{0, 0, 2}, z_up.up);
}

check_fixed_modes :: () {
    expect_orbit("orbit");
    keys := m.KeyboardKey.[.W, .A, .SPACE, .UP, .RIGHT, .E];
    queue_motion(40, 30);
    set_keys(true, keys);
    expect_untouched("held keys and pointer", .CUSTOM, UNEVEN);
    expect_orbit("held keys and pointer");
    set_keys(false, keys);
}

check_unusable :: () {
    for KEYBOARD_MODES expect_untouched("idle", it, UNEVEN);
    AHEAD :: Vec3.{0, 0, -1};
    keys := m.KeyboardKey.[.W, .UP, .LEFT, .E];
    for held: bool.[false, true] {
        if held set_keys(true, keys);
        for mode: ALL_MODES {
            for Camera3.[.{}, .{target = AHEAD, up = .{}}, .{target = AHEAD, up = .{0, 0, -2}},
                         .{target = .{0.1, 0.2, 0.3}, up = .{0.1, 0.2, 0.3}}, .{position = .{0, FLOAT32_NAN, 0}, target = AHEAD},
                         .{target = .{0, 0, -FLOAT32_INFINITY}}, .{target = AHEAD, up = .{FLOAT32_INFINITY, 1, 0}}] {
                expect_untouched("camera without a view", mode, it);
            }
        }
    }
    set_keys(false, keys);
}

play :: (type: u32, first: s32, second: s32 = 0) {
    event := Raylib.AutomationEvent.{type = type};
    event.params[0] = first;
    event.params[1] = second;
    Raylib.PlayAutomationEvent(event);
}

play_stick :: (axis: s32, raw: s64) {
    event := Raylib.AutomationEvent.{type = INPUT_GAMEPAD_AXIS_MOTION};
    event.params[1] = axis;
    event.params[2] = cast(s32) raw;
    Raylib.PlayAutomationEvent(event);
}

INPUT_KEY_UP :: 1;
INPUT_KEY_DOWN :: 2;
INPUT_MOUSE_BUTTON_UP :: 5;
INPUT_MOUSE_BUTTON_DOWN :: 6;
INPUT_MOUSE_POSITION :: 7;
INPUT_MOUSE_WHEEL_MOTION :: 8;
INPUT_GAMEPAD_CONNECT :: 9;
INPUT_GAMEPAD_DISCONNECT :: 10;
INPUT_GAMEPAD_AXIS_MOTION :: 13;

Reference_Input :: struct {
    motion, wheel: m.Vector2;
    middle, closer, farther: bool;
}

send :: (input: Reference_Input, down: bool) {
    if input.middle {
        queue_middle_button(down);
        play(ifx down then cast(u32) INPUT_MOUSE_BUTTON_DOWN else INPUT_MOUSE_BUTTON_UP, Raylib.MOUSE_BUTTON_MIDDLE);
    }
    key :: (pressed: bool, ours: m.KeyboardKey, theirs: s32, down: bool) {
        if !pressed return;
        queue_key(usage_of(ours), down);
        play(ifx down then cast(u32) INPUT_KEY_DOWN else INPUT_KEY_UP, theirs);
    }
    key(input.closer, .KP_ADD, Raylib.KEY_KP_ADD, down);
    key(input.farther, .KP_SUBTRACT, Raylib.KEY_KP_SUBTRACT, down);
    if down {
        queue_motion(input.motion.x, input.motion.y);
        queue_wheel(input.wheel.x, input.wheel.y);
        play(INPUT_MOUSE_POSITION, cast(s32) input.motion.x, cast(s32) input.motion.y);
        play(INPUT_MOUSE_WHEEL_MOTION, cast(s32) input.wheel.x, cast(s32) input.wheel.y);
    }
    poll_snapshot();
}

compared, moved: s64;

compare_views :: (input: string) {
    vec3 :: (v: Raylib.Vector3) -> Vec3 { return .{v.x, v.y, v.z}; }
    for eye: Vec3.[.{0, 0, 5}, .{4, 2, 1}, .{-3, 12, 7}] for target: Vec3.[.{1, 2, -3}, .{6, -1, 2}]
    for up: Vec3.[.{0, 1, 0}, .{0, 0, 1}, .{0.6, 0.8, 0}] for mode: ALL_MODES {
        camera := Camera3.{position = eye, target = target, up = up};
        before := camera;
        reference := Raylib.Camera3D.{position = .{eye.x, eye.y, eye.z}, target = .{target.x, target.y, target.z},
                                      up = .{up.x, up.y, up.z}, fovy = 60, projection = Raylib.CAMERA_PERSPECTIVE};
        m.update_camera(*camera, mode);
        Raylib.UpdateCamera(*reference, cast(s32) mode);
        check(near(camera.position, vec3(reference.position), 0.00001) && near(camera.target, vec3(reference.target), 0.00001) &&
            near(camera.up, vec3(reference.up), 0.00001), "UpdateCamera % in % from %: % is not %", input, mode, before, camera, reference);
        compared += 1;
        if memcmp(*camera, *before, size_of(Camera3)) != 0 moved += 1;
    }
}

check_raylib :: () {
    Raylib.SetTraceLogLevel(Raylib.LOG_NONE);
    Raylib.SetMouseScale(1, 1);
    check(Raylib.GetFrameTime() == 0 && m.get_frame_time() == 0, "neither library has measured a frame");
    compared, moved = 0;

    for input: Reference_Input.[.{motion = .{40, -25}}, .{motion = .{-300, 700}}, .{motion = .{20, 10}, middle = true},
                                .{wheel = .{0, 2}}, .{wheel = .{-3, 1}}, .{wheel = .{0, 90}, farther = true},
                                .{closer = true}, .{farther = true}, .{motion = .{11, 7}, wheel = .{0, -4}, closer = true, farther = true}] {
        send(input, true);
        compare_views(tprint("%", input));
        send(input, false);
    }

    play(INPUT_MOUSE_POSITION, 0, 0);
    play(INPUT_MOUSE_WHEEL_MOTION, 0, 0);
    pad := plug_in("Compared pad");
    play(INPUT_GAMEPAD_CONNECT, 0);
    for x: s64.[LEAST, -3000, 0, 16384] for y: s64.[LEAST, 0, 700, 24576] {
        set_axis(pad, LOOK_X, x);
        push_stick(pad, LOOK_Y, y);
        play_stick(LOOK_X, x);
        play_stick(LOOK_Y, y);
        compare_views(tprint("right stick (%, %)", x, y));
    }
    play_stick(LOOK_X, 0);
    play_stick(LOOK_Y, 0);
    play(INPUT_GAMEPAD_DISCONNECT, 0);
    unplug(*pad);
    poll_snapshot();
    check(moved > compared / 2, "only % of % reference updates moved the camera", moved, compared);
    if !host_events print("raylib, % updates\n", compared);
}

session :: () {
    for ALL_MODES expect_untouched("no window", it, UNEVEN);
    open_fixture_window();
    check_raylib();
    check_zoom();
    for FIXED_MODES expect_untouched("no frame yet", it, UNEVEN);

    let_time_pass();
    check_movement_keys();
    check_turn_keys();
    check_pointer();
    check_pointer_and_keys();
    check_pan();
    check_sticks();
    check_fixed_modes();
    check_unusable();
    m.close_window();
}

main :: () {
    run_in_both_modes(session);
    print("PASS camera controls\n");
}
