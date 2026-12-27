#load "dummy_input.jai";
#load "key_usages.jai";
#load "virtual_gamepads.jai";
#import "Math";
Raylib :: #import "Extensions/Raylib";

Vec3 :: m.Vector3;
Camera3 :: m.Camera3D;
Mode :: m.Camera_Mode;

FACING_ORIGIN :: Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}};
LEANING :: Camera3.{position = .{0, 0, 5}, target = .{0, 0, 0}, up = .{0.6, 0.8, 0}};
LOOKING_DOWN :: Camera3.{position = .{0, 3, 4}, target = .{0, 0, 0}};
UNEVEN :: Camera3.{position = .{0.1, 1000, 7}, target = .{3.3, 0.1, -2}, up = .{0.3, 0.9, 0.1}};
ALL_MODES :: Mode.[.CUSTOM, .FREE, .ORBITAL, .FIRST_PERSON, .THIRD_PERSON];
KEYBOARD_MODES :: Mode.[.FREE, .FIRST_PERSON, .THIRD_PERSON];
FIXED_MODES :: Mode.[.CUSTOM, .ORBITAL];

HALF_SECOND :: 0.5;
SECONDS_TO_TURN_3_4_5 :: 21.450037;
POINTER_3_4_5 : float32 : 214.50037;
POINTER_QUARTER_TURN : float32 : 523.59878;
MIDDLE_BUTTON :: 2;

SECONDS_TO_STICK_3_4_5 :: 1.78750308;
SECONDS_TO_STICK_QUARTER_TURN :: 4.36332313;
STICK_Y :: 1;
LOOK_X :: 2;
LOOK_Y :: 3;
FAINT :: 8191;
FIRM :: 8192;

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

expect_update :: (name: string, mode: Mode, seconds: float64, before: Camera3,
                  position: Vec3, target: Vec3, up: Vec3 = .{0, 1, 0}, tolerance: float32 = 0.000005) {
    camera := before;
    m.update_camera(*camera, mode, seconds);
    check(near(camera.position, position, tolerance), "% in %: position %, expected %", name, mode, camera.position, position);
    check(near(camera.target, target, tolerance), "% in %: target %, expected %", name, mode, camera.target, target);
    check(near(camera.up, up, tolerance), "% in %: up %, expected %", name, mode, camera.up, up);
}

expect_untouched :: (name: string, mode: Mode, seconds: float64, before: Camera3) {
    camera := before;
    m.update_camera(*camera, mode, seconds);
    check(memcmp(*camera, *before, size_of(Camera3)) == 0, "% in %: % became %", name, mode, before, camera);
}

expect_step :: (keys: .. m.KeyboardKey, mode: Mode, before: Camera3, step: Vec3) {
    set_keys(true, keys);
    for poll: 1..3 {
        expect_update(tprint("% held for % polls", keys, poll), mode, HALF_SECOND, before, before.position + step, before.target + step, before.up);
        poll_snapshot();
    }
    set_keys(false, keys);
    expect_untouched(tprint("% let go", keys), mode, HALF_SECOND, UNEVEN);
}

check_movement_keys :: () {
    expect_step(.W, mode = .FREE, before = LOOKING_DOWN, step = .{0, -1.62, -2.16});
    expect_step(.S, mode = .FREE, before = LOOKING_DOWN, step = .{0, 1.62, 2.16});
    for Mode.[.FIRST_PERSON, .THIRD_PERSON] {
        expect_step(.W, mode = it, before = LOOKING_DOWN, step = .{0, 0, -2.7});
        expect_step(.S, mode = it, before = LOOKING_DOWN, step = .{0, 0, 2.7});
        expect_step(.SPACE, mode = it, before = LOOKING_DOWN, step = .{});
        expect_step(.LEFT_CONTROL, mode = it, before = LOOKING_DOWN, step = .{});
    }
    for KEYBOARD_MODES {
        expect_step(.D, mode = it, before = LOOKING_DOWN, step = .{2.7, 0, 0});
        expect_step(.A, mode = it, before = LOOKING_DOWN, step = .{-2.7, 0, 0});
        expect_step(.W, .D, mode = it, before = FACING_ORIGIN, step = .{2.7, 0, -2.7});
        expect_step(.W, .S, .A, .D, mode = it, before = LOOKING_DOWN, step = .{});
    }
    expect_step(.SPACE, mode = .FREE, before = LOOKING_DOWN, step = .{0, 2.7, 0});
    expect_step(.LEFT_CONTROL, mode = .FREE, before = LOOKING_DOWN, step = .{0, -2.7, 0});

    expect_step(.D, mode = .FREE, before = LEANING, step = .{2.16, -1.62, 0});
    expect_step(.D, mode = .FIRST_PERSON, before = LEANING, step = .{2.7, 0, 0});
    expect_step(.SPACE, mode = .FREE, before = LEANING, step = .{1.62, 2.16, 0});
    expect_step(.LEFT_CONTROL, mode = .FREE, before = LEANING, step = .{-1.62, -2.16, 0});
}

expect_look :: (name: string, seconds: float64, eye: Vec3, target: Vec3) {
    expect_update(name, .FREE, seconds, FACING_ORIGIN, FACING_ORIGIN.position, target);
    expect_update(name, .FIRST_PERSON, seconds, FACING_ORIGIN, FACING_ORIGIN.position, target);
    expect_update(name, .THIRD_PERSON, seconds, FACING_ORIGIN, eye, FACING_ORIGIN.target);
}

check_turn_keys :: () {
    Turn :: struct { key: m.KeyboardKey; eye, target: Vec3; }
    for Turn.[.{.RIGHT, .{-3, 0, 4}, .{3, 0, 1}}, .{.LEFT, .{3, 0, 4}, .{-3, 0, 1}},
              .{.UP, .{0, -3, 4}, .{0, 3, 1}}, .{.DOWN, .{0, 3, 4}, .{0, -3, 1}}] {
        set_keys(true, .[it.key]);
        for poll: 1..2 {
            expect_look(tprint("% held for % polls", it.key, poll), SECONDS_TO_TURN_3_4_5, it.eye, it.target);
            poll_snapshot();
        }
        set_keys(false, .[it.key]);
    }

    Lean :: struct { key: m.KeyboardKey; up: Vec3; }
    for lean: Lean.[.{.E, .{0.6, 0.8, 0}}, .{.Q, .{-0.6, 0.8, 0}}] {
        set_keys(true, .[lean.key]);
        for poll: 1..2 {
            for KEYBOARD_MODES expect_update(tprint("% held for % polls", lean.key, poll), it, SECONDS_TO_TURN_3_4_5, FACING_ORIGIN, .{0, 0, 5}, .{}, lean.up);
            poll_snapshot();
        }
        set_keys(false, .[lean.key]);
    }
    set_keys(true, .[.UP, .E]);
    expect_update("E leans around the new view", .FREE, SECONDS_TO_TURN_3_4_5, FACING_ORIGIN, .{0, 0, 5}, .{0, 3, 1}, .{0.48, 0.872, -0.096});
    set_keys(false, .[.UP, .E]);

    set_keys(true, .[.UP]);
    expect_look("UP at the limit", 100, .{0, -4.9999975, 0.005}, .{0, 4.9999975, 4.995});
    set_keys(false, .[.UP]);
    set_keys(true, .[.DOWN]);
    expect_look("DOWN at the limit", 100, .{0, 4.9999975, 0.005}, .{0, -4.9999975, 4.995});
    set_keys(false, .[.DOWN]);
}

check_pointer :: () {
    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_look("pointer to the right", 0, .{-3, 0, 4}, .{3, 0, 1});
    expect_look("pointer to the right, slow frame", 2, .{-3, 0, 4}, .{3, 0, 1});
    queue_motion(0, POINTER_3_4_5);
    poll_snapshot();
    expect_look("pointer down", 0, .{0, 3, 4}, .{0, -3, 1});

    transform_mouse(50, 60, 0.5, 1);
    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_look("scaled pointer", 0, .{-3, 0, 4}, .{3, 0, 1});
    transform_mouse();

    queue_key(usage_of(.W), true);
    queue_motion(POINTER_QUARTER_TURN, 0);
    poll_snapshot();
    expect_update("turn before moving", .FREE, HALF_SECOND, FACING_ORIGIN, .{2.7, 0, 5}, .{7.7, 0, 5});
    expect_update("turn before moving", .FIRST_PERSON, HALF_SECOND, FACING_ORIGIN, .{2.7, 0, 5}, .{7.7, 0, 5});
    expect_update("turn before moving", .THIRD_PERSON, HALF_SECOND, FACING_ORIGIN, .{-2.3, 0, 0}, .{2.7, 0, 0});
    set_keys(false, .[.W]);
}

check_pan :: () {
    queue_middle_button(true);
    queue_motion(700, -2);
    poll_snapshot();
    expect_update("pan right and up", .FREE, HALF_SECOND, LOOKING_DOWN, .{1, 4, 4}, .{1, 1, 0});
    expect_update("pan while leaning", .FREE, HALF_SECOND, LEANING, .{1.4, 0.2, 5}, .{1.4, 0.2, 0}, LEANING.up);
    queue_motion(-1, 900);
    poll_snapshot();
    expect_update("pan left and down", .FREE, HALF_SECOND, LOOKING_DOWN, .{-1, 2, 4}, .{-1, -1, 0});
    poll_snapshot();
    expect_untouched("pan without motion", .FREE, HALF_SECOND, UNEVEN);

    queue_motion(POINTER_3_4_5, 0);
    poll_snapshot();
    expect_update("middle button", .FIRST_PERSON, HALF_SECOND, FACING_ORIGIN, .{0, 0, 5}, .{3, 0, 1});
    expect_update("middle button", .THIRD_PERSON, HALF_SECOND, FACING_ORIGIN, .{-3, 0, 4}, .{});
    queue_middle_button(false);
    poll_snapshot();
}

push_stick :: (pad: Virtual_Pad, axis: s32, raw: s64) {
    set_axis(pad, axis, raw);
    poll_snapshot();
}

expect_stick_step :: (pad: Virtual_Pad, axis: s32, raw: s64, mode: Mode, before: Camera3, step: Vec3) {
    push_stick(pad, axis, raw);
    expect_update(tprint("stick axis % at %", axis, raw), mode, HALF_SECOND, before, before.position + step, before.target + step, before.up);
    push_stick(pad, axis, 0);
}

check_sticks :: () {
    pad := plug_in("First pad");
    poll_snapshot();
    for ALL_MODES if it != .ORBITAL expect_untouched("sticks at rest", it, HALF_SECOND, UNEVEN);

    push_stick(pad, LOOK_X, MOST);
    expect_look("right stick right", SECONDS_TO_STICK_3_4_5, .{-3, 0, 4}, .{3, 0, 1});
    for FIXED_MODES expect_untouched("right stick right", it, 0, UNEVEN);
    push_stick(pad, LOOK_X, LEAST / 2);
    expect_look("right stick half left", 2 * SECONDS_TO_STICK_3_4_5, .{3, 0, 4}, .{-3, 0, 1});
    push_stick(pad, LOOK_X, 0);
    push_stick(pad, LOOK_Y, MOST);
    expect_look("right stick down", SECONDS_TO_STICK_3_4_5, .{0, 3, 4}, .{0, -3, 1});
    push_stick(pad, LOOK_Y, LEAST);
    expect_look("right stick up", SECONDS_TO_STICK_3_4_5, .{0, -3, 4}, .{0, 3, 1});
    expect_look("right stick up at the limit", 100, .{0, -4.9999975, 0.005}, .{0, 4.9999975, 4.995});
    push_stick(pad, LOOK_Y, MOST);
    expect_look("right stick down at the limit", 100, .{0, 4.9999975, 0.005}, .{0, -4.9999975, 4.995});
    push_stick(pad, LOOK_Y, 0);

    for amount: s64.[FIRM, MOST] {
        expect_stick_step(pad, STICK_Y, -amount, .FREE, LOOKING_DOWN, .{0, -1.62, -2.16});
        expect_stick_step(pad, STICK_Y, amount, .FREE, LOOKING_DOWN, .{0, 1.62, 2.16});
        expect_stick_step(pad, STICK_X, amount, .FREE, LEANING, .{2.16, -1.62, 0});
        for Mode.[.FIRST_PERSON, .THIRD_PERSON] {
            expect_stick_step(pad, STICK_Y, -amount, it, LOOKING_DOWN, .{0, 0, -2.7});
            expect_stick_step(pad, STICK_Y, amount, it, LOOKING_DOWN, .{0, 0, 2.7});
            expect_stick_step(pad, STICK_X, -amount, it, LEANING, .{-2.7, 0, 0});
            expect_stick_step(pad, STICK_X, amount, it, LEANING, .{2.7, 0, 0});
        }
    }
    Beside :: struct { key: m.KeyboardKey; step: Vec3; }
    for Beside.[.{.W, .{0, -3.24, -4.32}}, .{.S, .{}}, .{.SPACE, .{0, 1.08, -2.16}}, .{.LEFT_CONTROL, .{0, -4.32, -2.16}}] {
        set_keys(true, .[it.key]);
        expect_stick_step(pad, STICK_Y, LEAST, .FREE, LOOKING_DOWN, it.step);
        set_keys(false, .[it.key]);
    }
    for axis: s32.[STICK_X, STICK_Y] for raw: s64.[-FAINT, FAINT] {
        for KEYBOARD_MODES expect_stick_step(pad, axis, raw, it, LOOKING_DOWN, .{});
    }
    push_stick(pad, STICK_Y, LEAST);
    expect_untouched("left stick up", .CUSTOM, HALF_SECOND, UNEVEN);
    expect_update("left stick up", .ORBITAL, PI, FACING_ORIGIN, .{5, 0, 0}, .{});

    push_stick(pad, LOOK_X, MOST);
    expect_update("the stick turns before it moves", .FREE, SECONDS_TO_STICK_QUARTER_TURN, FACING_ORIGIN,
                  .{23.561945, 0, 5}, .{28.561945, 0, 5}, tolerance = 0.00003);
    push_stick(pad, STICK_Y, 0);
    set_keys(true, .[.W]);
    expect_update("keys move before the stick turns", .FREE, SECONDS_TO_STICK_3_4_5, FACING_ORIGIN,
                  .{0, 0, -4.6525166}, .{3, 0, -8.6525166}, tolerance = 0.00001);
    set_keys(false, .[.W]);
    push_stick(pad, LOOK_X, 0);

    second := plug_in("Second pad");
    push_stick(second, STICK_Y, LEAST);
    push_stick(second, LOOK_X, MOST);
    for KEYBOARD_MODES expect_untouched("only the first pad moves the camera", it, HALF_SECOND, UNEVEN);
    unplug(*second);
    push_stick(pad, STICK_Y, LEAST);
    unplug(*pad);
    poll_snapshot();
    for KEYBOARD_MODES expect_untouched("the pad is gone", it, HALF_SECOND, UNEVEN);
}

expect_distance :: (name: string, z: float32) {
    for Mode.[.FREE, .ORBITAL, .THIRD_PERSON] expect_update(name, it, 0, FACING_ORIGIN, .{0, 0, z}, .{});
    for Mode.[.FIRST_PERSON, .CUSTOM] expect_untouched(name, it, 0, UNEVEN);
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
    for ALL_MODES expect_untouched("keypad minus stays down", it, 0, UNEVEN);
    set_keys(false, .[.KP_SUBTRACT]);
    set_keys(true, .[.KP_ADD]);
    expect_distance("keypad plus", 3);
    poll_snapshot();
    for ALL_MODES expect_untouched("keypad plus stays down", it, 0, UNEVEN);
    set_keys(false, .[.KP_ADD]);

    queue_wheel(0, 9);
    set_keys(true, .[.KP_SUBTRACT]);
    expect_distance("wheel stops before the keypad moves back", 2.001);
    set_keys(false, .[.KP_SUBTRACT]);
}

check_fixed_modes :: () {
    expect_update("orbit", .ORBITAL, PI, FACING_ORIGIN, .{5, 0, 0}, .{});
    expect_update("orbit keeps its height", .ORBITAL, PI, LOOKING_DOWN, .{4, 3, 0}, .{});
    z_up := Camera3.{position = .{0, -5, 2}, target = .{0, 0, 2}, up = .{0, 0, 1}};
    expect_update("orbit with Z up", .ORBITAL, PI, z_up, .{5, 0, 2}, .{0, 0, 2}, z_up.up);

    keys := m.KeyboardKey.[.W, .A, .SPACE, .UP, .RIGHT, .E];
    queue_motion(40, 30);
    set_keys(true, keys);
    for FIXED_MODES expect_untouched("held keys and pointer", it, 0, UNEVEN);
    expect_untouched("held keys and pointer", .CUSTOM, HALF_SECOND, UNEVEN);
    expect_update("held keys and pointer", .ORBITAL, PI, FACING_ORIGIN, .{5, 0, 0}, .{});
    set_keys(false, keys);
}

check_unusable :: () {
    for KEYBOARD_MODES expect_untouched("idle", it, HALF_SECOND, UNEVEN);
    keys := m.KeyboardKey.[.W, .UP, .LEFT, .E];
    for held: bool.[false, true] {
        if held set_keys(true, keys);
        for mode: ALL_MODES {
            for float64.[FLOAT64_NAN, FLOAT64_INFINITY, -FLOAT64_INFINITY] expect_untouched(tprint("% seconds", it), mode, it, UNEVEN);
            for Camera3.[.{target = .{}}, .{up = .{}}, .{up = .{0, 0, -2}},
                         .{target = .{0.1, 0.2, 0.3}, up = .{0.1, 0.2, 0.3}}, .{position = .{0, FLOAT32_NAN, 0}},
                         .{target = .{0, 0, -FLOAT32_INFINITY}}, .{up = .{FLOAT32_INFINITY, 1, 0}}] {
                expect_untouched("camera without a view", mode, HALF_SECOND, it);
            }
        }
    }
    for KEYBOARD_MODES expect_untouched("overflow", it, 1.0e300, UNEVEN);
    set_keys(false, keys);
    expect_untouched("orbit overflow", .ORBITAL, 1.0e300, UNEVEN);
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
RAYLIB_STICK_FRAME :: 1.0 / 60;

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

compare_views :: (input: string, seconds: float64) {
    vec3 :: (v: Raylib.Vector3) -> Vec3 { return .{v.x, v.y, v.z}; }
    for eye: Vec3.[.{0, 0, 5}, .{4, 2, 1}, .{-3, 12, 7}] for target: Vec3.[.{1, 2, -3}, .{6, -1, 2}]
    for up: Vec3.[.{0, 1, 0}, .{0, 0, 1}, .{0.6, 0.8, 0}] for mode: ALL_MODES {
        if seconds != 0 && mode == .ORBITAL continue;
        camera := Camera3.{position = eye, target = target, up = up};
        before := camera;
        reference := Raylib.Camera3D.{position = .{eye.x, eye.y, eye.z}, target = .{target.x, target.y, target.z},
                                      up = .{up.x, up.y, up.z}, fovy = 60, projection = Raylib.CAMERA_PERSPECTIVE};
        m.update_camera(*camera, mode, seconds);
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
    check(Raylib.GetFrameTime() == 0, "raylib reports no frame time without a window");
    compared, moved = 0;

    for input: Reference_Input.[.{motion = .{40, -25}}, .{motion = .{-300, 700}}, .{motion = .{20, 10}, middle = true},
                                .{wheel = .{0, 2}}, .{wheel = .{-3, 1}}, .{wheel = .{0, 90}, farther = true},
                                .{closer = true}, .{farther = true}, .{motion = .{11, 7}, wheel = .{0, -4}, closer = true, farther = true}] {
        send(input, true);
        compare_views(tprint("%", input), 0);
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
        compare_views(tprint("right stick (%, %)", x, y), RAYLIB_STICK_FRAME);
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
    expect_update("orbit without a window", .ORBITAL, PI, FACING_ORIGIN, .{5, 0, 0}, .{});
    open_fixture_window();
    check_movement_keys();
    check_turn_keys();
    check_pointer();
    check_pan();
    check_sticks();
    check_zoom();
    check_fixed_modes();
    check_unusable();
    check_raylib();
    m.close_window();
}

main :: () {
    run_in_both_modes(session);
    print("PASS camera controls\n");
}
