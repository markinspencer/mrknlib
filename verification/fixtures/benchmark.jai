#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "benchmark_scene.jai";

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

Run :: struct {
    round: s64;
    workload: Workload;
    instanced: bool;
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

render :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture, camera: mrknlib.Camera3,
           objects: [] mrknlib.Mesh_Instance, backend: string, instanced: bool) -> Sample {
    reset_temporary_storage();
    mrknlib.poll_events();
    check(!mrknlib.window_should_close(), "window closed during run");
    w, h := mrknlib.window_size();
    dw, dh := mrknlib.drawable_size();
    if w != WIDTH || h != HEIGHT || dw != w || dh != h {
        check(false, tprint("expected %x%, logical %x% drawable %x%", WIDTH, HEIGHT, w, h, dw, dh));
    }

    sample: Sample;
    start := ticks();
    ok, error := mrknlib.begin_frame(BACKGROUND);
    if !ok || error check(false, tprint("begin_frame %", error));
    submit := ticks();
    ok, error = mrknlib.begin_3d(camera);
    check(ok && !error, error);
    if instanced {
        ok, error = mrknlib.draw_mesh_instances(mesh, texture, objects);
        check(ok && !error, error);
        sample.submissions = 1;
        sample.accepted = objects.count;
    } else {
        for *object, i: objects {
            ok, error = mrknlib.draw_mesh(mesh, texture, object.transform, object.tint);
            if !ok || error check(false, tprint("draw_mesh object % of % %", i + 1, objects.count, error));
            sample.submissions += 1;
        }
        sample.accepted = sample.submissions;
    }
    ok, error = mrknlib.end_3d();
    submitted := ticks();
    check(ok && !error, error);
    ok, error = mrknlib.end_frame();
    finish := ticks();
    if !ok || error check(false, tprint("end_frame %", error));

    sample.frame_ticks = finish - start;
    sample.submission_ticks = submitted - submit;
    sample.native_draws = mrknlib.frame_stats().native_draws;
    check(start <= submit && submit < submitted && submitted <= finish, "invalid frame timestamps");
    check(mrknlib.renderer_info() == backend, "renderer or swapchain size changed during run");
    draws := ifx instanced then (objects.count + 1023) / 1024 else objects.count;
    if sample.accepted != objects.count || sample.native_draws != draws {
        check(false, tprint("expected % objects in % draws, got % accepted in % draws",
                            objects.count, draws, sample.accepted, sample.native_draws));
    }
    return sample;
}

view_name :: (workload: Workload) -> string {
    return ifx workload.sparse then "sparse" else "full";
}

path_name :: (instanced: bool) -> string {
    return ifx instanced then "instanced" else "reference";
}

write_csv :: (runs: [] Run, frequency: s64, backend: string, paired: bool) {
    quoted, _ := replace(backend, "\"", "\"\"");
    defer free(quoted);
    if paired print("path,accepted,");
    print("round,objects,view,visible,frame,submissions,native_draws,frame_ticks,submission_ticks,frequency,width,height,seed,warmup,backend\n");
    for *run: runs {
        for sample, i: run.samples {
            if paired print("%,%,", path_name(run.instanced), sample.accepted);
            print("%,%,%,%,%,%,%,%,%,%,%,%,%,%,\"%\"\n",
                  run.round, run.workload.count, view_name(run.workload), run.visible, i + 1,
                  sample.submissions, sample.native_draws, sample.frame_ticks, sample.submission_ticks,
                  frequency, WIDTH, HEIGHT, SEED, WARMUP, quoted);
        }
    }
}

measure :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture, backend: string,
            paired: bool, instanced_first: bool) -> [] Run {
    paths := ifx paired then 2 else 1;
    runs := NewArray(ROUNDS * WORKLOADS.count * paths, Run);
    next := 0;
    for round: 1..ROUNDS {
        for i: 0..WORKLOADS.count-1 {
            index := ifx round % 2 then i else WORKLOADS.count - 1 - i;
            workload := WORKLOADS[index];
            objects := NewArray(workload.count, mrknlib.Mesh_Instance);
            defer free(objects.data);
            camera, visible := set_scene(objects, workload.sparse);
            instanced := paired && instanced_first;
            for 1..paths {
                run := *runs[next];
                next += 1;
                run.round = round;
                run.workload = workload;
                run.visible = visible;
                run.instanced = instanced;
                for 1..WARMUP render(mesh, texture, camera, objects, backend, instanced);
                for *sample: run.samples sample.* = render(mesh, texture, camera, objects, backend, instanced);
                instanced = !instanced;
            }
        }
        instanced_first = !instanced_first;
    }
    return runs;
}

inspect :: (workload: Workload, mesh: mrknlib.Mesh, texture: mrknlib.Texture, backend: string,
            instanced: bool, title: string, directory: string) {
    objects := NewArray(workload.count, mrknlib.Mesh_Instance);
    defer free(objects.data);
    camera, visible := set_scene(objects, workload.sparse);
    sample := render(mesh, texture, camera, objects, backend, instanced);
    view := view_name(workload);
    print("% % % visible % submissions % accepted % native draws %\n", objects.count, view,
          path_name(instanced), visible, sample.submissions, sample.accepted, sample.native_draws);
    if directory {
        prefix := ifx instanced then "instanced-" else "";
        file := tprint("%/%%-%.bmp", directory, prefix, objects.count, view);
        check(capture.check_image(title, file, WIDTH, HEIGHT, expected_pixel), file);
    }
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    option := ifx args.count == 3 then args[2] else "";
    paired := args.count == 3 && args[1] == "pair" && (option == "reference" || option == "instanced");
    timed := paired || (args.count == 2 && args[1] == "time");
    trace := args.count >= 2 && args[1] == "trace" &&
             (args.count == 2 || option == "1000" || option == "instanced");
    capture_images := (args.count == 3 || (args.count == 4 && args[3] == "instanced")) &&
                      args[1] == "check" && args[2].count > 0;
    check(timed || trace || capture_images,
          "usage: benchmark.exe time | pair reference|instanced | trace [1000|instanced] | check OUTPUT_DIRECTORY [instanced]");
    instanced := ifx capture_images then args.count == 4 else option == "instanced";
    if timed {
        check(!Win.GetEnvironmentVariableA("VK_INSTANCE_LAYERS", null, 0),
              "clear VK_INSTANCE_LAYERS before timing");
    }
    frequency: s64;
    check(Win.QueryPerformanceFrequency(*frequency) != 0 && frequency > 0, "read performance counter frequency");

    title := sprint("mrknlib benchmark %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := mrknlib.open_window(title, WIDTH, HEIGHT);
    check(ok && !error, error);
    mesh, mesh_error := mrknlib.create_mesh(VERTICES, INDICES);
    check(mesh.id && !mesh_error, mesh_error);
    texture, texture_error := mrknlib.create_texture(2, 2, PIXELS);
    check(texture.id && !texture_error, texture_error);
    backend := sprint("%", mrknlib.renderer_info());
    defer free(backend);
    check(begins_with(backend, "Vulkan ") && ends_with(backend, tprint(" %x%", WIDTH, HEIGHT)),
          tprint("unexpected renderer %", backend));
    if !timed print("% seed %\n", backend, SEED);

    runs: [] Run;
    if timed {
        runs = measure(mesh, texture, backend, paired, instanced);
    } else if trace && !instanced {
        count := ifx args.count == 2 then 100 else 1000;
        inspect(.{count, false}, mesh, texture, backend, false, title, "");
    } else {
        directory := ifx trace then "" else args[2];
        for workload: WORKLOADS inspect(workload, mesh, texture, backend, instanced, title, directory);
        if instanced {
            for count: 1023..1025 inspect(.{count, false}, mesh, texture, backend, true, title, directory);
        }
    }

    check(mrknlib.release_mesh(mesh) && mrknlib.release_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info() && mrknlib.window_should_close(), "window and renderer close");
    if timed {
        write_csv(runs, frequency, backend, paired);
        free(runs.data);
    } else print("PASS benchmark %\n", args[1]);
}
