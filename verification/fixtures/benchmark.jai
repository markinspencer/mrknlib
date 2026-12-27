#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";
#load "benchmark_scene.jai";
#load "mesh_shared.jai";

ROUNDS :: 3;
WARMUP :: 15;
SAMPLES :: 90;

Workload :: struct {
    count: s64;
    sparse: bool;
}

WORKLOADS :: Workload.[
    .{100, false},   .{100, true},
    .{1000, false},  .{1000, true},
    .{10000, false}, .{10000, true}
];

Sample :: struct {
    submissions, accepted, native_draws: s64;
    frame_ticks, submission_ticks: s64;
}

Draw_Path :: enum { REFERENCE; INSTANCED; CULLED; }

Run :: struct {
    round: s64;
    workload: Workload;
    path: Draw_Path;
    visible: s64;
    samples: [SAMPLES] Sample;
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

Copies :: struct {
    transforms: [] mrknlib.Matrix;
    tints: [] mrknlib.Color;
}

copies_of :: (objects: [] mrknlib.Mesh_Instance) -> Copies {
    copies := Copies.{NewArray(objects.count, mrknlib.Matrix), NewArray(objects.count, mrknlib.Color)};
    for objects copies.transforms[it_index], copies.tints[it_index] = matrix_of(it.transform), it.tint;
    return copies;
}

free_copies :: (copies: Copies) {
    free(copies.transforms.data);
    free(copies.tints.data);
}

render :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, camera: mrknlib.Camera3D,
           objects: Copies, backend: mrknlib.RendererInfo, path: Draw_Path, visible: s64) -> Sample {
    reset_temporary_storage();
    mrknlib.poll_input_events();
    check(!mrknlib.window_should_close(), "window closed during run");
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    dw, dh := mrknlib.get_render_width(), mrknlib.get_render_height();
    if w != WIDTH || h != HEIGHT || dw != w || dh != h {
        check(false, tprint("expected %x%, logical %x% drawable %x%", WIDTH, HEIGHT, w, h, dw, dh));
    }

    sample: Sample;
    count := objects.transforms.count;
    material := showing(texture);
    start := ticks();
    owner, error := mrknlib.begin_frame(BACKGROUND);
    if owner.status != .READY || error check(false, tprint("begin_frame %", error));
    submit := ticks();
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(camera);
    check(ok && !error, error);
    if path != .REFERENCE {
        ok, error = mrknlib.draw_mesh_instanced(mesh, material, objects.transforms, objects.tints, cull = path == .CULLED);
        check(ok && !error, error);
        sample.submissions = 1;
        sample.accepted = count;
    } else {
        for * transform, i: objects.transforms {
            material.maps[0].color = objects.tints[i];
            ok, error = mrknlib.draw_mesh(mesh, material, transform.*);
            if !ok || error check(false, tprint("draw_mesh object % of % %", i + 1, count, error));
            sample.submissions += 1;
        }
        sample.accepted = sample.submissions;
    }
    ok, error = mrknlib.end_mode_3d();
    submitted := ticks();
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(owner);
    finish := ticks();
    if !ok || error check(false, tprint("end_frame %", error));

    sample.frame_ticks = finish - start;
    sample.submission_ticks = submitted - submit;
    sample.native_draws = mrknlib.frame_stats().native_draws;
    check(start <= submit && submit < submitted && submitted <= finish, "invalid frame timestamps");
    check(same_renderer(mrknlib.renderer_info(), backend), "renderer or swapchain size changed during run");
    retained := ifx path == .CULLED then visible else count;
    draws := ifx path == .REFERENCE then count else (retained + 1023) / 1024;
    if sample.accepted != count || sample.native_draws != draws {
        check(false, tprint("expected % objects in % draws, got % accepted in % draws",
                            count, draws, sample.accepted, sample.native_draws));
    }
    return sample;
}

view_name :: (workload: Workload) -> string {
    return ifx workload.sparse then "sparse" else "full";
}

path_name :: (path: Draw_Path) -> string {
    if path == .REFERENCE return "reference";
    if path == .INSTANCED return "instanced";
    return "culled";
}

write_csv :: (runs: [] Run, frequency: s64, backend: string, paired: bool) {
    quoted, _ := replace(backend, "\"", "\"\"");
    defer free(quoted);
    if paired print("path,accepted,");
    print("round,objects,view,visible,frame,submissions,native_draws,frame_ticks,submission_ticks,frequency,width,height,seed,warmup,backend\n");
    for *run: runs {
        for sample, i: run.samples {
            if paired print("%,%,", path_name(run.path), sample.accepted);
            print("%,%,%,%,%,%,%,%,%,%,%,%,%,%,\"%\"\n",
                  run.round, run.workload.count, view_name(run.workload), run.visible, i + 1,
                  sample.submissions, sample.native_draws, sample.frame_ticks, sample.submission_ticks,
                  frequency, WIDTH, HEIGHT, SEED, WARMUP, quoted);
        }
    }
}

measure :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, backend: mrknlib.RendererInfo,
            paths: [] Draw_Path) -> [] Run {
    runs := NewArray(ROUNDS * WORKLOADS.count * paths.count, Run);
    next := 0;
    for round: 1..ROUNDS {
        for i: 0..WORKLOADS.count-1 {
            index := ifx round % 2 then i else WORKLOADS.count - 1 - i;
            workload := WORKLOADS[index];
            objects := NewArray(workload.count, mrknlib.Mesh_Instance);
            defer free(objects.data);
            camera, visible := set_scene(objects, workload.sparse);
            copies := copies_of(objects);
            defer free_copies(copies);
            for j: 0..paths.count-1 {
                path := paths[ifx round % 2 then j else paths.count - 1 - j];
                run := *runs[next];
                next += 1;
                run.round = round;
                run.workload = workload;
                run.visible = visible;
                run.path = path;
                for 1..WARMUP render(mesh, texture, camera, copies, backend, path, visible);
                for *sample: run.samples sample.* = render(mesh, texture, camera, copies, backend, path, visible);
            }
        }
    }
    return runs;
}

inspect :: (workload: Workload, mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, backend: mrknlib.RendererInfo,
            path: Draw_Path, title: string, directory: string) {
    objects := NewArray(workload.count, mrknlib.Mesh_Instance);
    defer free(objects.data);
    camera, visible := set_scene(objects, workload.sparse);
    copies := copies_of(objects);
    defer free_copies(copies);
    sample := render(mesh, texture, camera, copies, backend, path, visible);
    view := view_name(workload);
    print("% % % visible % submissions % accepted % native draws %\n", objects.count, view,
          path_name(path), visible, sample.submissions, sample.accepted, sample.native_draws);
    if directory {
        prefix := ifx path == .REFERENCE then "" else tprint("%-", path_name(path));
        file := tprint("%/%%-%.bmp", directory, prefix, objects.count, view);
        check(capture.check_image(title, file, WIDTH, HEIGHT, expected_pixel), file);
    }
}

requested_paths :: (args: [] string) -> [] Draw_Path {
    if args.count < 2 return .[];
    command := args[1];
    if command == "time" && args.count == 2 return Draw_Path.[.REFERENCE];
    if command == "pair" && args.count == 3 {
        if args[2] == "reference" return Draw_Path.[.REFERENCE, .INSTANCED];
        if args[2] == "instanced" return Draw_Path.[.INSTANCED, .REFERENCE];
    }
    if command == "visibility" && args.count == 3 {
        if args[2] == "instanced" return Draw_Path.[.INSTANCED, .CULLED];
        if args[2] == "culled" return Draw_Path.[.CULLED, .INSTANCED];
    }
    if command == "trace" || (command == "check" && args.count >= 3 && args[2].count) {
        option := ifx command == "trace" then 2 else 3;
        if args.count == option return Draw_Path.[.REFERENCE];
        if args.count == option + 1 {
            if command == "trace" && args[option] == "1000" return Draw_Path.[.REFERENCE];
            if args[option] == "instanced" return Draw_Path.[.INSTANCED];
            if args[option] == "culled" return Draw_Path.[.CULLED];
        }
    }
    return .[];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    paths := requested_paths(args);
    check(paths.count > 0,
          "usage: benchmark.exe time | pair reference|instanced | visibility instanced|culled | trace [1000|instanced|culled] | check OUTPUT_DIRECTORY [instanced|culled]");
    timed := args[1] == "time" || paths.count == 2;
    trace := args[1] == "trace";
    path := paths[0];
    if timed {
        check(!Win.GetEnvironmentVariableA("VK_INSTANCE_LAYERS", null, 0),
              "clear VK_INSTANCE_LAYERS before timing");
        check(!Win.GetEnvironmentVariableA("MRKN_D3D12_DEBUG", null, 0),
              "clear MRKN_D3D12_DEBUG before timing");
    }
    frequency: s64;
    check(Win.QueryPerformanceFrequency(*frequency) != 0 && frequency > 0, "read performance counter frequency");

    title := sprint("mrknlib benchmark %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    check(mrknlib.set_clip_planes(CLIP_NEAR, CLIP_FAR), "set clip planes");
    mesh, mesh_error := mesh_from(VERTICES, INDICES);
    check(mesh.id && !mesh_error, mesh_error);
    texture, texture_error := mrknlib.load_texture_from_image(.{data = PIXELS, width = 2, height = 2});
    check(texture.id && !texture_error, texture_error);
    backend := mrknlib.renderer_info();
    backend.device_name = copy_string(backend.device_name);
    defer free(backend.device_name);
    check_renderer(DRAWING_RENDERER, backend, !timed);
    check(backend.width == WIDTH && backend.height == HEIGHT,
          tprint("unexpected renderer %", mrknlib.renderer_description(backend)));
    if !timed print("seed %\n", SEED);

    runs: [] Run;
    if timed {
        runs = measure(mesh, texture, backend, paths);
    } else if trace && path == .REFERENCE {
        count := ifx args.count == 2 then 100 else 1000;
        inspect(.{count, false}, mesh, texture, backend, path, title, "");
    } else {
        directory := ifx trace then "" else args[2];
        for workload: WORKLOADS inspect(workload, mesh, texture, backend, path, title, directory);
        if path != .REFERENCE {
            for count: 1023..1025 inspect(.{count, false}, mesh, texture, backend, path, title, directory);
        }
    }

    check(mrknlib.unload_mesh(mesh) && mrknlib.unload_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    if timed {
        write_csv(runs, frequency, renderer_protocol(backend), paths.count == 2);
        free(runs.data);
    } else print("PASS benchmark %\n", args[1]);
}
