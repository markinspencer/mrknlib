#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";

TITLE :: "mrknlib minimized targets";
WIDTH :: 320;
HEIGHT :: 200;
PANEL :: Color.{20, 30, 40, 255};
STEPS :: 6;

User32 :: #library,system "user32";
IsIconic :: (window: Win.HWND) -> s32 #foreign User32;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

set_minimized :: (minimized: bool) {
    window := Win.FindWindowA(null, TITLE);
    check(window != null, "find the window of the fixture");
    Win.ShowWindow(window, cast(s32) ifx minimized then Win.SW_SHOWMINNOACTIVE else Win.SW_SHOWNOACTIVATE);
    deadline := Win.GetTickCount64() + 5000;
    while (IsIconic(window) != 0) != minimized || is_window_minimized() != minimized {
        poll_input_events();
        check(Win.GetTickCount64() < deadline, "wait for the window");
        sleep_milliseconds(1);
    }
}

extend_trail_while_hidden :: (trail: RenderTexture2D, step: s32) {
    ok, error := set_window_state(.WINDOW_HIDDEN);
    check(ok && is_window_hidden(), error);
    extend_trail(trail, step);
    ok, error = clear_window_state(.WINDOW_HIDDEN);
    check(ok && !is_window_hidden(), error);
}

draw_badge :: () -> RenderTexture2D {
    badge, error := load_render_texture(40, 40);
    check(is_render_texture_valid(badge), error);
    begin_texture_mode(badge);
    clear_background(MAROON);
    draw_rectangle(10, 10, 20, 20, GOLD);
    end_texture_mode();
    return badge;
}

step_color :: (step: s64) -> Color {
    return .{xx (40 * step), 200, 90, 255};
}

extend_trail :: (trail: RenderTexture2D, step: s32) {
    begin_drawing();
    draw_rectangle(0, 0, WIDTH, HEIGHT, MAGENTA);
    begin_texture_mode(trail);
    draw_rectangle(step * 10, 0, 10, 20, step_color(step));
    end_texture_mode();
    draw_texture(trail.texture, 0, 100);
    ok, error := end_drawing();
    check(ok, error);
}

check_draw_counts :: (trail: RenderTexture2D) {
    extend_trail(trail, STEPS - 1);
    counted := frame_stats().native_draws;
    check(counted == 1, tprint("end_drawing: one rectangle needs 1 draw, got %", counted));

    begin_texture_mode(trail);
    draw_rectangle((STEPS - 1) * 10, 0, 10, 20, step_color(STEPS - 1));
    end_texture_mode();
    owner, error := begin_frame(BLACK);
    counted = frame_stats().native_draws;
    check(owner.status == .SKIPPED && counted == 1, tprint("begin_frame: one rectangle needs 1 draw, got % %", counted, error));
}

check_pictures :: (badge: RenderTexture2D, trail: RenderTexture2D, file: string) {
    for 1..3 {
        begin_drawing();
        clear_background(PANEL);
        draw_texture(badge.texture, 20, 20);
        draw_texture(trail.texture, 100, 20);
        ok, error := end_drawing();
        check(ok, error);
    }
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := PANEL;
    if x >= 20 && x < 60 && y >= 20 && y < 60 color = MAROON;
    if x >= 30 && x < 50 && y >= 30 && y < 50 color = GOLD;
    if x >= 100 && x < 100 + STEPS * 10 && y >= 20 && y < 40 color = step_color((x - 100) / 10);
    return .[color.r, color.g, color.b];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: minimized_targets.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    set_config_flags(.WINDOW_ALWAYS_RUN);
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);

    set_minimized(true);
    badge := draw_badge();
    trail:, error = load_render_texture(STEPS * 10, 20);
    check(is_render_texture_valid(trail), error);
    for 0..STEPS / 2 - 1 extend_trail(trail, xx it);
    set_minimized(false);
    extend_trail(trail, STEPS / 2);
    extend_trail_while_hidden(trail, STEPS - 2);
    set_minimized(true);
    check_draw_counts(trail);
    set_minimized(false);
    check_pictures(badge, trail, tprint("%/minimized-targets.bmp", args[1]));
    close_window();
    print("PASS minimized targets\n");
}
