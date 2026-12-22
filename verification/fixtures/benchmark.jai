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
    submissions, native_draws: s64;
    frame_ticks, submission_ticks: s64;
}

Run :: struct {
    round: s64;
    workload: Workload;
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
           objects: [] Object, backend: string) -> Sample {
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
    for *object, i: objects {
        ok, error = mrknlib.draw_mesh(mesh, texture, object.transform, object.tint);
        if !ok || error check(false, tprint("draw_mesh object % of % %", i + 1, objects.count, error));
        sample.submissions += 1;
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
    if sample.submissions != objects.count || sample.native_draws != objects.count {
        check(false, tprint("expected % objects, got % submissions and % native draws",
                            objects.count, sample.submissions, sample.native_draws));
    }
    return sample;
}

view_name :: (workload: Workload) -> string {
    return ifx workload.sparse then "sparse" else "full";
}

write_csv :: (runs: [] Run, frequency: s64, backend: string) {
    quoted, _ := replace(backend, "\"", "\"\"");
    defer free(quoted);
    print("round,objects,view,visible,frame,submissions,native_draws,frame_ticks,submission_ticks,frequency,width,height,seed,warmup,backend\n");
    for *run: runs {
        for sample, i: run.samples {
            print("%,%,%,%,%,%,%,%,%,%,%,%,%,%,\"%\"\n",
                  run.round, run.workload.count, view_name(run.workload), run.visible, i + 1,
                  sample.submissions, sample.native_draws, sample.frame_ticks, sample.submission_ticks,
                  frequency, WIDTH, HEIGHT, SEED, WARMUP, quoted);
        }
    }
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    timed := args.count == 2 && args[1] == "time";
    trace := args.count == 2 && args[1] == "trace";
    check(timed || trace || (args.count == 3 && args[1] == "check" && args[2].count > 0),
          "usage: benchmark.exe time | trace | check OUTPUT_DIRECTORY");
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

    runs: [ROUNDS * WORKLOADS.count] Run;
    for *run, i: runs {
        run.round = 1 + i / WORKLOADS.count;
        index := i % WORKLOADS.count;
        if run.round % 2 == 0 index = WORKLOADS.count - 1 - index;
        run.workload = WORKLOADS[index];
        objects := NewArray(run.workload.count, Object);
        defer free(objects.data);
        camera, visible := set_scene(objects, run.workload.sparse);
        run.visible = visible;
        if timed {
            for 1..WARMUP render(mesh, texture, camera, objects, backend);
            for *sample: run.samples sample.* = render(mesh, texture, camera, objects, backend);
        } else {
            sample := render(mesh, texture, camera, objects, backend);
            view := view_name(run.workload);
            print("% % visible % submissions % native draws %\n", objects.count, view,
                  visible, sample.submissions, sample.native_draws);
            if trace break;
            file := tprint("%/%-%.bmp", args[2], objects.count, view);
            check(capture.check_image(title, file, WIDTH, HEIGHT, expected_pixel), file);
            if index == WORKLOADS.count - 1 break;
        }
    }

    check(mrknlib.release_mesh(mesh) && mrknlib.release_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info() && mrknlib.window_should_close(), "window and renderer close");
    if timed write_csv(runs, frequency, backend);
    else print("PASS benchmark %\n", args[1]);
}
