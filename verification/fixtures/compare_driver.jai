#load "compare_identity.jai";

Benchmark_Hash :: #import "Hash";

Compare_Config :: struct {
    mode, nonce, output, selection: string;
    warmup, count: s64;
    reverse: bool;
}

Clock_Bounds :: struct {
    start, cpu_start, cpu_end, finish: s64;
}

Wait_Bounds :: struct {
    start, finish: s64;
}

Block_End :: struct {
    finish: s64;
    wait: Wait_Bounds;
}

compare_clock: Clock_Bounds;

Compare_Frame :: struct {
    frame, cpu, drain, submitted, completed, drains: s64;
    foreground: bool;
    native: mrknlib.Bench_Frame;
    clock: Clock_Bounds;
    wait: Wait_Bounds;
}

compare_config :: () -> Compare_Config {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 8, "usage: comparison MODE WARMUP SAMPLES NONCE OUTPUT WORKLOAD forward|reverse");
    config: Compare_Config;
    config.mode = args[1];
    check(config.mode == "check" || config.mode == "normal" || config.mode == "serialized" ||
          config.mode == "throughput", "unknown comparison mode");
    ok: bool;
    rest: string;
    config.warmup, ok, rest = string_to_int(args[2]);
    check(ok && !rest && config.warmup >= 1, "expected positive warmup count");
    config.count, ok, rest = string_to_int(args[3]);
    check(ok && !rest && config.count >= 1, "expected positive sample count");
    config.nonce = args[4];
    config.output = args[5];
    config.selection = args[6];
    check(args[7] == "forward" || args[7] == "reverse", "unknown case order");
    config.reverse = args[7] == "reverse";
    mrknlib.bench_state().unpaced = config.mode == "serialized" || config.mode == "throughput";
    mrknlib.bench_state().trace_draws = config.mode == "check";
    print("RUN\t3\t%\t%\t%\t%\t%\t%\n", BENCH_IDENTITY, config.nonce, config.mode,
          config.warmup, config.count, Win.GetCurrentProcessId());
    return config;
}

foreground :: () -> bool {
    owner: u32;
    Win.GetWindowThreadProcessId(Win.GetForegroundWindow(), *owner);
    return owner == Win.GetCurrentProcessId();
}

compare_open :: (config: Compare_Config) -> string {
    prefix := ifx config.mode == "normal" then "mrknlib comparison" else "mrknlib benchmark evidence";
    title := sprint("% %", prefix, Win.GetCurrentProcessId());
    activate := ifx config.mode == "normal" then "1" else "0";
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", temp_c_string(activate)) != 0,
          "set window activation hint");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    mrknlib.set_exit_key(.NULL);
    check(mrknlib.set_clip_planes(CLIP_NEAR, CLIP_FAR), "set clip planes");
    if config.mode == "normal" {
        deadline := Win.GetTickCount64() + 5000;
        while !foreground() && Win.GetTickCount64() < deadline {
            mrknlib.poll_input_events();
            sleep_milliseconds(10);
        }
        check(foreground(), "Missing foreground presentation. Focus the comparison window.");
    }
    return title;
}

compare_device :: () -> mrknlib.RendererInfo {
    renderer := mrknlib.renderer_info();
    check_renderer(DRAWING_RENDERER, renderer, false);
    probe := mrknlib.bench_state();
    check(probe.presentation && probe.buffers > 0, "missing native presentation settings");
    frequency: s64;
    check(Win.QueryPerformanceFrequency(*frequency) != 0 && frequency > 0, "read performance counter frequency");
    display, numerator, denominator := mrknlib.bench_display();
    check(display && numerator > 0 && denominator > 0, "missing active display and refresh rate");
    print("DEVICE\t%\t%\t%\t1\t%\t%\t%/%\n", renderer_protocol(renderer), probe.presentation, probe.buffers,
          frequency, display, numerator, denominator);
    return renderer;
}

compare_drain :: () -> Wait_Bounds {
    start := ticks();
    error := mrknlib.bench_drain();
    finish := ticks();
    check(!error, error);
    return .{start, finish};
}

end_comparison :: (mode: string) -> Block_End {
    end: Block_End;
    if mode == "throughput" end.wait = compare_drain();
    end.finish = ticks();
    if mode == "normal" end.wait = compare_drain();
    return end;
}

compare_case :: (name: string, fingerprint: string, image_count: s64) {
    print("CASE\t%\t%\t%\n", name, fingerprint, image_count);
}

record_frame :: (frame_ticks: s64, cpu_ticks: s64, serialized: bool) -> Compare_Frame {
    sample := Compare_Frame.{frame = frame_ticks, cpu = cpu_ticks, foreground = foreground()};
    probe := mrknlib.bench_state();
    sample.native = probe.frame;
    sample.clock = compare_clock;
    if serialized {
        sample.wait = compare_drain();
        sample.drain = sample.wait.finish - sample.wait.start;
    }
    check(sample.native.draws == mrknlib.frame_stats().native_draws, "native indexed work disagrees with frame counters");
    sample.submitted = probe.submitted;
    sample.completed = probe.completed;
    sample.drains = probe.drains;
    return sample;
}

write_case :: (start: s64, end: Block_End, samples: [] Compare_Frame) {
    for sample, i: samples {
        frame := sample.native;
        print("FRAME\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\n",
              i + 1, sample.frame, sample.cpu, frame.slot, frame.blocked, frame.acquire, frame.submit,
              frame.present, sample.drain, frame.draws, frame.instances, frame.indices, frame.signature,
              sample.submitted, sample.completed, sample.drains, sample.foreground);
        clock := sample.clock;
        print("CLOCK\t%\t%\t%\t%\t%\t%\n", clock.start, clock.cpu_start, clock.cpu_end, clock.finish,
              sample.wait.start, sample.wait.finish);
        api := frame.api;
        camera := Benchmark_Hash.fnv1a_hash(frame.camera.data, size_of([12] float32));
        print("API\t%\t%\t%\t%\t%\t%\t%\n",
              api.open_enter, api.open_exit, api.view_enter, api.view_exit, api.present_enter, api.present_exit, camera);
    }
    probe := mrknlib.bench_state();
    drain := ifx end.wait.finish <= end.finish then end.wait.finish - end.wait.start else 0;
    print("END\t%\t%\t%\t%\t%\t%\t%\t%\t%\n", end.finish - start, drain,
          probe.submitted, probe.completed, probe.drains, start, end.finish, end.wait.start, end.wait.finish);
}

write_setup :: (generation: s64, window: s64, texture: s64, upload: s64) {
    probe := mrknlib.bench_state();
    print("SETUP\t%\t%\t%\t%\t%\t%\n",
          generation, window, texture, upload, probe.uploads, probe.upload_bytes);
}

write_memory :: () {
    memory: Win.PROCESS_MEMORY_COUNTERS;
    check(Win.K32GetProcessMemoryInfo(Win.GetCurrentProcess(), *memory, size_of(Win.PROCESS_MEMORY_COUNTERS)) != 0,
          "read process memory");
    print("MEMORY\t%\t%\n", memory.WorkingSetSize, memory.PeakWorkingSetSize);
}
