#load "common.jai";
PICTURES :: #run option("pictures");
CPU :: #run option("speed");
GPU :: #run option("gpu");
#if RAY {
    #load "ray.jai";
} else {
    #load "mrkn.jai";
    #if CPU || GPU clock :: #import "speed_clock";
}
#load "scenes.jai";

SAMPLES :: 120;
WARMUP :: 30;

Frame :: struct {
    start, cpu: s64;
    cycles: u64;
}

present :: () {
    #if RAY EndDrawing();
    else accept(#code end_drawing());
}

process_cycles :: () -> u64 {
    value: u64;
    require(QueryProcessCycleTime(Win.GetCurrentProcess(), *value) != 0, "process cycles");
    return value;
}

cycles_per_second :: () -> u64 {
    best: u64;
    for 1..5 {
        before, after: u64;
        start := ticks();
        require(QueryThreadCycleTime(GetCurrentThread(), *before) != 0, "thread cycles");
        while ticks() - start < frequency / 500 {}
        require(QueryThreadCycleTime(GetCurrentThread(), *after) != 0, "thread cycles");
        elapsed := ticks() - start;
        best = max(best, (after - before) * cast(u64) frequency / cast(u64) elapsed);
    }
    require(best > 0, "thread cycle rate");
    return best;
}

measure :: (work: Work, game: bool) {
    frames: [SAMPLES] Frame;
    for count: int.[WARMUP, SAMPLES] {
        for i: 0..count-1 {
            reset_temporary_storage();
            #if CPU && !RAY clock.waited = 0;
            frame := *frames[i];
            #if CPU frame.cycles = process_cycles();
            frame.start = ticks();
            if game while ticks() - frame.start < frequency / 1000 {}
            draw(work, i);
            #if CPU && RAY {
                rlDrawRenderBatchActive();
                frame.cpu = ticks() - frame.start;
            }
            present();
            #if CPU && !RAY frame.cpu = clock.submitted - frame.start - clock.waited;
        }
        end := ticks();
        last_cycles, rate: u64;
        #if CPU last_cycles = process_cycles();
        check_window();
        if count == WARMUP continue;
        #if CPU rate = cycles_per_second();
        print("clocks,%,%\n", frequency, rate);
        for *frame, i: frames {
            interval := (ifx i + 1 < SAMPLES then frames[i+1].start else end) - frame.start;
            cycles := (ifx i + 1 < SAMPLES then frames[i+1].cycles else last_cycles) - frame.cycles;
            print("%,%,%,%,%,%,%\n", ifx game then "game" else "frame", work.scene, work.count, i, frame.cpu, interval, cycles);
        }
    }
}

#if GPU {
    measure_gpu :: (work: Work) {
        for count: int.[WARMUP, SAMPLES] {
            #if !RAY {
                clock.count = 0;
                clock.active = true;
            }
            for i: 0..count-1 {
                reset_temporary_storage();
                draw(work, i);
                #if RAY end_gpu_frame();
                present();
            }
            #if !RAY {
                clock.active = false;
                draw(work, count);
                present();
                require(clock.count == count, "missing GPU timestamps");
            }
            check_window();
            if count == WARMUP continue;
            for i: 0..SAMPLES-1 {
                ns: u64;
                #if RAY read_query(queries[i], GL_QUERY_RESULT, *ns);
                else ns = clock.gpu_ns[i];
                print("gpu,%,%,%,%\n", work.scene, work.count, i, ns);
            }
            check_window();
        }
    }
}

kernel :: #library,system "kernel32";
QueryProcessCycleTime :: (h: Win.HANDLE, value: *u64) -> s32 #c_call #foreign kernel;
QueryThreadCycleTime :: (h: Win.HANDLE, value: *u64) -> s32 #c_call #foreign kernel;
GetCurrentThread :: () -> Win.HANDLE #c_call #foreign kernel;
memory_info :: (process: Win.HANDLE, counters: *void, size: u32) -> s32 #c_call #foreign kernel "K32GetProcessMemoryInfo";

background :: () -> s64 {
    draw(.{.empty, 0}, 0);
    present();
    first := ticks();
    while ticks() - first < frequency {
        reset_temporary_storage();
        draw(.{.empty, 0}, 0);
        present();
    }
    check_window();
    return first;
}

startup :: (first: s64) {
    counters: [10] u64;
    require(memory_info(Win.GetCurrentProcess(), counters.data, size_of(counters)) != 0, "process memory");
    print("startup,%,%,%\n", first, frequency, counters[2]);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    require(Win.QueryPerformanceFrequency(*frequency) != 0, "performance counter");
    open_window();
    defer close_window();
    #if !PICTURES && !GPU {
        first := background();
        if args.count == 2 && args[1] == "startup" {
            startup(first);
            print("PASS\n");
            return;
        }
    }
    prepare();
    defer release_models();
    #if PICTURES {
        require(args.count == 2, "picture folder");
        for work: SCENES {
            for frame: 0..2 {
                draw(work, frame);
                if frame == 2 picture(tprint("%/%-%.rgba", args[1], work.scene, work.count));
                else present();
            }
            check_window();
        }
    } else #if GPU {
        #if RAY start_queries();
        for SCENES measure_gpu(it);
        #if RAY delete_queries(queries.count, queries.data);
    } else {
        require(args.count == 3, "pass and scene");
        for work: SCENES {
            if args[2] != tprint("%-%", work.scene, work.count) continue;
            measure(work, args[1] == "game");
            print("PASS\n");
            return;
        }
        require(false, "unknown scene");
    }
    print("PASS\n");
}
