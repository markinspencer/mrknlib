#import "Basic";
#import "String";
Win :: #import "Windows";
m :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

WIDTH :: 256;
HEIGHT :: 256;
RESIZED_WIDTH :: 320;
RESIZED_HEIGHT :: 192;
CAMERA :: m.Camera3D.{target = .{0, 0, -1}, fovy = 90};
BACKGROUND :: m.Color.{17, 24, 39, 255};
WHITE :: m.Color.{255, 255, 255, 255};
BLUE :: m.Color.{56, 120, 248, 255};
GREEN :: m.Color.{96, 224, 128, 255};
GOLD :: m.Color.{252, 216, 72, 255};
TEAL :: m.Color.{45, 212, 191, 255};
PURPLE :: m.Color.{169, 96, 224, 255};
MAGENTA :: m.Color.{255, 0, 255, 255};
QUAD :: m.Mesh_Vertex.[
    .{.{-1, -1, 0}, .{-2, 3}}, .{.{1, -1, 0}, .{3, 3}},
    .{.{ 1,  1, 0}, .{ 3,-2}}, .{.{-1, 1, 0}, .{-2,-2}}
];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

reject :: (ok: bool, error: string, expected: string) {
    check(!ok && contains(error, expected), tprint("expected % diagnostic, got %", expected, error));
    print("Rejected %\n", error);
}

open :: (title: string) {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    check(m.set_clip_planes(1, 257), "set clip planes");
    m.poll_input_events();
}

make_mesh :: () -> m.Mesh {
    mesh, error := m.create_mesh(QUAD, u32.[0, 1, 2, 0, 2, 3]);
    check(mesh.id != 0 && !error, error);
    return mesh;
}

panel :: (x: float32, y: float32, half: float32, tint: m.Color, depth: float32 = 128) -> m.Mesh_Instance {
    scale := depth / 128;
    return .{.{x_axis = .{half*scale, 0, 0}, y_axis = .{0, half*scale, 0},
               offset = .{(x-128)*scale, (128-y)*scale, -depth}}, tint};
}

rgb :: (color: m.Color) -> [3] u8 {
    return .[color.r, color.g, color.b];
}

expected_scene :: (x: s64, y: s64) -> [3] u8 {
    if 48 <= x && x < 80 && 48 <= y && y < 80 return rgb(BLUE);
    if 80 <= x && x < 88 && 56 <= y && y < 72 return rgb(GREEN);
    if 104 <= x && x < 120 && 56 <= y && y < 72 return rgb(GOLD);
    if 191 <= x && x < 193 && 63 <= y && y < 65 return rgb(WHITE);
    if 144 <= y && y < 160 {
        if (40 <= x && x < 56) || (120 <= x && x < 136) || (200 <= x && x < 216) return rgb(TEAL);
        if (56 <= x && x < 64) || (136 <= x && x < 144) || (216 <= x && x < 224) return rgb(PURPLE);
    }
    return rgb(BACKGROUND);
}

begin_view :: (background: m.Color = BACKGROUND, camera: m.Camera3D = CAMERA) -> m.FrameOwner {
    owner, error := m.begin_frame(background);
    check(owner.status == .READY && !error, error);
    ok, reason := m.begin_mode_3d(camera);
    check(ok && !reason, reason);
    return owner;
}

finish :: (owner: m.FrameOwner, draws: s64) {
    ok, error := m.end_mode_3d();
    check(ok && !error, error);
    _, error, ok = m.end_frame(owner);
    check(ok && !error, error);
    check(m.frame_stats().native_draws == draws, tprint("expected % draws, got %", draws, m.frame_stats().native_draws));
}

draw_panel :: (mesh: m.Mesh, reference: *m.Texture2D, panel: m.Mesh_Instance) {
    ok: bool;
    error: string;
    if reference ok, error = m.draw_mesh(mesh, reference.*, panel.transform, panel.tint);
    else ok, error = m.draw_mesh(mesh, transform = panel.transform, tint = panel.tint);
    check(ok && !error, error);
}

draw_group :: (mesh: m.Mesh, reference: *m.Texture2D, copies: [] m.Mesh_Instance, culled: bool) {
    textured: (m.Mesh, m.Texture2D, [] m.Mesh_Instance) -> bool, string = m.draw_mesh_instances;
    solid: (m.Mesh, [] m.Mesh_Instance) -> bool, string = m.draw_mesh_instances;
    if culled {
        textured = m.draw_mesh_instances_in_view;
        solid = m.draw_mesh_instances_in_view;
    }
    ok: bool;
    error: string;
    if reference ok, error = textured(mesh, reference.*, copies);
    else ok, error = solid(mesh, copies);
    check(ok && !error, error);
}

scene :: (mesh: m.Mesh, reference: *m.Texture2D, culled: bool) {
    draw_panel(mesh, reference, panel(64, 64, 16, MAGENTA, 64));
    draw_panel(mesh, reference, panel(64, 64, 16, BLUE, 64));
    draw_panel(mesh, reference, panel(80, 64, 8, GREEN));
    reflected := panel(152, 64, 8, MAGENTA);
    reflected.transform.x_axis.x = -reflected.transform.x_axis.x;
    draw_panel(mesh, reference, reflected);

    ok, error := m.draw_triangle_3d(.{-24, 56, -128}, .{-8, 56, -128}, .{-8, 72, -128}, GOLD);
    check(ok && !error, error);
    ok, error = m.draw_triangle_3d(.{-24, 56, -128}, .{-8, 72, -128}, .{-24, 72, -128}, GOLD);
    check(ok && !error, error);
    draw_panel(mesh, reference, panel(112, 64, 8, MAGENTA, 256));

    camera := CAMERA;
    camera.position = .{-64, -64, 128};
    camera.target = .{-64, -64, 127};
    ok, error = m.end_mode_3d();
    check(ok && !error, error);
    ok, error = m.begin_mode_3d(camera);
    check(ok && !error, error);
    if reference ok, error = m.draw_mesh(mesh, reference.*);
    else ok, error = m.draw_mesh(mesh);
    check(ok && !error, error);
    ok, error = m.end_mode_3d();
    check(ok && !error, error);
    ok, error = m.begin_mode_3d(CAMERA);
    check(ok && !error, error);

    copies: [2050] m.Mesh_Instance;
    outside := panel(1024, 152, 8, MAGENTA);
    step := ifx culled then 2 else 1;
    for group: 0..2 {
        count := 1023 + group;
        x := cast(float32) (48 + group * 80);
        first := panel(x, 152, 8, TEAL);
        for i: 0..count-1 {
            copies[step*i] = first;
            if culled copies[step*i+1] = outside;
        }
        copies[step*(count-1)] = panel(x+8, 152, 8, PURPLE, 256);
        group_copies: [] m.Mesh_Instance = .{step*count, copies.data};
        draw_group(mesh, reference, group_copies, culled);
    }
    if culled draw_group(mesh, reference, m.Mesh_Instance.[outside, outside, outside], culled);
    draw_group(mesh, reference, .{}, culled);
}

reject_bad_draws :: (mesh: m.Mesh, stale: m.Texture2D) {
    visible := panel(128, 208, 20, MAGENTA);
    bad: [1025] m.Mesh_Instance;
    for *item: bad item.* = visible;
    forged := m.Texture2D.{id = stale.id + 1, width = 1, height = 1};
    values := m.Texture2D.[.{}, stale, forged, .{id = 0xffffffffffffffff}];
    for texture: values {
        ok, error := m.draw_mesh(mesh, texture = texture, transform = visible.transform, tint = visible.tint);
        reject(ok, error, "live texture");
        ok, error = m.draw_mesh_instances(mesh, texture, bad);
        reject(ok, error, "live texture");
        ok, error = m.draw_mesh_instances_in_view(mesh, texture, .{});
        reject(ok, error, "live texture");
        check(!m.unload_texture(texture), "invalid texture cannot be released");
    }

    ok, error := m.draw_mesh(mesh, .{});
    reject(ok, error, "live texture");
    ok, error = m.draw_mesh(mesh, .{}, tint = MAGENTA);
    reject(ok, error, "live texture");
    typed_scalar: (m.Mesh, m.Texture2D, m.Transform3, m.Color) -> bool, string = m.draw_mesh;
    ok, error = typed_scalar(mesh, m.Texture2D.{}, visible.transform, visible.tint);
    reject(ok, error, "live texture");

    bad[1024].tint.a = 127;
    bad[1024].transform.offset.z = 32;
    ok, error = m.draw_mesh(mesh, transform = visible.transform, tint = bad[1024].tint);
    reject(ok, error, "opaque tint");
    ok, error = m.draw_mesh_instances(mesh, instances = bad);
    reject(ok, error, "opaque tint");
    ok, error = m.draw_mesh_instances_in_view(mesh, instances = bad);
    reject(ok, error, "opaque tint");

    ok, error = m.draw_mesh(m.Mesh.{}, transform = visible.transform);
    reject(ok, error, "live mesh");
    ok, error = m.draw_mesh_instances(mesh, instances = .{count = 1});
    reject(ok, error, "valid mesh instance array");
    ok, error = m.draw_mesh_instances_in_view(mesh, instances = .{count = -1, data = bad.data});
    reject(ok, error, "valid mesh instance array");
}

full_view :: (mesh: m.Mesh, tint: m.Color) {
    draw: (m.Mesh, m.Transform3, m.Color) -> bool, string = m.draw_mesh;
    transform := m.Transform3.{x_axis = .{16, 0, 0}, y_axis = .{0, 16, 0}, offset = .{0, 0, -4}};
    ok, error := draw(mesh, transform, tint);
    check(ok && !error, error);
}

resize :: (title: string) {
    hwnd := Win.FindWindowA(null, temp_c_string(title));
    pid: u32;
    check(hwnd && Win.GetWindowThreadProcessId(hwnd, *pid) && pid == Win.GetCurrentProcessId(), "own fixture window");
    client, outer: Win.RECT;
    check(Win.GetClientRect(hwnd, *client) && Win.GetWindowRect(hwnd, *outer), "measure window");
    check(Win.SetWindowPos(hwnd, null, 0, 0, RESIZED_WIDTH + outer.right - outer.left - client.right,
                          RESIZED_HEIGHT + outer.bottom - outer.top - client.bottom,
                          Win.SWP_NOACTIVATE | Win.SWP_NOMOVE | Win.SWP_NOZORDER) != 0, "resize");
    deadline := Win.GetTickCount64() + 5000;
    while Win.GetTickCount64() < deadline {
        m.poll_input_events();
        width, height := m.get_render_width(), m.get_render_height();
        if width == RESIZED_WIDTH && height == RESIZED_HEIGHT return;
        sleep_milliseconds(1);
    }
    check(false, "resized drawable");
}

visible :: (title: string, path: string, color: m.Color, width: u32 = WIDTH, height: u32 = HEIGHT) {
    info := m.renderer_info();
    check_renderer(DRAWING_RENDERER, info, log = false);
    check(info.width == width && info.height == height, "presented at expected extent");
    check(capture.check_clear(title, path, rgb(color)), path);
}

failure :: (title: string, output: string, mesh: m.Mesh, diagnostic: string, shader: string) {
    owner := begin_view();
    full_view(mesh, MAGENTA);
    ok, error := m.end_mode_3d();
    check(ok && !error, error);
    print("BEGIN failed presentation\n");
    _, error, ok = m.end_frame(owner);
    print("END failed presentation\n");
    reject(ok, error, diagnostic);
    check(m.frame_stats().native_draws == 0, "failed presentation recorded no draws");
    ok, error = m.cancel_frame(owner);
    reject(ok, error, "no active frame");

    retry_mesh := mesh;
    if shader {
        check(Win.MoveFileA(temp_c_string(tprint("%.held", shader)), temp_c_string(shader)) != 0, "restore shader");
    } else {
        check(!m.renderer_info().active, "failed upload reset renderer");
        retry_mesh = make_mesh();
    }

    retry := begin_view();
    if !shader {
        ok, error = m.draw_mesh(mesh);
        reject(ok, error, "live mesh");
    }
    full_view(retry_mesh, TEAL);
    print("BEGIN retry\n");
    finish(retry, 1);
    visible(title, tprint("%/failure-retry.bmp", output), TEAL);
    check(m.release_mesh(retry_mesh), "release frame mesh");
}

expected_mixed :: (x: s64, y: s64) -> [3] u8 {
    if 48 <= y && y < 80 {
        if 48 <= x && x < 80 return rgb(BLUE);
        if 112 <= x && x < 144 return rgb(TEAL);
        if 176 <= x && x < 208 return rgb(GOLD);
    }
    return rgb(BACKGROUND);
}

mixed_textures :: (title: string, output: string, mesh: m.Mesh) {
    colors := m.Color.[BLUE, GOLD];
    images: [2] m.Texture2D;
    for color, index: colors {
        error: string;
        images[index], error = m.load_texture_from_image(.{data = u8.[color.r, color.g, color.b, 255], width = 1, height = 1});
        check(images[index].id != 0 && !error, error);
    }
    owner := begin_view();
    draw_panel(mesh, *images[0], panel(64, 64, 16, WHITE));
    draw_panel(mesh, null, panel(128, 64, 16, TEAL));
    draw_panel(mesh, *images[1], panel(192, 64, 16, WHITE));
    for images check(m.unload_texture(it), "release queued mixed texture");
    print("BEGIN mixed textures\n");
    finish(owner, 3);
    check(capture.check_image(title, tprint("%/mixed.bmp", output), WIDTH, HEIGHT, expected_mixed), "solid between textures");
}

verify_scene :: (title: string, output: string, mesh: m.Mesh) {
    white, error := m.load_texture_from_image(.{data = u8.[255, 255, 255, 255], width = 1, height = 1});
    check(white.id != 0 && !error, error);
    reference := begin_view();
    scene(mesh, *white, culled = false);
    check(m.unload_texture(white), "release queued reference texture");
    print("BEGIN explicit reference\n");
    finish(reference, 11);
    check(capture.check_image(title, tprint("%/reference.bmp", output), WIDTH, HEIGHT, expected_scene), "explicit white");
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    print("BEGIN cancel before first solid\n");
    cancelled := begin_view();
    full_view(mesh, MAGENTA);
    ok, reason := m.cancel_frame(cancelled);
    check(ok && !reason && m.frame_stats().native_draws == 0, "cancel without submission");
    check(capture.check_image(title, tprint("%/after-cancel.bmp", output), WIDTH, HEIGHT, expected_scene), "last frame survives cancel");
    print("END cancel before first solid\n");

    for culled: bool.[false, true] {
        owner := begin_view();
        if culled reject_bad_draws(mesh, white);
        scene(mesh, null, culled);
        print("BEGIN solid scene culled %\n", culled);
        finish(owner, 11);
        name := ifx culled then "culled" else "solid";
        check(capture.check_image(title, tprint("%/%.bmp", output, name), WIDTH, HEIGHT, expected_scene), name);
    }
    mixed_textures(title, output, mesh);

    resize(title);
    for color, index: m.Color.[TEAL, GOLD] {
        resized := begin_view();
        full_view(mesh, color);
        print("BEGIN resized frame %\n", index);
        finish(resized, 1);
        visible(title, tprint("%/resized-%.bmp", output, index), color, RESIZED_WIDTH, RESIZED_HEIGHT);
    }
    check(m.release_mesh(mesh), "release before close");
    print("BEGIN restart\n");
    m.close_window();
    check(!m.renderer_info().active, "renderer stopped");
    open(title);
    replacement := make_mesh();
    restarted := begin_view();
    ok, reason = m.draw_mesh(mesh);
    reject(ok, reason, "live mesh");
    full_view(replacement, BLUE);
    print("BEGIN restarted frame\n");
    finish(restarted, 1);
    visible(title, tprint("%/restarted.bmp", output), BLUE);
    check(m.release_mesh(replacement), "release restarted mesh");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2 || args.count == 3 || args.count == 4,
          "usage: solid_mesh.exe OUTPUT_DIRECTORY [EXPECTED_ERROR [HELD_SHADER_PATH_WITHOUT_SUFFIX]]");
    title := sprint("mrknlib solid meshes %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    open(title);
    print("ready %\n", title);
    mesh := make_mesh();
    if args.count == 2 verify_scene(title, args[1], mesh);
    else failure(title, args[1], mesh, args[2], ifx args.count == 4 then args[3] else "");
    m.close_window();
    check(!m.renderer_info().active && m.window_should_close(), "window and renderer close");
    print("PASS % solid mesh checks\n", renderer_protocol_backend(DRAWING_RENDERER));
}
