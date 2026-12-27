#import "Basic";
Math :: #import "Math";
Win :: #import "Windows";
m :: #import "mrknlib";
effects :: #import "mrknlib/effects";
probe :: #import "timing_probe";
capture :: #import,dir "../capture";
#load "../renderer_check.jai";
#load "../../../examples/external/timing/motion.jai";

WIDTH :: 320;
HEIGHT :: 144;
SECONDS_TOLERANCE :: 0.000000001;
DISTANCE_TOLERANCE :: 0.000001;

TITLE :: "mrknlib controlled timing";
expected_label: string;

MASK_ZERO :: u8.[0x20, 0x50, 0x88, 0x88, 0x88, 0x88, 0x88, 0x50, 0x20];
MASK_ONE  :: u8.[0x20, 0x60, 0xa0, 0x20, 0x20, 0x20, 0x20, 0x20, 0xf8];
MASK_FIVE :: u8.[0xf8, 0x80, 0x80, 0xb0, 0xc8, 0x08, 0x08, 0x88, 0x70];
MASK_F    :: u8.[0xf8, 0x80, 0x80, 0x80, 0xf0, 0x80, 0x80, 0x80, 0x80];
MASK_P    :: u8.[0xf0, 0x88, 0x88, 0x88, 0xf0, 0x80, 0x80, 0x80, 0x80];
MASK_S    :: u8.[0x70, 0x88, 0x80, 0x80, 0x70, 0x08, 0x08, 0x88, 0x70];

glyph_row :: (character: u8, row: s64) -> u8 {
    if character == #char "0" return MASK_ZERO[row];
    if character == #char "1" return MASK_ONE[row];
    if character == #char "5" return MASK_FIVE[row];
    if character == #char "F" return MASK_F[row];
    if character == #char "P" return MASK_P[row];
    if character == #char "S" return MASK_S[row];
    return 0;
}

pixels :: (x: s64, y: s64) -> [3] u8 {
    if 30 <= x && x < 42 && 75 <= y && y < 87 return .[255, 203, 0];
    if 16 <= x && x < 16 + 12 * expected_label.count && 20 <= y && y < 38 {
        column := (x - 16) / 2;
        row := (y - 20) / 2;
        if glyph_row(expected_label[column / 6], row) & (0x80 >> (column % 6)) return .[245, 245, 245];
    }
    return .[0, 82, 172];
}

check :: (condition: bool, detail: string) {
    if condition return;
    print("FAIL %\n", detail);
    m.close_window();
    exit(1);
}

seconds_are :: (actual: float64, expected: float64, action: string) {
    check(Math.abs(actual - expected) <= SECONDS_TOLERANCE,
          tprint("% expected % seconds, got %", action, expected, actual));
}

start :: () -> m.FrameOwner {
    m.poll_input_events();
    owner, error := m.begin_frame(m.DARKBLUE);
    check(owner.status == .READY && !error, tprint("ready: %", error));
    return owner;
}

finish :: (owner: m.FrameOwner) {
    _, error, ok := m.end_frame(owner);
    check(ok && !error, tprint("present: %", error));
}

open :: () {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, TITLE);
    check(ok && !error && m.get_fps() == 0, tprint("open with empty FPS: %", error));
    seconds_are(m.get_frame_time(), 0, "before first ready frame");
    seconds_are(m.get_time(), 0, "window origin");
}

motion_sample :: (texture: m.Texture2D, motion: *Motion, step_ms: u64, steps: s64, output: string,
                  steady_fps: s32, transition_fps: s32, label: string) {
    wrapped := Motion.{x = 299.5};
    for index: 1..10 {
        probe.advance_ms(step_ms);
        owner := start();
        seconds_are(m.get_frame_time(), cast(float64) step_ms / 1000, "ready delta");
        if index <= steps {
            advance_motion(motion, WIDTH);
            advance_motion(*wrapped, WIDTH);
        }
        ok, error := draw_motion(texture, motion.*);
        check(ok && !error, error);
        finish(owner);
        if index == 1 check(m.get_fps() == transition_fps,
                            tprint("first interval of % ms expected %, got %", step_ms, transition_fps, m.get_fps()));
    }
    check(m.get_fps() == steady_fps, tprint("after ten % ms intervals expected %, got %", step_ms, steady_fps, m.get_fps()));
    check(Math.abs(wrapped.x - 29.5) <= DISTANCE_TOLERANCE, tprint("wrapped x expected 29.5, got %", wrapped.x));
    check(Math.abs(motion.x - 30) <= DISTANCE_TOLERANCE, tprint("final x expected 30, got %", motion.x));
    probe.advance_ms(step_ms);
    owner := start();
    ok, error := draw_motion(texture, motion.*);
    check(ok && !error, error);
    finish(owner);
    expected_label = label;
    check(capture.check_image(TITLE, tprint("%/%-fps.bmp", output, steady_fps), WIDTH, HEIGHT, pixels),
          tprint("draw final sprite at x=30 and visible label %", label));
    print("controlled step_ms % updates % position % wrapped % fps %\n", step_ms, steps, motion.x, wrapped.x, m.get_fps());
}

check_animation :: (output: string) {
    open();
    texture, reason := m.create_texture(1, 1, u8.[255, 203, 0, 255]);
    check(texture.id != 0 && !reason, reason);
    owner := start();
    seconds_are(m.get_frame_time(), 0, "first ready delta");
    finish(owner);
    check(m.get_fps() == 0, "one presentation gives no interval");
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    fast, slow: Motion;
    motion_sample(texture, *fast, 10, 10, output, 100, 100, "100 FPS");
    motion_sample(texture, *slow, 20, 5, output, 50, 91, "50 FPS");
    check(m.unload_texture(texture), "release sprite");
    m.close_window();
}

wait_drawable :: (width: s32, height: s32) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        m.poll_input_events();
        w, h := m.get_render_width(), m.get_render_height();
        if w == width && h == height return;
        check(Win.GetTickCount64() < deadline, tprint("drawable %x% wanted %x%", w, h, width, height));
        sleep_milliseconds(1);
    }
}

check_gaps :: (output: string) {
    open();
    finish(start());
    probe.advance_ms(10);
    finish(start());
    check(m.get_fps() == 100, "initial two successful presentations");
    probe.advance_ms(10);
    owner := start();
    hwnd := Win.FindWindowA(null, TITLE);
    check(hwnd != null, "find controlled fixture window");
    Win.ShowWindow(hwnd, Win.SW_SHOWMINNOACTIVE);
    wait_drawable(0, 0);
    _, error, ok := m.end_frame(owner);
    check(!ok && !error, "minimized end skips presentation");

    for 1..2 {
        probe.advance_ms(10);
        skipped, reason := m.begin_frame(m.DARKBLUE);
        check(skipped.status == .SKIPPED && !reason && m.get_fps() == 100, "minimized begin leaves the FPS sample alone");
        seconds_are(m.get_frame_time(), 0.010, "skipped begin keeps last delta");
    }
    seconds_are(m.get_time(), 0.040, "elapsed clock while minimized");
    Win.ShowWindow(hwnd, Win.SW_SHOWNOACTIVATE);
    wait_drawable(WIDTH, HEIGHT);

    m.set_target_fps(1);
    probe.advance_ms(10);
    owner = start();
    seconds_are(m.get_frame_time(), 0.030, "restore delta includes time since prior ready frame");
    ok, error = m.cancel_frame(owner);
    check(ok && !error && m.get_fps() == 100, "cancel leaves FPS alone");
    seconds_are(m.get_time(), 0.050, "cancel returns without pacing");

    probe.advance_ms(10);
    owner = start();
    ok, error = effects.begin_effect(.[0, 0, 0, 1]);
    check(ok && !error, error);
    _, error, ok = m.end_frame(owner);
    check(!ok && error == "Frame discarded. Call end_effect() before the frame ends." && m.get_fps() == 100,
          tprint("discard open effect: %", error));
    seconds_are(m.get_time(), 0.060, "discard returns without pacing");

    probe.advance_ms(10);
    owner = start();
    probe.fail_presentation = true;
    _, error, ok = m.end_frame(owner);
    probe.fail_presentation = false;
    check(!ok && error == "Timing probe rejected presentation." && m.get_fps() == 100,
          tprint("failed backend present leaves FPS alone: %", error));
    seconds_are(m.get_frame_time(), 0.010, "failed presentation keeps the READY delta");
    seconds_are(m.get_time(), 0.070, "failed presentation returns without pacing");

    m.set_target_fps(0);
    probe.advance_ms(10);
    finish(start());
    check(m.get_fps() == 25, tprint("only two successful intervals over 80 ms, got % FPS", m.get_fps()));
    check(capture.check_clear(TITLE, tprint("%/recovered.bmp", output), .[0, 82, 172]), "restored frame after failed present");
    print("controlled minimized 40 ms, cancel 50 ms, discard 60 ms, failure 70 ms, recovery 25 FPS\n");

    m.set_target_fps(1);
    m.close_window();
    check(m.get_fps() == 0, "closed window has no FPS");
    seconds_are(m.get_frame_time(), 0, "closed delta");
    seconds_are(m.get_time(), 0, "closed clock");
    probe.advance_ms(70);
    open();
    finish(start());
    seconds_are(m.get_time(), 0, "reopen starts uncapped");
    probe.advance_ms(16);
    finish(start());
    check(m.get_fps() == 63, tprint("62.5 FPS rounds up to 63, got %", m.get_fps()));
    m.close_window();
}

check_budget :: () {
    open();
    m.set_target_fps(10);
    probe.presentation_delay = 20000000;
    owner := start();
    probe.advance_ms(60);
    finish(owner);
    seconds_are(m.get_time(), 0.100, "60 ms caller work and 20 ms presentation leave 20 ms pacing");

    owner = start();
    probe.advance_ms(170);
    finish(owner);
    seconds_are(m.get_time(), 0.290, "190 ms slow frame leaves no pacing");

    m.set_target_fps(-1);
    owner = start();
    finish(owner);
    seconds_are(m.get_time(), 0.310, "negative limit clears cap");
    probe.presentation_delay = 0;
    print("controlled end times 100, 290, 310 ms\n");
    m.close_window();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: controlled.exe OUTPUT_DIRECTORY");
    check_animation(args[1]);
    check_gaps(args[1]);
    check_budget();
    print("PASS % controlled timing\n", renderer_protocol_backend(DRAWING_RENDERER));
}
