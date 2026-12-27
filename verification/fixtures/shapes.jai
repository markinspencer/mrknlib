#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

Vector2 :: mrknlib.Vector2;
View :: struct {
    camera: mrknlib.Camera2D;
    size: Vector2;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

project :: (view: View, point: Vector2) -> Vector2 {
    camera := view.camera;
    camera.offset = .{view.size.x / 2, view.size.y / 2};
    return mrknlib.get_world_to_screen_2d(point, camera);
}

draw_grid :: (zoom: float32) {
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    check(w == 400 && h == 240, tprint("expected 400x240 logical units, got %x%", w, h));
    view := View.{.{zoom = zoom}, .{cast(float32) w, cast(float32) h}};
    blue := mrknlib.Color.{56, 189, 248, 255};
    orange := mrknlib.Color.{251, 146, 60, 255};
    green := mrknlib.Color.{74, 222, 128, 255};

    mrknlib.draw_line(project(view, .{-80, -42}), project(view, .{-48, -42}), 6 * zoom, blue);
    mrknlib.draw_line(project(view, .{-24, -28}), project(view, .{-24, -56}), 2 * zoom, orange);
    mrknlib.draw_line(project(view, .{0, -54}), project(view, .{32, -30}), 8 * zoom, green);
    mrknlib.draw_line(project(view, .{70, -42}), project(view, .{210, -42}), 10 * zoom, orange);
    mrknlib.draw_line(project(view, .{20, -136}), project(view, .{80, -56}), 8 * zoom, blue);
    mrknlib.draw_line(project(view, .{-48, 39.5}), project(view, .{-80, 39.5}), zoom, green);

    mrknlib.draw_circle(project(view, .{-64, 0}), 16 * zoom, orange);
    mrknlib.draw_circle_lines(project(view, .{-24, 0}), 16 * zoom, 4 * zoom, blue);
    mrknlib.draw_circle_lines(project(view, .{16, 0}), 16 * zoom, zoom, green);
    mrknlib.draw_circle_lines(project(view, .{56, 0}), 16 * zoom, 16 * zoom, blue);
    mrknlib.draw_circle_lines(project(view, .{56, 40}), 16 * zoom, 32 * zoom, orange);
    mrknlib.draw_circle_lines(project(view, .{-150, 0}), 64 * zoom, 6 * zoom, green);
    mrknlib.draw_circle(project(view, .{-24, 90}), 40 * zoom, blue);

    blank := project(view, .{16, 40});
    invalid := mrknlib.Color.{255, 0, 255, 255};
    mrknlib.draw_line(blank, blank, 12, invalid);
    for value: float32.[0, -8, math.FLOAT32_NAN, math.FLOAT32_INFINITY] {
        mrknlib.draw_line(blank, .{blank.x + 12, blank.y}, value, invalid);
        mrknlib.draw_circle(blank, value, invalid);
        mrknlib.draw_circle_lines(blank, value, 4, invalid);
    }
    for thick: float32.[0, math.FLOAT32_NAN, math.FLOAT32_INFINITY, -math.FLOAT32_INFINITY] {
        mrknlib.draw_circle_lines(blank, 16, thick, invalid);
    }
}

in_ring :: (dx: s64, dy: s64, inner: s64, outer: s64) -> bool {
    squared := dx * dx + dy * dy;
    return squared >= inner * inner && squared < outer * outer;
}

grid :: (column: s64, row: s64, zoom: s64) -> [3] u8 {
    x := 2 * column + 1 - 400;
    y := 2 * row + 1 - 240;
    k := 2 * zoom;
    blue := u8.[56, 189, 248];
    orange := u8.[251, 146, 60];
    green := u8.[74, 222, 128];

    if -80*k <= x && x < -48*k {
        if -45*k <= y && y < -39*k return blue;
        if 39*k <= y && y < 40*k return green;
    }
    if -25*k <= x && x < -23*k && -56*k <= y && y < -28*k return orange;
    if x >= 70*k && -47*k <= y && y < -37*k return orange;

    along := 4*x + 3*(y + 54*k);
    across := 4*(y + 54*k) - 3*x;
    if 0 <= along && along < 200*k && math.abs(across) < 20*k return green;
    along = 3*(x - 20*k) + 4*(y + 136*k);
    across = 3*(y + 136*k) - 4*(x - 20*k);
    if 0 <= along && along < 500*k && math.abs(across) < 20*k return blue;

    if in_ring(x + 64*k, y, 0, 16*k) return orange;
    if in_ring(x + 24*k, y, 12*k, 16*k) return blue;
    if in_ring(x - 16*k, y, 15*k, 16*k) return green;
    if in_ring(x - 56*k, y, 0, 16*k) return blue;
    if in_ring(x - 56*k, y - 40*k, 0, 16*k) return orange;
    if in_ring(x + 150*k, y, 58*k, 64*k) return green;
    if in_ring(x + 24*k, y - 90*k, 0, 40*k) return blue;
    return .[17, 24, 39];
}

normal :: (x: s64, y: s64) -> [3] u8 {
    return grid(x, y, 1);
}

zoomed :: (x: s64, y: s64) -> [3] u8 {
    return grid(x, y, 2);
}

draw_outward :: () {
    mrknlib.draw_circle_lines(.{80, 120}, 24, -8, .{56, 189, 248, 255});
    mrknlib.draw_circle_lines(.{200, 120}, -8, -40, .{251, 146, 60, 255});
    mrknlib.draw_circle_lines(.{320, 120}, 0, -20, .{74, 222, 128, 255});
    mrknlib.draw_circle_lines(.{320, 40}, -40, -8, .{255, 0, 255, 255});
}

outward :: (x: s64, y: s64) -> [3] u8 {
    dx := 2*x + 1 - 400;
    dy := 2*y + 1 - 240;
    if in_ring(dx + 240, dy, 48, 64) return .[56, 189, 248];
    if in_ring(dx, dy, 0, 64) return .[251, 146, 60];
    if in_ring(dx - 240, dy, 0, 40) return .[74, 222, 128];
    return .[17, 24, 39];
}

draw_layers :: (texture: mrknlib.Texture2D) {
    mrknlib.draw_rectangle(20, 10, 360, 220, .{27, 54, 81, 255});
    drawn, diagnostic := mrknlib.draw_texture(texture, .{0, 0, 1, 1}, .{36, 16, 328, 208}, .{}, 0);
    check(drawn && !diagnostic, tprint("sprite under circle: %", diagnostic));
    mrknlib.draw_circle(.{200, 120}, 96, .{36, 225, 144, 85});
    mrknlib.draw_line(.{116, 120}, .{284, 120}, 48, .{222, 27, 222, 85});
    drawn, diagnostic = mrknlib.draw_texture(texture, .{0, 0, 1, 1}, .{132, 100, 68, 40}, .{}, 0);
    check(drawn && !diagnostic, tprint("left sprite over line: %", diagnostic));
    mrknlib.draw_circle(.{200, 120}, 0, .{255, 0, 255, 255});
    drawn, diagnostic = mrknlib.draw_texture(texture, .{0, 0, 1, 1}, .{200, 100, 68, 40}, .{}, 0);
    check(drawn && !diagnostic, tprint("right sprite over line: %", diagnostic));
    mrknlib.draw_circle_lines(.{200, 120}, 18, 4, .{255, 238, 5, 85});
    mrknlib.draw_rectangle(194, 114, 12, 12, .{74, 222, 128, 255});
}

layers :: (x: s64, y: s64) -> [3] u8 {
    dx := 2*x + 1 - 400;
    dy := 2*y + 1 - 240;
    if 194 <= x && x < 206 && 114 <= y && y < 126 return .[74, 222, 128];
    if in_ring(dx, dy, 28, 36) return .[195, 136, 75];
    if 132 <= x && x < 268 && 100 <= y && y < 140 return .[165, 85, 110];
    if 116 <= x && x < 284 && 96 <= y && y < 144 return .[126, 87, 138];
    if in_ring(dx, dy, 0, 192) return .[78, 117, 96];
    if 36 <= x && x < 364 && 16 <= y && y < 224 return .[99, 63, 72];
    if 20 <= x && x < 380 && 10 <= y && y < 230 return .[27, 54, 81];
    return .[17, 24, 39];
}

begin :: (limit: s32) -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

present :: (owner: mrknlib.FrameOwner, title: string, file: string, rectangles: s64, draws: s64,
            rgb_at: (x: s64, y: s64) -> [3] u8) {
    _, error, ok := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("% rectangles % draws %\n", file, stats.rectangle_calls, stats.native_draws);
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangles and % draws", rectangles, draws));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_image(title, file, 400, 240, rgb_at), file);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: shape-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib shape checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    texture, reason := mrknlib.load_texture_from_image(.{data = u8.[243, 81, 54, 85], width = 1, height = 1});
    check(texture.id != 0 && !reason, reason);
    for limit: s32.[1, 0] {
        suffix := ifx limit == 1 then "-ref" else "";
        owner := begin(limit);
        draw_grid(1);
        present(owner, title, tprint("%/grid%.bmp", args[1], suffix), 0, ifx limit == 1 then 13 else 1, normal);
        owner = begin(limit);
        draw_grid(2);
        present(owner, title, tprint("%/zoom%.bmp", args[1], suffix), 0, ifx limit == 1 then 13 else 1, zoomed);
        owner = begin(limit);
        draw_layers(texture);
        present(owner, title, tprint("%/layers%.bmp", args[1], suffix), 2, ifx limit == 1 then 8 else 5, layers);
        owner = begin(limit);
        draw_outward();
        present(owner, title, tprint("%/outward%.bmp", args[1], suffix), 0, ifx limit == 1 then 3 else 1, outward);
    }
    check(mrknlib.unload_texture(texture), "release texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close window and renderer");
    print("PASS % shapes\n", renderer_protocol_backend(DRAWING_RENDERER));
}
