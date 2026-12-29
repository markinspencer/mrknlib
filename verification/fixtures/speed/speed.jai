#load "common.jai";
PICTURES :: #run option("pictures");
PROBE :: #run option("probe");
GL_TIMER :: #run option("gl_timer");
#if RAY {
    #load "ray.jai";
} else {
    #load "mrkn.jai";
    #if PROBE clock :: #import "speed_clock";
}
#load "scenes.jai";

SAMPLES :: 120;
WARMUP :: 30;

Frame :: struct {
    start, cpu, interval: s64;
    gpu_ns: u64;
}

present :: () {
    #if RAY EndDrawing();
    else accept(#code end_drawing());
}

render :: (work: Work, index: int) -> Frame {
    reset_temporary_storage();
    #if PROBE clock.waited = 0;
    frame: Frame;
    frame.start = ticks();
    #if GL_TIMER begin_query(GL_TIME_ELAPSED, queries[index]);
    draw(work, index);
    #if GL_TIMER {
        rlDrawRenderBatchActive();
        end_query(GL_TIME_ELAPSED);
        frame.cpu = ticks() - frame.start;
    }
    present();
    #if PROBE frame.cpu = clock.submitted - frame.start - clock.waited;
    return frame;
}

measure :: (work: Work) {
    frames: [SAMPLES] Frame;
    for count: int.[WARMUP, SAMPLES] {
        #if PROBE {
            clock.count = 0;
            clock.active = true;
        }
        for i: 0..count-1 frames[i] = render(work, i);
        end := ticks();
        #if PROBE {
            clock.active = false;
            draw(work, count);
            present();
            require(clock.count == count, "missing GPU timestamps");
        }
        check_window();
        if count == WARMUP continue;
        for *frame, i: frames {
            frame.interval = (ifx i + 1 < SAMPLES then frames[i+1].start else end) - frame.start;
            #if GL_TIMER read_query(queries[i], GL_QUERY_RESULT, *frame.gpu_ns);
            #if PROBE frame.gpu_ns = clock.gpu_ns[i];
            print("frame,%,%,%,%,%,%\n", work.scene, work.count, i, frame.cpu, frame.gpu_ns, frame.interval);
        }
        #if GL_TIMER check_window();
    }
}

kernel :: #library,system "kernel32";
memory_info :: (process: Win.HANDLE, counters: *void, size: u32) -> s32 #c_call #foreign kernel "K32GetProcessMemoryInfo";

startup :: () {
    draw(.{.empty, 0}, 0);
    present();
    first := ticks();
    while ticks() - first < frequency {
        reset_temporary_storage();
        draw(.{.empty, 0}, 0);
        present();
    }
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
    #if !PICTURES startup();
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
    } else {
        #if GL_TIMER start_queries();
        for SCENES measure(it);
        #if GL_TIMER delete_queries(SAMPLES, queries.data);
    }
    print("PASS\n");
}
