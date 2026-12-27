#import "Basic";
#import "String";
#import "Hash";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "mesh_shared.jai";
#load "large_mesh_scene.jai";

WARMUP :: 30;
SAMPLES :: 120;

Sample :: struct {
    frame_ticks, submission_ticks, native_draws: s64;
    foreground: bool;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

ticks :: () -> s64 {
    now: s64;
    check(Win.QueryPerformanceCounter(*now) != 0, "read performance counter");
    return now;
}

describe :: (name: string, source: *Mesh_Source, camera: [12] float32) {
    lo := source.vertices[0].position;
    hi := lo;
    for vertex: source.vertices {
        p := vertex.position;
        lo = .{min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z)};
        hi = .{max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z)};
    }
    vertex_bytes := source.vertices.count * size_of(Mesh_Vertex);
    index_bytes := source.indices.count * size_of(u32);
    print("scene % width % height % vertices % indices % triangles %\n", name, WIDTH, HEIGHT,
          source.vertices.count, source.indices.count, source.indices.count / 3);
    print("bytes vertices % indices % rgba %\n", vertex_bytes, index_bytes, source.pixels.count);
    print("bounds % % camera %\n", lo, hi, camera);
    print("fnv1a64 vertices % indices % rgba % camera %\n",
          fnv1a_hash(source.vertices.data, vertex_bytes), fnv1a_hash(source.indices.data, index_bytes),
          fnv1a_hash(source.pixels.data, source.pixels.count), fnv1a_hash(camera.data, size_of(type_of(camera))));
}

render :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, camera: mrknlib.Camera3D,
           background: mrknlib.Color, backend: mrknlib.RendererInfo) -> Sample {
    reset_temporary_storage();
    mrknlib.poll_input_events();
    check(!mrknlib.window_should_close(), "window closed during run");
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    dw, dh := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(w == WIDTH && h == HEIGHT && dw == w && dh == h, "wrong window or drawable size");
    owner: u32;
    Win.GetWindowThreadProcessId(Win.GetForegroundWindow(), *owner);
    foreground := owner == Win.GetCurrentProcessId();

    material := showing(texture);
    start := ticks();
    frame, error := mrknlib.begin_frame(background);
    check(frame.status == .READY && !error, error);
    submit := ticks();
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(camera);
    check(ok && !error, error);
    ok, error = mrknlib.draw_mesh(mesh, material, mrknlib.matrix_identity());
    check(ok && !error, error);
    ok, error = mrknlib.end_mode_3d();
    submitted := ticks();
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(frame);
    finish := ticks();
    check(ok && !error, error);

    draws := mrknlib.frame_stats().native_draws;
    check(draws == 1 && same_renderer(mrknlib.renderer_info(), backend), "expected one draw with the original renderer");
    check(start <= submit && submit <= submitted && submitted <= finish && finish > start, "invalid frame timestamps");
    return .{finish - start, submitted - submit, draws, foreground};
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    usage :: "usage: large_mesh.exe describe|time small|large OR check small|large OUTPUT_DIRECTORY";
    check(args.count >= 3, usage);
    name := args[2];
    check(name == "large" || name == "small", usage);
    timed := args[1] == "time";
    inspect := args[1] == "check";
    check(((timed || args[1] == "describe") && args.count == 3) ||
          (inspect && args.count == 4 && args[3].count), usage);
    if timed {
        check(!Win.GetEnvironmentVariableA("VK_INSTANCE_LAYERS", null, 0), "clear VK_INSTANCE_LAYERS before timing");
        check(!Win.GetEnvironmentVariableA("MRKN_D3D12_DEBUG", null, 0), "clear MRKN_D3D12_DEBUG before timing");
    }
    frequency: s64;
    check(Win.QueryPerformanceFrequency(*frequency) != 0 && frequency > 0, "read performance counter frequency");
    camera := CAMERA;
    start := ticks();
    source := make_grid(ifx name == "large" then LARGE else SMALL);
    generated := ticks();
    describe(name, *source, camera_numbers(camera, CLIP_NEAR, CLIP_FAR));
    if args[1] == "describe" {
        free(source.vertices.data);
        free(source.indices.data);
        return;
    }

    title := sprint("mrknlib grid %", Win.GetCurrentProcessId());
    defer free(title);
    window_start := ticks();
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    mrknlib.set_exit_key(.NULL);
    check(mrknlib.set_clip_planes(CLIP_NEAR, CLIP_FAR), "set clip planes");
    texture_start := ticks();
    texture, texture_error := clamped_texture(3, 2, source.pixels);
    texture_end := ticks();
    memset(source.pixels.data, 0, source.pixels.count);
    check(texture.id && !texture_error, texture_error);
    mesh := arrays_from(source.vertices, source.indices);
    mesh_start := ticks();
    uploaded, mesh_error := mrknlib.upload_mesh(*mesh, false);
    mesh_end := ticks();
    vertex_bytes := source.vertices.count * size_of(Mesh_Vertex);
    index_bytes := source.indices.count * size_of(u32);
    memset(source.vertices.data, 0, vertex_bytes);
    memset(source.indices.data, 0, index_bytes);
    print("overwritten_fnv1a64 vertices % indices % rgba %\n",
          fnv1a_hash(source.vertices.data, vertex_bytes), fnv1a_hash(source.indices.data, index_bytes),
          fnv1a_hash(source.pixels.data, source.pixels.count));
    free_vertices(*mesh);
    free(source.vertices.data);
    free(source.indices.data);
    check(uploaded && mesh.id && !mesh_error, mesh_error);
    backend := mrknlib.renderer_info();
    backend.device_name = copy_string(backend.device_name);
    defer free(backend.device_name);
    check_renderer(DRAWING_RENDERER, backend, false);
    check(backend.width == WIDTH && backend.height == HEIGHT, mrknlib.renderer_description(backend));
    print("%\n", renderer_protocol(backend));
    log_renderer_runtime();
    print("setup_ticks generate % window % renderer_texture % mesh % frequency %\n",
          generated - start, texture_start - window_start, texture_end - texture_start, mesh_end - mesh_start, frequency);

    samples: [SAMPLES] Sample;
    if inspect {
        render(mesh, texture, camera, BACKGROUND, backend);
        first := tprint("%/%-1.bmp", args[3], name);
        check(capture.check_image(title, first, WIDTH, HEIGHT, expected_pixel), first);
        for 2..8 render(mesh, texture, camera, BACKGROUND, backend);
        render(mesh, texture, camera, LATER_BACKGROUND, backend);
        last := tprint("%/%-9.bmp", args[3], name);
        check(capture.check_image(title, last, WIDTH, HEIGHT, later_pixel), last);
    } else {
        for 1..WARMUP render(mesh, texture, camera, BACKGROUND, backend);
        for *sample: samples sample.* = render(mesh, texture, camera, BACKGROUND, backend);
    }
    memory: Win.PROCESS_MEMORY_COUNTERS;
    check(Win.K32GetProcessMemoryInfo(Win.GetCurrentProcess(), *memory, size_of(Win.PROCESS_MEMORY_COUNTERS)) != 0,
          "read process memory");
    check(mrknlib.unload_mesh(mesh) && mrknlib.unload_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("bytes working_set % peak_working_set %\n", memory.WorkingSetSize, memory.PeakWorkingSetSize);
    if timed {
        print("warmup % samples %\n", WARMUP, SAMPLES);
        print("frame,submission_ticks,frame_ticks,native_draws,foreground\n");
        for sample, i: samples print("%,%,%,%,%\n", i + 1, sample.submission_ticks, sample.frame_ticks,
                                    sample.native_draws, sample.foreground);
    } else print("PASS grid check %\n", name);
}
