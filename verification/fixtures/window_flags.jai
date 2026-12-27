#load "window_scene.jai";

WIDTH :: 400;
HEIGHT :: 240;
NEEDS_VULKAN :: "clear_window_state() with VSYNC_HINT needs the Vulkan renderer. Direct3D 12 does not support it yet.";

vulkan: bool;
log_lines: [..] string;

keep_line :: (level: m.TraceLogLevel, message: string) {
    array_add(*log_lines, copy_string(message));
}

open :: (expected_log: ..string) {
    for log_lines free(it);
    log_lines.count = 0;
    m.set_trace_log_callback(keep_line);
    open_window(WIDTH, HEIGHT);
    m.set_trace_log_callback(null);
    check(log_lines.count == expected_log.count, "init_window wrote % lines, expected %: %", log_lines.count, expected_log.count, log_lines);
    for expected_log check(log_lines[it_index] == it, "the log says '%', expected '%'", log_lines[it_index], it);
}

expect_synchronized :: (action: string, synchronized: bool) {
    check(m.is_window_state(.VSYNC_HINT) == synchronized, "%: VSYNC_HINT is %", action, m.is_window_state(.VSYNC_HINT));
    expect_picture(action);
    check(m.is_window_state(.VSYNC_HINT) == synchronized, "%: VSYNC_HINT changed with the first picture", action);
}

expect_limits :: () {
    for limit: int.[250, 1000] {
        m.set_target_fps(limit);
        draw_scene();
        for 1..50 {
            draw_scene();
            check(m.get_frame_time() > 0.9999 / limit, "a frame took % s with a limit of %", m.get_frame_time(), limit);
        }
    }
    m.set_target_fps(0);
}

check_synchronization :: () {
    check(!m.is_window_state(.VSYNC_HINT), "a closed window waits for the monitor");
    open();
    expect_synchronized("without a flag", true);
    succeed("clear_window_state", #code m.clear_window_state(.VSYNC_HINT));
    expect_synchronized("turned off", false);
    expect_limits();
    succeed("set_window_size", #code m.set_window_size(WIDTH + 60, HEIGHT + 20));
    expect_synchronized("turned off and resized", false);
    succeed("clear_window_state", #code m.clear_window_state(.VSYNC_HINT));
    succeed("begin_drawing", #code m.begin_drawing());
    succeed("set_window_state during a frame", #code m.set_window_state(.VSYNC_HINT));
    draw_marks();
    succeed("end_drawing", #code m.end_drawing());
    expect_synchronized("turned on during a frame", true);
    m.close_window();

    succeed("clear_window_state without a window", #code m.clear_window_state(.VSYNC_HINT));
    open();
    expect_synchronized("turned off before init_window", false);
    m.close_window();
    open();
    expect_synchronized("a later window", false);
    m.close_window();
    m.set_config_flags(.VSYNC_HINT);
    open();
    expect_synchronized("turned on with set_config_flags", true);
    succeed("clear_window_state", #code m.clear_window_state(.VSYNC_HINT));
    m.close_window();
    open();
    expect_synchronized("turned off in the window before", false);
    m.close_window();
    m.set_config_flags(.VSYNC_HINT);
    print("PASS synchronization\n");
}

check_synchronization_stays_on :: () {
    LEAVES_ON :: "init_window() leaves VSYNC_HINT on. Direct3D 12 does not support this yet.";
    succeed("clear_window_state without a window", #code m.clear_window_state(.VSYNC_HINT));
    open(LEAVES_ON);
    expect_synchronized("Direct3D 12", true);
    ok, error := m.clear_window_state(.VSYNC_HINT | .WINDOW_RESIZABLE);
    check(!ok && error == NEEDS_VULKAN, "clear_window_state returned '%'", error);
    expect_synchronized("a refused call", true);
    m.close_window();
    m.set_config_flags(.VSYNC_HINT);
    print("PASS synchronization stays on\n");
}

check_one_line_for_all_flags :: () {
    m.set_config_flags(.MSAA_4X_HINT | .WINDOW_TRANSPARENT);
    open("init_window() opens the window without WINDOW_TRANSPARENT | MSAA_4X_HINT. Direct3D 12 does not support this yet.");
    m.close_window();
    succeed("clear_window_state without a window", #code m.clear_window_state(.VSYNC_HINT));
    open("init_window() opens the window without WINDOW_TRANSPARENT | MSAA_4X_HINT and leaves VSYNC_HINT on. Direct3D 12 does not support this yet.");
    expect_synchronized("all flags of the renderer", true);
    check(!m.is_window_state(.MSAA_4X_HINT) && !m.is_window_state(.WINDOW_TRANSPARENT), "a flag that Direct3D 12 does not support is on");
    m.close_window();
    succeed("clear_window_state without a window", #code m.clear_window_state(.MSAA_4X_HINT | .WINDOW_TRANSPARENT));
    m.set_config_flags(.VSYNC_HINT);
    print("PASS one line for all flags\n");
}

check_taken_back :: () {
    m.set_config_flags(.WINDOW_UNDECORATED | .WINDOW_TOPMOST);
    succeed("clear_window_state without a window", #code m.clear_window_state(.WINDOW_TOPMOST));
    open();
    check(m.is_window_state(.WINDOW_UNDECORATED) && !m.is_window_state(.WINDOW_TOPMOST), "only WINDOW_TOPMOST must be off");
    expect_picture("one flag taken back");
    m.close_window();
    succeed("clear_window_state without a window", #code m.clear_window_state(.WINDOW_UNDECORATED));
    print("PASS flags taken back\n");
}

check_interlaced :: () {
    m.set_config_flags(.INTERLACED_HINT);
    open();
    check(m.is_window_state(.INTERLACED_HINT), "INTERLACED_HINT must be on");
    expect_picture("INTERLACED_HINT");
    refuse("clear_window_state(.INTERLACED_HINT)", #code m.clear_window_state(.INTERLACED_HINT));
    check(m.is_window_state(.INTERLACED_HINT), "a refused call changed the window");
    m.close_window();
    succeed("clear_window_state without a window", #code m.clear_window_state(.INTERLACED_HINT));
    print("PASS interlaced\n");
}

main :: () {
    title = sprint("mrknlib window flags %", Win.GetCurrentProcessId());
    vulkan = m.renderer_info().backend == .VULKAN;
    if vulkan check_synchronization(); else {
        check_synchronization_stays_on();
        check_one_line_for_all_flags();
    }
    check_taken_back();
    check_interlaced();
    print("PASS window flags\n");
}
