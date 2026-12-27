#import "Basic";
#import "String";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
m :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

RGB :: [3] u8;
RGBA :: [4] u8;

Swatch :: struct {
    name: string;
    actual: m.Color;
    expected: RGBA;
}

SWATCHES :: Swatch.[
    .{"LIGHTGRAY", m.LIGHTGRAY, .[200, 200, 200, 255]},
    .{"GRAY", m.GRAY, .[130, 130, 130, 255]},
    .{"DARKGRAY", m.DARKGRAY, .[80, 80, 80, 255]},
    .{"YELLOW", m.YELLOW, .[253, 249, 0, 255]},
    .{"GOLD", m.GOLD, .[255, 203, 0, 255]},
    .{"ORANGE", m.ORANGE, .[255, 161, 0, 255]},
    .{"PINK", m.PINK, .[255, 109, 194, 255]},
    .{"RED", m.RED, .[230, 41, 55, 255]},
    .{"MAROON", m.MAROON, .[190, 33, 55, 255]},
    .{"GREEN", m.GREEN, .[0, 228, 48, 255]},
    .{"LIME", m.LIME, .[0, 158, 47, 255]},
    .{"DARKGREEN", m.DARKGREEN, .[0, 117, 44, 255]},
    .{"SKYBLUE", m.SKYBLUE, .[102, 191, 255, 255]},
    .{"BLUE", m.BLUE, .[0, 121, 241, 255]},
    .{"DARKBLUE", m.DARKBLUE, .[0, 82, 172, 255]},
    .{"PURPLE", m.PURPLE, .[200, 122, 255, 255]},
    .{"VIOLET", m.VIOLET, .[135, 60, 190, 255]},
    .{"DARKPURPLE", m.DARKPURPLE, .[112, 31, 126, 255]},
    .{"BEIGE", m.BEIGE, .[211, 176, 131, 255]},
    .{"BROWN", m.BROWN, .[127, 106, 79, 255]},
    .{"DARKBROWN", m.DARKBROWN, .[76, 63, 47, 255]},
    .{"WHITE", m.WHITE, .[255, 255, 255, 255]},
    .{"BLACK", m.BLACK, .[0, 0, 0, 255]},
    .{"BLANK", m.BLANK, .[0, 0, 0, 0]},
    .{"MAGENTA", m.MAGENTA, .[255, 0, 255, 255]},
    .{"RAYWHITE", m.RAYWHITE, .[245, 245, 245, 255]},
];

LABEL :: "A☃";
A_MASK :: u8.[0, 0xfc, 0x84, 0x84, 0xfc, 0x84, 0x84, 0x84, 0, 0];
QUESTION_MASK :: u8.[0, 0xfc, 0x84, 0x84, 0x3c, 0x20, 0, 0x20, 0, 0];
EXPLICIT_A :: u8.[0x60, 0x90, 0xf0, 0x90, 0x90];

expected_width: s32;
expect_explicit, expect_marker: bool;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

check_metrics :: (metrics: m.TextMetrics, error: string, expected: m.TextMetrics, label: string) {
    check(!error && metrics.width == expected.width && metrics.height == expected.height &&
          metrics.first_baseline == expected.first_baseline && metrics.line_height == expected.line_height &&
          metrics.line_count == expected.line_count && metrics.fallback_count == expected.fallback_count,
          tprint("% expected %, got % %", label, expected, metrics, error));
}

check_inputs :: (borrowed: m.Font) {
    check(borrowed.id != 0 && m.get_font_default().id == borrowed.id, "stable borrowed font");
    check(!m.unload_font(borrowed), "refuse to release borrowed font");

    metrics, error := m.measure_text_lines(borrowed, LABEL, 20, 0);
    check_metrics(metrics, error, .{24, 20, 16, 22, 1, 1}, "default advance, baseline, fallback");
    metrics, error = m.measure_text_lines(borrowed, "A?\né ", 20, 0);
    check_metrics(metrics, error, .{24, 42, 16, 22, 2, 0}, "borrowed font, accent, space and newline");
    metrics, error = m.measure_text_lines(borrowed, "A\xff", 20, 0);
    check_metrics(metrics, error, .{24, 20, 16, 22, 1, 1}, "malformed byte");
    metrics, error = m.measure_text_lines(borrowed, "", 10, 0);
    check_metrics(metrics, error, .{0, 10, 8, 12, 1, 0}, "empty text");
    metrics, error = m.measure_text_lines(borrowed, "WW\niii", 20, 2);
    check_metrics(metrics, error, .{30, 42, 16, 22, 2, 0}, "width of the widest line");
    area := m.measure_text(borrowed, "WW\niii", 20, 2);
    check(area.x == 32 && area.y == 42, tprint("raylib's area of two lines, got %", area));
    metrics, error = m.measure_text_lines(borrowed, "A\t☃", 10, 1);
    check_metrics(metrics, error, .{20, 10, 8, 12, 1, 1}, "tab beside a missing character");
    _, error = m.measure_text_lines(borrowed, LABEL, 0, 0);
    check(error.count > 0, "reject zero scale");
    _, error = m.measure_text_lines(.{}, LABEL, 10, 0);
    check(error.count > 0 && !m.unload_font(.{}), "reject zero font handle");
    ok, reason := m.draw_text(m.get_font_default(), LABEL, .{}, 10, 0, m.WHITE);
    check(!ok && reason, "reject drawing before a frame");

    for swatch: SWATCHES {
        using swatch.actual;
        bytes: RGBA = .[r, g, b, a];
        for byte, channel: bytes {
            check(byte == swatch.expected[channel],
                  tprint("% channel % is %, expected %", swatch.name, channel, byte, swatch.expected[channel]));
        }
        print("COLOR % % % % %\n", swatch.name, r, g, b, a);
    }
}

pixels :: (x: s64, y: s64) -> RGB {
    if 14 <= x && x < 14 + 13 * 16 && 8 <= y && y < 32 {
        index := (x - 14) / 16;
        if y >= 20 index += 13;
        color := SWATCHES[index].expected;
        if color[3] return .[color[0], color[1], color[2]];
    }

    left := expected_width / 2 - 12;
    if left <= x && x < left + 24 && 36 <= y && y < 56 {
        if y == 52 return .[102, 191, 255];
        row := (y - 36) / 2;
        column := (x - left) / 2;
        if column < 6 && A_MASK[row] & (0x80 >> column) return .[245, 245, 245];
        if column >= 6 && QUESTION_MASK[row] & (0x80 >> (column - 6)) return .[245, 245, 245];
    }

    if expect_explicit && 24 <= x && x < 54 && 80 <= y && y < 95 {
        row := (y - 80) / 3;
        column := ((x - 24) / 3) % 5;
        if EXPLICIT_A[row] & (0x80 >> column) return .[255, 203, 0];
    }

    if expect_marker && 10 <= x && x < 14 && 92 <= y && y < 96 return .[221, 13, 199];
    return .[0, 82, 172];
}

open_fixture :: (title: string, width: s32, height: s32) {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(width, height, title);
    check(ok && !error, error);
}

draw_scene :: (width: s32, height: s32, title: string, file: string, borrowed: m.Font,
               explicit: m.Font = .{}, release := false, marker: m.Texture2D = .{}) {
    m.poll_input_events();
    w, h := m.get_screen_width(), m.get_screen_height();
    pw, ph := m.get_render_width(), m.get_render_height();
    check(w == width && h == height && pw == w && ph == h, tprint("logical %x% drawable %x%", w, h, pw, ph));
    owner, error := m.begin_frame(m.DARKBLUE);
    check(owner.status == .READY && !error, error);
    ok: bool;

    for swatch, index: SWATCHES {
        m.draw_rectangle(.{xx (14 + (index % 13) * 16), xx (8 + (index / 13) * 12), 16, 12}, swatch.actual);
    }
    metrics, reason := m.measure_text_lines(borrowed, LABEL, 20, 0);
    check_metrics(metrics, reason, .{24, 20, 16, 22, 1, 1}, "measure while drawing");
    x := (cast(float32) w - metrics.width) / 2;
    m.draw_rectangle(.{x, 36 + metrics.first_baseline, metrics.width, 1}, m.SKYBLUE);
    if explicit.id {
        ok, error = m.draw_text(borrowed, LABEL, .{x, 36}, xx (borrowed.base_size * 2), 0, m.RAYWHITE);
    } else {
        ok, error = m.draw_text(m.get_font_default(), LABEL, .{x, 36}, 20, 0, m.RAYWHITE);
    }
    check(ok && !error, error);
    check(!m.unload_font(borrowed), "borrowed handle cannot be released during a frame");

    if explicit.id {
        metrics, reason = m.measure_text_lines(explicit, "AA", xx (explicit.base_size * 3), 0);
        check_metrics(metrics, reason, .{30, 18, 15, 20, 1, 0}, "explicit BDF metrics");
        ok, error = m.draw_text(explicit, "AA", .{24, 80}, xx (explicit.base_size * 3), 0, m.GOLD);
        check(ok && !error, error);
    }
    if marker.id {
        drawn, diagnostic := m.draw_texture(marker, .{10, 92}, 0, 4);
        check(drawn && !diagnostic, tprint("draw unrelated texture: %", diagnostic));
    }
    if release {
        check(m.unload_font(explicit), "release explicit font with glyphs queued");
        ok, error = m.draw_text(explicit, "A", .{}, xx (explicit.base_size), 0, m.WHITE);
        check(!ok && contains(error, "live font") && !m.unload_font(explicit),
              tprint("reject stale draw and release in same frame, got %", error));
    }
    _, error, ok = m.end_frame(owner);
    check(ok && !error, error);
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    expected_width = width;
    expect_explicit = explicit.id != 0;
    expect_marker = marker.id != 0;
    check(capture.check_image(title, file, width, height, pixels), file);
}

check_stale :: (font: m.Font) {
    _, error := m.measure_text_lines(font, LABEL, 6, 0);
    check(contains(error, "live font") && !m.unload_font(font),
          tprint("reject stale measure and release, got %", error));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 1 || args.count == 3, "usage: default-font.exe [OUTPUT_DIRECTORY BDF_PATH]");
    borrowed := m.get_font_default();
    check_inputs(borrowed);
    if args.count == 1 {
        print("PASS headless default font and colors\n");
        return;
    }

    title := sprint("mrknlib default font %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    open_fixture(title, 320, 144);
    draw_scene(320, 144, title, tprint("%/built-in.bmp", args[1]), borrowed);

    font, error := m.load_font(args[2]);
    check(font.id && !error, error);
    draw_scene(320, 144, title, tprint("%/combined.bmp", args[1]), borrowed, font);
    count: s32;
    windows := SDL.SDL_GetWindows(*count);
    check(windows && count == 1, "one fixture window");
    window := windows[0];
    SDL.SDL_free(windows);
    check(SDL.SDL_SetWindowSize(window, 384, 176) && SDL.SDL_SyncWindow(window), "resize fixture window");
    draw_scene(384, 176, title, tprint("%/resized.bmp", args[1]), borrowed, font);
    m.close_window();

    metrics, reason := m.measure_text_lines(borrowed, LABEL, 20, 0);
    check_metrics(metrics, reason, .{24, 20, 16, 22, 1, 1}, "borrowed font after window close");
    check(m.get_font_default().id == borrowed.id, "same borrowed font after window close");
    open_fixture(title, 384, 176);
    marker, texture_error := m.load_texture_from_image(.{data = u8.[221, 13, 199, 255], width = 1, height = 1});
    check(marker.id && !texture_error, texture_error);
    draw_scene(384, 176, title, tprint("%/recreated.bmp", args[1]), borrowed, font, release = true, marker = marker);
    check_stale(font);

    replacement, reload_error := m.load_font(args[2]);
    check(replacement.id && !reload_error, reload_error);
    check_stale(font);
    draw_scene(384, 176, title, tprint("%/replacement.bmp", args[1]), borrowed, replacement, marker = marker);
    check(m.unload_font(replacement) && m.unload_texture(marker), "release owned resources");
    m.close_window();
    print("PASS % default font and colors\n", DRAWING_RENDERER);
}
