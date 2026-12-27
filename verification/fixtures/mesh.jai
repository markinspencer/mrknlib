#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "mesh_shared.jai";
#load "../../examples/shared/cube.jai";

RGB :: [3] u8;
TRIANGLE :: Mesh_Vertex.[
    .{.{-1, -1, 0}, .{-1, 2}},
    .{.{ 1, -1, 0}, .{-1, 2}},
    .{.{-1,  1, 0}, .{-1, 2}}
];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

texel :: (right: bool, bottom: bool) -> RGB {
    if bottom {
        if right return .[252, 216, 72];
        return .[72, 128, 240];
    }
    if right return .[48, 208, 112];
    return .[240, 48, 48];
}

cubes :: (column: s64, row: s64) -> RGB {
    x := 2*(column - 256) + 1;
    y := 2*(row - 192) + 1;
    if -384 < x && x < -192 && math.abs(y) < 96 return texel(x > -288, y > 0);
    if 5*x > -768 && math.abs(x) < 4*(y + 24) && y < 24 return .[255, 255, 255];
    if -192 < x && x < -128 && 2*math.abs(y) < -x return texel(5*x > -768, y > 0);
    if 96 < x && x < 128 && 2*math.abs(y) < x return texel(y < 0, 7*x > 768);
    if 128 < x && x < 256 && math.abs(y) < 64 return texel(y < 0, x > 192);
    return .[17, 24, 39];
}

replacement :: (column: s64, row: s64) -> RGB {
    x := 2*(column - 256) + 1;
    y := 2*(row - 192) + 1;
    if y > 0 && 2*(x + 120) > y && x + 2*y < 120 return .[24, 128, 160];
    return .[17, 24, 39];
}

begin_scene :: () -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    dw, dh := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(w == 512 && h == 384 && dw == w && dh == h, tprint("logical %x% drawable %x%", w, h, dw, dh));
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, error);
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    check(ok && !error, error);
    return owner;
}

present :: (owner: mrknlib.FrameOwner, title: string, file: string, draws: s64, expected: (x: s64, y: s64) -> RGB) {
    ok, error := mrknlib.end_mode_3d();
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, error);
    info := mrknlib.renderer_info();
    check_renderer(DRAWING_RENDERER, info);
    print("% draws %\n", info, mrknlib.frame_stats().native_draws);
    check(mrknlib.frame_stats().native_draws == draws, tprint("expected % native draws", draws));
    check(capture.check_image(title, file, 512, 384, expected), file);
}

reject_indices :: (indices: [] u32) {
    mesh, error := mesh_from(TRIANGLE, indices);
    check(!mesh.id && error, tprint("reject indices %", indices));
    print("Rejected indices %  %\n", indices, error);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: mesh-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib mesh checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(512, 384, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(0.1, 1000), "set clip planes");
    print("ready %\n", title);

    reject_indices(u32.[0, 1, 2, 0, 1, 3]);
    reject_indices(u32.[0xffffffff, 1, 2]);
    reject_indices(u32.[0, 1]);
    cube, cube_error := create_cube();
    check(cube.id && !cube_error, cube_error);
    texture, texture_error := mrknlib.load_texture_from_image(.{data = u8.[
        240, 48, 48, 255,   48, 208, 112, 255,
        72, 128, 240, 255,  252, 216, 72, 255
    ], width = 2, height = 2});
    check(texture.id && !texture_error, texture_error);
    ok, error = mrknlib.set_texture_wrap(texture, .CLAMP);
    check(ok && !error, error);

    owner := begin_scene();
    ok, error = mrknlib.draw_mesh(cube, showing(texture), mrknlib.matrix_translate(-3, 0, -5));
    check(ok && !error, error);
    ok, error = mrknlib.draw_triangle_3d(.{-2.5, -0.3125, -5}, .{2.5, -0.3125, -5},
                                         .{0, 0.3125, -5}, .{255, 255, 255, 255});
    check(ok && !error, error);
    ok, error = mrknlib.draw_mesh(cube, showing(texture), matrix_of(.{x_axis = .{0, 1, 0}, y_axis = .{-1, 0, 0}, offset = .{3, 0, -7}}));
    check(ok && !error, error);
    fillers: [128] mrknlib.Mesh;
    for *filler: fillers {
        filler.*, error = mesh_from(TRIANGLE, u32.[0, 1, 2]);
        check(filler.id && !error, error);
    }
    for filler, index: fillers {
        if index % 2 == 0 check(mrknlib.unload_mesh(filler), "release alternating fillers");
    }
    check(mrknlib.unload_mesh(cube), "release queued cube");
    next, next_error := mesh_from(TRIANGLE, u32.[0, 1, 2]);
    check(next.id && next.id != cube.id && !next_error, next_error);
    ok, error = mrknlib.draw_mesh(cube, showing(texture), mrknlib.matrix_identity());
    check(!ok && error && !mrknlib.unload_mesh(cube), "reject stale cube");
    print("Rejected stale cube %\n", error);
    present(owner, title, tprint("%/cubes.bmp", args[1]), 3, cubes);

    owner = begin_scene();
    transform := matrix_of(.{x_axis = .{1, 0.5, 0}, y_axis = .{-0.25, 0.5, 0}, offset = .{0, 0, -4}});
    ok, error = mrknlib.draw_mesh(next, showing(texture, .{85, 255, 170, 255}), transform);
    check(ok && !error, error);
    check(mrknlib.unload_mesh(next) && mrknlib.unload_texture(texture), "release queued replacement and texture");
    present(owner, title, tprint("%/replacement.bmp", args[1]), 1, replacement);
    for filler, index: fillers {
        if index % 2 != 0 check(mrknlib.unload_mesh(filler), "release remaining fillers");
    }
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % indexed meshes\n", renderer_protocol_backend(DRAWING_RENDERER));
}
