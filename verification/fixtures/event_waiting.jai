#load "window_scene.jai";
#import "Thread";

QUIET_MS :: 1500;
KEY :: Win.VK_F9;
F9_SCAN_CODE :: 0x43;

Moments :: struct {
    frames: s64;
    drawn_while_quiet: s64;
    drawn_for_key: s64;
    drawn_after_key: s64;
    close_ms: u64;
}

moments: Moments;
finished: bool;
deadline_ms: u64;

draw_with_loop :: () {
    m.draw_frame(m.DARKBLUE, #code m.draw_rectangle(10, 10, 50, 50, m.GOLD));
    reset_temporary_storage();
}

guard_time :: (thread: *Thread) -> s64 {
    while !finished {
        sleep_milliseconds(20);
        if Win.GetTickCount64() < deadline_ms continue;
        write_string("FAIL the time limit is over, a frame is still waiting\n");
        exit(1);
    }
    return 0;
}

drawn_during :: (milliseconds: s32) -> s64 {
    before := moments.frames;
    sleep_milliseconds(milliseconds);
    return moments.frames - before;
}

press_key :: (flags: u32) {
    input: Win.INPUT;
    input.type = Win.INPUT_KEYBOARD;
    input.ki = .{wVk = KEY, wScan = F9_SCAN_CODE, dwFlags = flags};
    Win.SendInput(1, *input, size_of(Win.INPUT));
}

use_window_from_outside :: (thread: *Thread) -> s64 {
    sleep_milliseconds(700);
    moments.drawn_while_quiet = drawn_during(QUIET_MS);
    if Win.GetForegroundWindow() == hwnd {
        before := moments.frames;
        press_key(0);
        sleep_milliseconds(60);
        press_key(Win.KEYEVENTF_KEYUP);
        sleep_milliseconds(500);
        moments.drawn_for_key = moments.frames - before;
    }
    moments.drawn_after_key = drawn_during(QUIET_MS);
    moments.close_ms = Win.GetTickCount64();
    Win.PostMessageW(hwnd, Win.WM_SYSCOMMAND, Win.SC_CLOSE, 0);
    return 0;
}

check_waiting :: (name: string, draw: ()) {
    open_focused_window();
    moments = .{};
    draw();
    succeed("enable_event_waiting", #code m.enable_event_waiting());
    start := Win.GetTickCount64();
    draw();
    check(Win.GetTickCount64() - start < 500, "%: the first frame after enable_event_waiting waited", name);
    succeed("enable_event_waiting again", #code m.enable_event_waiting());

    outside: Thread;
    check(thread_init(*outside, use_window_from_outside), "start the second thread");
    thread_start(*outside);
    pressed, released, queued: s64;
    longest: float32;
    while !m.window_should_close() {
        draw();
        moments.frames += 1;
        if m.is_key_pressed(.F9) pressed += 1;
        if m.is_key_released(.F9) released += 1;
        while m.get_key_pressed() == .F9 queued += 1;
        longest = max(longest, m.get_frame_time());
    }
    late := Win.GetTickCount64() - moments.close_ms;
    print("% % closed after % ms, longest frame % s, pressed %, released %, queued %\n", name, moments, late, longest, pressed, released, queued);
    check(moments.drawn_while_quiet == 0 && moments.drawn_after_key == 0, "%: frames were drawn without an event", name);
    check(moments.drawn_for_key > 0 && moments.drawn_for_key < 20, "%: % frames for one key", name, moments.drawn_for_key);
    check(pressed == 1 && released == 1 && queued == 1, "%: one key press must count once", name);
    check(longest < 0.5, "%: get_frame_time contains the wait", name);
    check(late < 500, "%: the window button took % ms", name, late);

    start = Win.GetTickCount64();
    for 1..5 draw();
    check(Win.GetTickCount64() - start < 1000, "%: a frame waited while a close is pending", name);
    m.close_window();
    print("PASS %\n", name);
}

draw_first_frame :: () {
    start := Win.GetTickCount64();
    draw_scene();
    taken := Win.GetTickCount64() - start;
    print("first frame of a new window after % ms\n", taken);
    check(taken < 5000, "the first frame of a new window took % ms", taken);
}

expect_running :: (action: string) {
    stop := Win.GetTickCount64() + 500;
    count: s64;
    while Win.GetTickCount64() < stop {
        draw_scene();
        count += 1;
    }
    check(count >= 10, "%: only % frames in half a second", action, count);
}

open_focused_window :: () {
    open_window(400, 240);
    succeed("minimize_window", #code m.minimize_window());
    succeed("restore_window", #code m.restore_window());
    check(Win.GetForegroundWindow() == hwnd, "Windows did not give the fixture the focus");
}

check_refused :: () {
    refuse("enable_event_waiting without a window", #code m.enable_event_waiting());
    m.disable_event_waiting();
    succeed("init_window_for_host_events", #code m.init_window_for_host_events(400, 240, title));
    refuse("enable_event_waiting with host events", #code m.enable_event_waiting());
    m.close_window();
}

main :: () {
    title = sprint("mrknlib event waiting %", Win.GetCurrentProcessId());
    deadline_ms = Win.GetTickCount64() + 40_000;
    guard: Thread;
    check(thread_init(*guard, guard_time), "start the time limit");
    thread_start(*guard);

    check_refused();
    check_waiting("begin_drawing", draw_scene_while_open);
    check_waiting("draw_frame", draw_with_loop);

    open_window(400, 240);
    draw_first_frame();
    expect_running("a new window");
    succeed("enable_event_waiting", #code m.enable_event_waiting());
    m.disable_event_waiting();
    expect_running("after disable_event_waiting");
    m.close_window();
    finished = true;
    print("PASS event waiting\n");
}

draw_scene_while_open :: () {
    m.begin_drawing();
    m.clear_background(m.DARKBLUE);
    succeed("end_drawing", #code m.end_drawing());
    reset_temporary_storage();
}
