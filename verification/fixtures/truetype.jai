#import "Basic";
#import "File";
#import "String";
Win :: #import "Windows";
Wide :: #import "Windows_Utf8";
m :: #import "mrknlib";

#load "renderer_check.jai";

LABEL :: "A é☃\ng W";
WIDTH :: 256;
HEIGHT :: 128;

Input :: struct {
    font, bitmap, outlines, damaged, missing: string;
}

get_input :: () -> Input {
    input: Input;
    error: string;
    input.font, error = m.package_asset_path("noto-sans/NotoSans-Regular.ttf");
    check(!error, error);
    input.bitmap, error = m.package_asset_path("6x13.bdf");
    check(!error, error);
    input.outlines, error = m.package_asset_path("outlines.otf");
    check(!error, error);
    input.damaged, error = m.package_asset_path("damaged.ttf");
    check(!error, error);
    input.missing, error = m.package_asset_path("absent.ttf");
    check(!error, error);
    return input;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

load :: (path: string, size: s32) -> m.Font {
    font, error := m.load_font(path, size);
    check(font.id != 0 && !error, error);
    return font;
}

expect_failed_load :: (path: string, size: s32, cause: string) {
    font, error := m.load_font(path, size);
    check(font.id == m.get_font_default().id && contains(error, cause), tprint("expected %, got %", cause, error));
    print("Rejected: %\n", error);
}

reject_bad_inputs :: (input: Input) {
    expect_failed_load(input.damaged, 18, "Invalid TrueType file");
    expect_failed_load(input.missing, 18, "does not exist");
    expect_failed_load(input.font, 0, "TrueType size");
    expect_failed_load(input.font, 1025, "TrueType size");
}

measure :: (font: m.Font, text: string) -> m.TextMetrics {
    metrics, error := m.measure_text_lines(font, text, xx font.base_size, 0);
    check(!error, error);
    return metrics;
}

report_metrics :: (font: m.Font, size: s32) {
    labels := string.["A", " ", "é", "?", "☃", "g", "W", LABEL, "A  "];
    for text, index: labels {
        metrics := measure(font, text);
        print("METRIC % % % % % % % %\n", size, index, metrics.width, metrics.height,
              metrics.first_baseline, metrics.line_height, metrics.line_count, metrics.fallback_count);
    }
}

check_advance :: (path: string, size: s32, text: string, expected: float32) {
    font := load(path, size);
    defer m.unload_font(font);
    width := measure(font, text).width;
    check(width == expected, tprint("advance of \"%\" at % pixels per em: expected %, got %",
                                   text, size, expected, width));
}

draw :: (font: m.Font, text: string, x: s32, y: s32) {
    ok, error := m.draw_text(font, text, .{xx x, xx y}, xx (font.base_size), 0, m.WHITE);
    check(ok && !error, error);
}

draw_label :: (font: m.Font, x: s32, y: s32, baseline_offset: s32 = 0) {
    metrics := measure(font, LABEL);
    m.draw_rectangle(.{xx x, xx (y - 3), xx metrics.width, 1}, .{29, 132, 71, 255});
    for line: 0..1 {
        baseline := y + metrics.first_baseline + (cast(float32) line) * metrics.line_height;
        m.draw_rectangle(.{xx (x - 4), xx baseline, 2, 1}, .{129, 99, 59, 255});
    }
    draw(font, LABEL, x, y + baseline_offset);
}

check_stale :: (font: m.Font, drawing := false) {
    metrics, error := m.measure_text_lines(font, LABEL, xx font.base_size, 0);
    check(!metrics.line_count && contains(error, "live font"), "stale measurement");
    check(!m.unload_font(font), "stale release");
    if drawing {
        ok, reason := m.draw_text(font, LABEL, .{148, 104}, xx (font.base_size), 0, m.WHITE);
        check(!ok && contains(reason, "live font"), "stale draw");
    }
}

show :: (title: string, path: string, marker: u8, bdf: m.Font, small: m.Font = .{}, large: m.Font = .{},
        release_queued := false, baseline_offset: s32 = 0) {
    m.poll_input_events();
    owner, error := m.begin_frame(m.BLACK);
    check(owner.status == .READY && !error, tprint("begin frame %", error));
    default := m.get_font_default();
    check(measure(default, "A").width == 6 && measure(bdf, "A").width == 6, "unchanged control metrics");
    draw(default, "A", 174, 78);
    draw(bdf, "A", 198, 78);
    if small.id {
        draw_label(small, 18, 12, baseline_offset);
        draw_label(large, 78, 12);
        draw(small, LABEL, -8, 94);
        draw(large, LABEL, 224, -19);
    }
    if release_queued {
        check(m.unload_font(large), "release queued TrueType font");
        check_stale(large, drawing = true);
    }
    m.draw_rectangle(.{WIDTH - 1, HEIGHT - 1, 1, 1}, .{marker, 27, 59, 255});
    _, present_error, ok := m.end_frame(owner);
    check(ok && !present_error, tprint("present frame %", present_error));
    check(capture_frame(title, path, marker), tprint("capture %", path));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count <= 2, "usage: truetype.exe [OUTPUT_DIRECTORY]");
    input := get_input();
    bdf, error := m.load_font(input.bitmap);
    check(bdf.id != 0 && !error, error);
    defer m.unload_font(bdf);
    if args.count == 1 {
        reject_bad_inputs(input);
        check_advance(input.font, 10, "B", 4);
        check_advance(input.font, 25, " ", 4);
        small := load(input.font, 18);
        large := load(input.font, 31);
        report_metrics(small, 18);
        report_metrics(large, 31);
        outlines := load(input.outlines, 18);
        check(measure(outlines, LABEL).width == measure(small, LABEL).width, "OpenType metrics");
        m.unload_font(outlines);
        check(m.unload_font(small) && m.unload_font(large), "release headless fonts");
        check_stale(small);
        check_stale(large);
        print("PASS TrueType headless\n");
        return;
    }

    title := sprint("TrueType verification %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, reason := m.init_window(WIDTH, HEIGHT, title);
    check(ok && !reason, reason);
    defer m.close_window();

    output := args[1];
    show(title, tprint("%/before.bmp", output), 64, bdf);
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    reject_bad_inputs(input);
    show(title, tprint("%/held.bmp", output), 96, bdf);

    small := load(input.font, 18);
    defer m.unload_font(small);
    large := load(input.font, 31);
    show(title, tprint("%/labels.bmp", output), 128, bdf, small, large);
    show(title, tprint("%/queued.bmp", output), 160, bdf, small, large, release_queued = true);

    replacement := load(input.font, 31);
    defer m.unload_font(replacement);
    check_stale(large);
    show(title, tprint("%/reloaded.bmp", output), 192, bdf, small, replacement);
    outlines := load(input.outlines, 18);
    defer m.unload_font(outlines);
    show(title, tprint("%/opentype.bmp", output), 208, bdf, outlines, replacement);
    show(title, tprint("%/shifted.bmp", output), 224, bdf, small, replacement, baseline_offset = 1);
    print("PASS TrueType %\n", DRAWING_RENDERER);
}

#load "truetype/capture.jai";
