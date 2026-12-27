#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "mesh_shared.jai";

Instance :: mrknlib.Mesh_Instance;
MAGENTA :: mrknlib.Color.{255, 0, 255, 255};
QUAD :: Mesh_Vertex.[
    .{.{-1, -1, 1}, .{0, 1}}, .{.{1, -1, 1}, .{1, 1}},
    .{.{ 1,  1, 1}, .{1, 0}}, .{.{-1, 1, 1}, .{0, 0}}
];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

expected :: (x: s64, y: s64) -> [3] u8 {
    if 16 <= x && x < 368 && 124 <= y && y < 132 return .[255, 255, 255];
    if 272 <= x && x < 320 && 112 <= y && y < 144 return .[60, 180, 246];
    if 40 <= x && x < 88 && 104 <= y && y < 152 return .[96, 224, 128];
    if 32 <= x && x < 112 && 64 <= y && y < 192 return .[56, 120, 248];
    if 112 <= x && x < 176 && 80 <= y && y < 176 return .[251, 146, 60];
    if 2*math.abs(2*x - 383) < 2*y - 127 && y < 192 return .[252, 216, 72];
    if 208 <= x && x < 304 && 80 <= y && y < 176 return .[45, 212, 191];
    if 304 <= x && x < 336 && 80 <= y && y < 176 return .[169, 96, 224];
    if 288 <= x && x < 352 && 64 <= y && y < 192 return .[88, 96, 112];
    return .[17, 24, 39];
}

panel :: (x: float32, half_width: float32, half_height: float32, tint: mrknlib.Color,
          depth: float32 = 128, y: float32 = 0) -> Instance {
    return .{.{x_axis = .{half_width, 0, 0}, y_axis = .{0, half_height, 0}, offset = .{x, y, -depth-1}}, tint};
}

reject :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, data: [] Instance, reason: string) {
    ok, error := draw_copies(mesh, showing(texture), data);
    check(!ok && contains(error, reason), tprint("expected % diagnostic, got %", reason, error));
    print("Rejected %\n", error);
}

first_view :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, target: mrknlib.RenderTexture2D) -> mrknlib.FrameOwner {
    push_allocator(temp);
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255});
    check(owner.status == .READY && !error, error);
    reject(mesh, texture, Instance.[.{}], "begin_mode_3d");
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    check(ok && !error, error);
    reject(mesh, target.texture, Instance.[.{}], "no contents");
    single: mrknlib.Matrix;
    for wrong: ([] mrknlib.Matrix).[.{count = 1}, .{count = -1, data = *single}] {
        ok, error = mrknlib.draw_mesh_instanced(mesh, showing(texture), wrong);
        check(!ok && error == "Provide valid transforms and tints.", error);
    }
    ok, error = mrknlib.draw_mesh_instanced(mesh, showing(texture), .[]);
    check(ok && !error, error);

    left := panel(-90, 30, 48, .{56, 120, 248, 255}, depth = 96);
    ok, error = mrknlib.draw_mesh(mesh, showing(texture, left.tint), matrix_of(left.transform));
    check(ok && !error, error);
    panels := Instance.[
        panel(-56, 42, 42, .{251, 146, 60, 255}, depth = 112),
        panel(-64, 48, 48, MAGENTA),
        panel(-64, 12, 12, .{96, 224, 128, 255}, depth = 64),
        panel(0, -16, 16, MAGENTA, y = 104),
        panel(0, 0, 16, MAGENTA, y = 104)
    ];
    ok, error = draw_copies(mesh, showing(texture), panels);
    check(ok && !error, error);
    for *panel_data: panels panel_data.* = .{};

    split: [..] Instance;
    array_resize(*split, 1025);
    for *item: split item.* = panel(500, 16, 16, MAGENTA);
    split[0] = panel(0, 16, 16, MAGENTA, y = 104);
    split[1023] = panel(64, 48, 48, .{45, 212, 191, 255});
    for invalid: float32.[math.FLOAT32_NAN, math.FLOAT32_INFINITY, 3.0e38] {
        split[1024].transform.x_axis.x = invalid;
        split[1024].transform.offset.x = invalid;
        reject(mesh, texture, split, "finite");
    }

    ok, error = mrknlib.draw_triangle_3d(.{-60, -60, -120}, .{60, -60, -120}, .{0, 60, -120}, .{252, 216, 72, 255});
    check(ok && !error, error);
    split[0] = split[1];
    split[1024] = panel(108, 54, 54, .{169, 96, 224, 255}, depth = 144);
    ok, error = draw_copies(mesh, showing(texture), split);
    check(ok && !error, error);

    right := panel(256, 64, 128, .{88, 96, 112, 255}, depth = 256);
    ok, error = mrknlib.draw_mesh(mesh, showing(texture, right.tint), matrix_of(right.transform));
    check(ok && !error, error);
    check(mrknlib.unload_texture(texture), "release queued texture");
    reject(mesh, texture, split, "live texture");
    ok, error = mrknlib.end_mode_3d();
    check(ok && !error, error);
    return owner;
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: instances.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib instances %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(384, 256, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(1, 257), "set clip planes");
    mrknlib.poll_input_events();
    print("ready %\n", title);

    mesh, mesh_error := mesh_from(QUAD, QUAD_INDICES);
    check(mesh.id && !mesh_error, mesh_error);
    white, texture_error := mrknlib.load_texture_from_image(.{data = u8.[255, 255, 255, 255], width = 1, height = 1});
    check(white.id && !texture_error, texture_error);
    target, target_error := mrknlib.load_render_texture(1, 1);
    check(target.id && !target_error, target_error);
    owner := first_view(mesh, white, target);
    reset_temporary_storage();
    bytes := context.temporary_storage.size;
    memset(talloc(bytes), 0, bytes);
    print("Reused % temporary bytes before presentation\n", bytes);

    ok, error = mrknlib.begin_texture_mode(target);
    check(ok && !error, error);
    ok, error = mrknlib.clear_background(.{60, 180, 246, ifx DRAWING_RENDERER == .D3D12 then cast(u8) 85 else 255});
    check(ok && !error, error);
    ok, error = mrknlib.end_texture_mode();
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(0.1, 1000), "set clip planes");
    ok, error = mrknlib.begin_mode_3d(.{position = .{16, 0, 0}, target = .{16, 0, -1}, fovy = 90});
    check(ok && !error, error);
    stamp := Instance.[.{transform = .{x_axis = .{3, 0, 0}, y_axis = .{0, 2, 0}, offset = .{29, 0, -17}}}];
    ok, error = draw_copies(mesh, showing(target.texture), stamp);
    check(ok && !error, error);
    check(mrknlib.unload_mesh(mesh), "release queued mesh");
    reject(mesh, target.texture, stamp, "uploaded mesh");
    check(mrknlib.unload_render_texture(target), "release queued target");
    ok, error = mrknlib.end_mode_3d();
    check(ok && !error, error);
    mrknlib.draw_rectangle(16, 124, 352, 8, .{255, 255, 255, 255});
    _, error, ok = mrknlib.end_frame(owner);
    check(ok && !error, error);

    info := mrknlib.renderer_info();
    stats := mrknlib.frame_stats();
    print("% draws %\n", mrknlib.renderer_description(info), stats.native_draws);
    check_renderer(DRAWING_RENDERER, info);
    check(stats.native_draws == 8 && stats.rectangle_calls == 1, "eight draws and one rectangle");
    check(capture.check_image(title, tprint("%/mixed.bmp", args[1]), 384, 256, expected), "mixed views");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS % mesh instances\n", renderer_protocol_backend(DRAWING_RENDERER));
}
