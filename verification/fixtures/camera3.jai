#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
effects :: #import "mrknlib/effects";
capture :: #import,dir "capture";
#load "renderer_check.jai";

RGB :: [3] u8;
Color :: mrknlib.Color;
Vec3 :: mrknlib.Vector3;
Camera3 :: mrknlib.Camera3D;
SIDE_VIEW :: Camera3.{position = .{4, 2, 1}, target = .{0, 2, 1}, fovy = 90};
MAGENTA :: Color.{255, 0, 255, 255};

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

inside :: (x: s64, y: s64, radius: s64) -> bool {
    return -radius < y && y < radius - 2*max(x, -x);
}

reference :: (column: s64, row: s64, cx: s64, cy: s64, unit: s64, tag: RGB) -> RGB {
    x := 2*(column - cx) + 1;
    y := 2*(cy - row) - 1;
    k := 2*unit;
    if 8 <= column && column < 24 && 8 <= row && row < 16 return tag;
    if -12 < x && x < 12 && -6 < y && y < 6 return .[255, 255, 255];
    if inside(x, y, 2*k) return .[251, 146, 60];
    if inside(x, y, 4*k) return .[56, 120, 248];
    if y < -k && inside(x + 8*k, y, 3*k) return .[45, 212, 191];
    if inside(x - 8*k, y - 4*k, k) return .[255, 216, 72];
    if inside(x - 8*k, y - 4*k, 2*k) return .[74, 222, 128];
    return .[17, 24, 39];
}

wide_near_first :: (x: s64, y: s64) -> RGB {
    return reference(x, y, 256, 128, 16, .[251, 146, 60]);
}

wide_far_first :: (x: s64, y: s64) -> RGB {
    return reference(x, y, 256, 128, 16, .[56, 120, 248]);
}

resized_near_first :: (x: s64, y: s64) -> RGB {
    return reference(x, y, 288, 192, 24, .[251, 146, 60]);
}

resized_far_first :: (x: s64, y: s64) -> RGB {
    return reference(x, y, 288, 192, 24, .[56, 120, 248]);
}

triangle :: (a: Vec3, b: Vec3, c: Vec3, color: Color) {
    ok, error := mrknlib.draw_triangle_3d(a, b, c, color);
    check(ok && !error, tprint("draw_triangle_3d %", error));
}

Refused_View :: struct {
    camera: Camera3;
    reason: string;
}

AHEAD :: Vec3.{0, 0, -1};
REFUSED_VIEWS :: Refused_View.[
    .{.{}, "Camera position and target must differ."},
    .{.{target = AHEAD, up = .{0, 0, 1}}, "Camera up must be nonzero and not parallel to the viewing direction."},
    .{.{target = AHEAD, fovy = math.FLOAT32_NAN}, "fovy of a perspective camera must be between 0 and 180 degrees."},
    .{.{target = AHEAD, fovy = 180}, "fovy of a perspective camera must be between 0 and 180 degrees."},
    .{.{target = AHEAD, fovy = 0, projection = .ORTHOGRAPHIC}, "fovy of an orthographic camera must be finite and above 0."}
];

check_recovery :: () {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(MAGENTA);
    check(owner.status == .READY && !error, error);
    ok: bool;
    for REFUSED_VIEWS {
        ok, error = mrknlib.begin_mode_3d(it.camera);
        check(!ok && error == it.reason, tprint("% gave %, %", it.camera, ok, error));
        print("Rejected camera %\n", error);
    }
    ok, error = mrknlib.begin_mode_3d(SIDE_VIEW);
    check(ok && !error, error);
    ok, error = mrknlib.draw_triangle_3d(.{2, 1, 2}, .{2, 1, 0}, .{2, math.FLOAT32_INFINITY, 1}, MAGENTA);
    check(!ok && error, "reject nonfinite vertex");
    triangle(.{2, 1, 2}, .{2, 1, 0}, .{2, 3, 1}, MAGENTA);
    _, error, ok = mrknlib.end_frame(owner);
    check(!ok && contains(error, "end_mode_3d") && mrknlib.frame_stats().native_draws == 0,
          "discard unfinished 3D frame");
    print("Rejected frame %\n", error);
}

check_frame :: (title: string, file: string, width: s32, height: s32, near_first: bool,
                expected: (x: s64, y: s64) -> RGB) {
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    dw, dh := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(w == width && h == height && dw == w && dh == h, tprint("logical %x% drawable %x%", w, h, dw, dh));
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, error);
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(SIDE_VIEW);
    check(ok && !error, error);
    ok, error = mrknlib.begin_mode_3d(SIDE_VIEW);
    check(!ok && error == "Call end_mode_3d() before starting another 3D view.", tprint("nested view gave %, %", ok, error));
    ok, error = effects.begin_effect(.[1, 1, 1, 1]);
    check(!ok && error, "reject effect during 3D");
    mrknlib.draw_rectangle(0, 0, 64, 64, MAGENTA);

    orange := Color.{251, 146, 60, 255};
    blue := Color.{56, 120, 248, 255};
    for near: bool.[near_first, !near_first] {
        if near triangle(.{2, 1.5, 1.5}, .{2, 1.5, 0.5}, .{2, 2.5, 1}, orange);
        else triangle(.{0, 0, 3}, .{0, 0, -1}, .{0, 4, 1}, blue);
    }

    triangle(.{2, 1.25, 3.75}, .{2, 1.25, 2.25}, .{3.5, 2.1875, 1.5}, .{45, 212, 191, 255});
    triangle(.{3.5, 2.25, 1.5625}, .{3.5, 2.25, 1.4375}, .{3.5, 2.375, 1.5}, MAGENTA);
    triangle(.{-12, -12, 19}, .{-12, -12, 15}, .{-12, -8, 17}, MAGENTA);

    triangle(.{2, 2.5, -0.5}, .{2, 2.5, -1.5}, .{2, 3.5, -1}, .{74, 222, 128, 255});
    triangle(.{2, 0.5, -0.5}, .{2, 1.5, -1}, .{2, 0.5, -1.5}, MAGENTA);
    ok, error = mrknlib.end_mode_3d();
    check(ok && !error, error);

    ok, error = mrknlib.begin_mode_3d(.{target = AHEAD, fovy = 90});
    check(ok && !error, error);
    triangle(.{1.3125, 0.5625, -1.5}, .{1.6875, 0.5625, -1.5}, .{1.5, 0.9375, -1.5}, .{255, 216, 72, 255});
    ok, error = mrknlib.end_mode_3d();
    check(ok && !error, error);
    mrknlib.draw_rectangle(.{cast(float32) w/2 - 6, cast(float32) h/2 - 3, 12, 6}, .{255, 255, 255, 255});
    mrknlib.draw_rectangle(8, 8, 16, 8, ifx near_first then orange else blue);
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_image(title, file, width, height, expected), file);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: camera3-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib 3D checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(512, 256, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(1, 8), "set clip planes");
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    window := windows[0];
    SDL.SDL_free(windows);
    print("ready SDL % scale %\n", SDL.SDL_GetVersion(), SDL.SDL_GetWindowDisplayScale(window));
    check_recovery();
    check_frame(title, tprint("%/near-first.bmp", args[1]), 512, 256, true, wide_near_first);
    check_frame(title, tprint("%/far-first.bmp", args[1]), 512, 256, false, wide_far_first);
    check(SDL.SDL_SetWindowSize(window, 576, 384) && SDL.SDL_SyncWindow(window), "resize");
    check_frame(title, tprint("%/resized-near-first.bmp", args[1]), 576, 384, true, resized_near_first);
    check_frame(title, tprint("%/resized-far-first.bmp", args[1]), 576, 384, false, resized_far_first);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % 3D camera\n", renderer_protocol_backend(DRAWING_RENDERER));
}
