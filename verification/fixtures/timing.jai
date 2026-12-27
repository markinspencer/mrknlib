#import "Basic";
Math :: #import "Math";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
m :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

WIDTH :: 320;
HEIGHT :: 144;
WARMUPS :: 3;
SAMPLES :: 9;
COLOR :: m.Color.{17, 83, 211, 255};

frequency: s64;

check :: (condition: bool, detail: string) {
    if condition return;
    print("FAIL %\n", detail);
    m.close_window();
    exit(1);
}

counter :: () -> s64 {
    ticks: s64;
    check(Win.QueryPerformanceCounter(*ticks) != 0, "read monotonic counter");
    return ticks;
}

milliseconds :: (ticks: s64) -> float64 {
    return cast(float64) ticks * 1000 / cast(float64) frequency;
}

window_handle :: () -> *SDL.SDL_Window {
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows != null && count == 1, "one fixture window");
    defer SDL.SDL_free(windows);
    return windows[0];
}

foreground :: (hwnd: Win.HWND) {
    m.poll_input_events();
    check(Win.GetForegroundWindow() == hwnd && !m.window_should_close(), "fixture window must stay in the foreground");
}

start :: () -> m.FrameOwner {
    owner, error := m.begin_frame(COLOR);
    check(owner.status == .READY && !error, tprint("ready: %", error));
    return owner;
}

finish :: (owner: m.FrameOwner) {
    _, error, ok := m.end_frame(owner);
    check(ok && !error, tprint("present: %", error));
}

median :: (samples: [SAMPLES] float64) -> float64 {
    ordered := samples;
    for value, i: samples {
        j := i;
        while j > 0 && ordered[j - 1] > value {
            ordered[j] = ordered[j - 1];
            j -= 1;
        }
        ordered[j] = value;
    }
    return ordered[SAMPLES / 2];
}

phase :: (hwnd: Win.HWND, name: string, cap: s32, work_ms: s32 = 0) -> float64 {
    m.set_target_fps(cap);
    intervals: [SAMPLES] float64;
    previous: s64;
    for index: 0..WARMUPS + SAMPLES - 1 {
        foreground(hwnd);
        owner := start();
        ready := counter();
        delta_ms := m.get_frame_time() * 1000;
        if work_ms sleep_milliseconds(work_ms);
        work_done := counter();
        finish(owner);
        returned := counter();
        if index >= WARMUPS {
            interval := milliseconds(ready - previous);
            intervals[index - WARMUPS] = interval;
            print("% % ready_ms % public_ms % work_ms % end_ms %\n", name, index - WARMUPS, interval,
                  delta_ms, milliseconds(work_done - ready), milliseconds(returned - work_done));
            check(Math.abs(interval - delta_ms) <= 2, "frame_time agrees with successive READY samples");
            if cap > 0 check(interval >= 98, "successive READY frames respect the 100 ms cap");
        }
        previous = ready;
    }
    result := median(intervals);
    if cap > 0 check(result <= 125, tprint("% median % ms within the cap budget", name, result));
    print("% median_ms %\n", name, result);
    return result;
}

check_elapsed :: () {
    reference_start := counter();
    start_time := m.get_time();
    sleep_milliseconds(230);
    end_time := m.get_time();
    reference_end := counter();
    measured := (end_time - start_time) * 1000;
    reference := milliseconds(reference_end - reference_start);
    print("elapsed_ms % qpc_ms %\n", measured, reference);
    check(reference >= 200 && Math.abs(measured - reference) <= 5, "elapsed_time agrees with QPC");
}

check_pacing :: (hwnd: Win.HWND) {
    check(Win.QueryPerformanceFrequency(*frequency) != 0 && frequency > 0, "query counter frequency");
    check_elapsed();
    uncapped := phase(hwnd, "uncapped", 0);
    capped := phase(hwnd, "capped", 10);
    with_work := phase(hwnd, "capped-work", 10, 60);
    check(capped - uncapped >= 25 && with_work - uncapped >= 25, "cap slows the foreground loop");

    foreground(hwnd);
    owner := start();
    before := counter();
    sleep_milliseconds(170);
    work_done := counter();
    finish(owner);
    returned := counter();
    work_ms := milliseconds(work_done - before);
    tail_ms := milliseconds(returned - work_done);
    print("slow work_ms % end_ms %\n", work_ms, tail_ms);
    check(work_ms >= 150 && tail_ms <= 45, "slow frame returns without a second wait");

    cleared := phase(hwnd, "cleared", 0);
    check(capped - cleared >= 25 && Math.abs(uncapped - cleared) <= 20, "clearing restores uncapped cadence");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 3 && (args[1] == "real" || args[1] == "mode"),
          "usage: timing.exe real|mode OUTPUT_DIRECTORY");
    title := tprint("mrknlib timing %", Win.GetCurrentProcessId());
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, title);
    check(ok && !error, error);
    defer m.close_window();
    hwnd := Win.FindWindowA(null, temp_c_string(title));
    check(hwnd != null, "find fixture window");
    handle := window_handle();
    SDL.SDL_RaiseWindow(handle);
    deadline := Win.GetTickCount64() + 5000;
    while Win.GetForegroundWindow() != hwnd && Win.GetTickCount64() < deadline {
        m.poll_input_events();
        sleep_milliseconds(1);
    }
    foreground(hwnd);
    mode := SDL.SDL_GetCurrentDisplayMode(SDL.SDL_GetDisplayForWindow(handle));
    check(mode != null && mode.refresh_rate > 10, "display refresh must exceed 10 Hz");
    print("display_refresh_hz % (%/%)\n", mode.refresh_rate, mode.refresh_rate_numerator, mode.refresh_rate_denominator);
    finish(start());
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    if args[1] == "real" check_pacing(hwnd);
    check(capture.check_clear(title, tprint("%/%.bmp", args[2], args[1]), .[17, 83, 211]), "blue frame pixels");
    print("PASS % % timing\n", renderer_protocol_backend(DRAWING_RENDERER), args[1]);
}
