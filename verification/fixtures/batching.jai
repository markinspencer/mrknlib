#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

Frame_Check :: struct {
    name: string;
    limit: s32;
    expected: mrknlib.FrameStats;
    draw: #type ();
    rgb_at: #type (x: s64, y: s64) -> [3] u8;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

check_stats :: (label: string, expected: mrknlib.FrameStats) -> mrknlib.FrameStats {
    actual := mrknlib.frame_stats();
    check(actual.rectangle_calls == expected.rectangle_calls && actual.native_draws == expected.native_draws,
        tprint("% expected % calls and % draws, got % and %", label, expected.rectangle_calls,
            expected.native_draws, actual.rectangle_calls, actual.native_draws));
    return actual;
}

draw_single :: () {
    mrknlib.draw_rectangle(1, 8, 8, 7, .{20, 24, 222, 255});
}

single :: (x: s64, y: s64) -> [3] u8 {
    if x >= 1 && x <= 8 && y >= 8 && y <= 14 return .[20, 24, 222];
    return .[12, 16, 32];
}

draw_grid :: () {
    for row: 0..24 {
        for col: 0..39 {
            color: mrknlib.Color = .{xx (20 + 5 * col), xx (24 + 9 * row), xx (222 - col - 2 * row), 255};
            mrknlib.draw_rectangle(.{cast(float32) (1 + 10 * col), cast(float32) (8 + 9 * row), 8, 7}, color);
        }
    }
}

grid :: (x: s64, y: s64) -> [3] u8 {
    if y < 8 || y > 230 || x % 10 == 0 || x % 10 == 9 || (y - 8) % 9 >= 7 return .[12, 16, 32];
    col := x / 10;
    row := (y - 8) / 9;
    return .[xx (20 + 5 * col), xx (24 + 9 * row), xx (222 - col - 2 * row)];
}

draw_split :: () {
    mrknlib.draw_rectangle(40, 40, 320, 160, .{24, 84, 180, 255});
    mrknlib.draw_rectangle(80, 70, 120, 100, .{222, 60, 36, 255});
    mrknlib.draw_rectangle(100, 90, 80, 60, .{42, 240, 216, 85});
    mrknlib.draw_rectangle(160, 70, 150, 100, .{30, 180, 99, 255});
    mrknlib.draw_rectangle(190, 90, 90, 60, .{240, 36, 201, 85});
}

split :: (x: s64, y: s64) -> [3] u8 {
    if y >= 90 && y <= 149 {
        if x >= 100 && x <= 159 return .[162, 120, 96];
        if x >= 190 && x <= 279 return .[100, 132, 133];
    }
    if y >= 70 && y <= 169 {
        if x >= 80 && x <= 159 return .[222, 60, 36];
        if x >= 160 && x <= 309 return .[30, 180, 99];
    }
    if x >= 40 && x <= 359 && y >= 40 && y <= 199 return .[24, 84, 180];
    return .[12, 16, 32];
}

draw_culled :: () {
    mrknlib.draw_rectangle(400, 20, 40, 40, .{255, 0, 255, 255});
}

background :: (x: s64, y: s64) -> [3] u8 {
    return .[12, 16, 32];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: batching.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib batching %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    check(w == 400 && h == 240, tprint("expected 400x240 logical units, got %x%", w, h));
    invalid, start_error := mrknlib.begin_frame(.{}, -1);
    check(invalid.status == .FAILED && start_error.count > 0, "negative limit must report an error");

    frames: [] Frame_Check = .[
        .{"single-ref", 1, .{1, 1}, draw_single, single},
        .{"grid-ref", 1, .{1000, 1000}, draw_grid, grid},
        .{"split-ref", 1, .{5, 5}, draw_split, split},
        .{"single", 0, .{1, 1}, draw_single, single},
        .{"grid", 0, .{1000, 1}, draw_grid, grid},
        .{"split", 2, .{5, 3}, draw_split, split},
        .{"culled", 0, .{1, 0}, draw_culled, background}
    ];
    clear: mrknlib.Color = .{12, 16, 32, 255};
    previous: mrknlib.FrameStats;
    for frame: frames {
        mrknlib.poll_input_events();
        owner: mrknlib.FrameOwner;
        if frame.limit == 0 owner, error = mrknlib.begin_frame(clear);
        else owner, error = mrknlib.begin_frame(clear, frame.limit);
        check(owner.status == .READY && !error, tprint("% begin_frame %", frame.name, error));
        frame.draw();
        check_stats(tprint("% during frame", frame.name), previous);
        _, error, ok = mrknlib.end_frame(owner);
        check(ok && !error, tprint("% end_frame %", frame.name, error));
        stats := check_stats(frame.name, frame.expected);
        previous = frame.expected;
        print("% limit % calls % draws %\n", frame.name, frame.limit, stats.rectangle_calls, stats.native_draws);
        file := tprint("%/%.bmp", args[1], frame.name);
        check(capture.check_image(title, file, 400, 240, frame.rgb_at), frame.name);
    }
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    mrknlib.close_window();
    check_stats("closed", .{});
    print("PASS % rectangle batching\n", renderer_protocol_backend(DRAWING_RENDERER));
}
