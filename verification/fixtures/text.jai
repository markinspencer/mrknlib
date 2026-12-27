#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

SAMPLE :: "Café ?\nA B";
SEPARATE_LINES :: string.["Café ?", "A B"];
ONE_TEXT :: string.[SAMPLE];
GAP_IN_ONE_TEXT :: 2;
LATE :: "Z☃\xffé";

RGB :: [3] u8;
Mask :: [13] u8;
SPACE :: u8.[0,0,0,0,0,0,0,0,0,0,0,0,0];
A :: u8.[0,0,0x20,0x50,0x88,0x88,0x88,0xf8,0x88,0x88,0x88,0,0];
B :: u8.[0,0,0xf0,0x48,0x48,0x48,0x70,0x48,0x48,0x48,0xf0,0,0];
C :: u8.[0,0,0x70,0x88,0x80,0x80,0x80,0x80,0x80,0x88,0x70,0,0];
Z :: u8.[0,0,0xf8,0x08,0x10,0x10,0x20,0x40,0x40,0x80,0xf8,0,0];
LOWER_A :: u8.[0,0,0,0,0,0x70,0x08,0x78,0x88,0x98,0x68,0,0];
LOWER_F :: u8.[0,0,0x30,0x48,0x40,0x40,0xf0,0x40,0x40,0x40,0x40,0,0];
ACUTE_E :: u8.[0,0,0x10,0x20,0,0x70,0x88,0xf8,0x80,0x88,0x70,0,0];
QUESTION :: u8.[0,0,0x70,0x88,0x88,0x08,0x10,0x20,0x20,0,0x20,0,0];

ink :: (row: [] Mask, x: s64, y: s64) -> bool {
    return x < row.count * 6 && (row[x / 6][y] & (0x80 >> (x % 6))) != 0;
}

panel :: (x: s64, y: s64, scale: s64, gap: s64, color: RGB) -> RGB {
    second := 13 * scale + gap;
    if y == 11 * scale || y == second + 11 * scale return .[114, 132, 156];
    if y < 13 * scale {
        if ink(.[C, LOWER_A, LOWER_F, ACUTE_E, SPACE, QUESTION], x / scale, y / scale) return color;
    } else if y >= second {
        if ink(.[A, SPACE, B], x / scale, (y - second) / scale) return color;
    }
    return .[24, 36, 48];
}

scene :: (x: s64, y: s64) -> RGB { return scene_with(0, x, y); }
one_text_scene :: (x: s64, y: s64) -> RGB { return scene_with(GAP_IN_ONE_TEXT, x, y); }

scene_with :: (gap: s64, x: s64, y: s64) -> RGB {
    if 48 <= x && x < 84 && 40 <= y && y < 66 + gap return panel(x-48, y-40, 1, gap, .[24, 210, 180]);
    if 116 <= x && x < 188 && 40 <= y && y < 92 + gap return panel(x-116, y-40, 2, gap, .[172, 144, 36]);
    if x < 4 && y < 8 && ink(.[A], x+2, y+5) return .[255, 255, 255];
    if x >= 314 && y >= 148 && ink(.[A], (x-314)/2, (y-148)/2) return .[255, 255, 255];
    if 224 <= x && x < 272 && 40 <= y && y < 66 return .[42, 60, 102];
    return .[12, 18, 30];
}

fallback :: (x: s64, y: s64) -> RGB {
    if 224 <= x && x < 272 && 40 <= y && y < 66 {
        if x < 226 && y < 46 return .[255, 99, 72];
        if ink(.[Z, QUESTION, QUESTION, ACUTE_E], (x-224)/2, (y-40)/2) return .[255, 255, 255];
    }
    return scene(x, y);
}

clipped_cell :: (x: s64, y: s64) -> RGB {
    if x < 5 && y < 11 return .[255, 255, 255];
    return .[12, 18, 30];
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

open_fixture :: (title: string) -> mrknlib.Texture2D {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(320, 160, title);
    check(ok && !error, error);
    mrknlib.poll_input_events();
    sprite, reason := mrknlib.load_texture_from_image(.{data = u8.[42, 60, 102, 255], width = 1, height = 1});
    check(sprite.id && !reason, reason);
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    return sprite;
}

begin :: (limit: s32 = 0) -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(.{12, 18, 30, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

present :: (owner: mrknlib.FrameOwner) {
    _, error, ok := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("rectangles % draws %\n", stats.rectangle_calls, stats.native_draws);
}

guides :: (font: mrknlib.Font, texts: [] string, x: float32, scale: s32) {
    width, height: float32;
    baselines: [2] float32;
    lines := 0;
    for texts {
        m, error := mrknlib.measure_text_lines(font, it, xx (font.base_size * scale), 0);
        check(!error && !m.fallback_count, tprint("sample at scale % measured % %", scale, m, error));
        for line: 0..m.line_count-1 {
            baselines[lines] = height + m.first_baseline + line * m.line_height;
            lines += 1;
        }
        width = max(width, m.width);
        height += m.height;
    }
    mrknlib.draw_rectangle(.{x, 40, width, height}, .{24, 36, 48, 255});
    for baselines mrknlib.draw_rectangle(.{x, 40 + it, width, 1}, .{114, 132, 156, 255});
}

draw_sample :: (font: mrknlib.Font, texts: [] string, x: float32, scale: s32, color: mrknlib.Color) {
    size := cast(float32) (font.base_size * scale);
    for texts {
        ok, error := mrknlib.draw_text(font, it, .{x, 40 + it_index * size}, size, 0, color);
        check(ok && !error, error);
    }
}

draw_scene :: (font: mrknlib.Font, sprite: mrknlib.Texture2D, late: bool, scrolled := false, texts: [] string = SEPARATE_LINES) {
    guides(font, texts, 48, 1);
    guides(font, texts, 116, 2);
    draw_sample(font, texts, 48, 1, .{24, 210, 180, 255});
    draw_sample(font, texts, 116, 2, .{246, 198, 30, 170});
    ok: bool;
    error: string;
    if scrolled {
        lines :: 1_118_483;
        spaces :: 5_592_407;
        bytes := cast(*u8) alloc(lines + spaces + 1);
        defer free(bytes);
        memset(bytes, #char "\n", lines);
        memset(bytes + lines, #char " ", spaces);
        bytes[lines + spaces] = #char "A";
        ok, error = mrknlib.draw_text(font, .{lines + spaces + 1, bytes}, .{-33_554_444, -16_777_250}, xx (font.base_size), 0, mrknlib.WHITE);
    } else {
        ok, error = mrknlib.draw_text(font, "A", .{-2, -5}, xx (font.base_size), 0, mrknlib.WHITE);
    }
    check(ok && !error, error);
    ok, error = mrknlib.draw_text(font, "A", .{314, 148}, xx (font.base_size * 2), 0, mrknlib.WHITE);
    check(ok && !error, error);
    drawn, diagnostic := mrknlib.draw_texture(sprite, .{0, 0, 1, 1}, .{224, 40, 48, 26}, .{}, 0);
    check(drawn && !diagnostic, tprint("draw sprite: %", diagnostic));
    if late {
        m, reason := mrknlib.measure_text_lines(font, LATE, 26, 0);
        check(!reason && m.width == 48 && m.height == 26 && m.fallback_count == 2,
              tprint("late text measured % %", m, reason));
        ok, error = mrknlib.draw_text(font, LATE, .{224, 40}, xx (font.base_size * 2), 0, mrknlib.WHITE);
        check(ok && !error, error);
        mrknlib.draw_rectangle(224, 40, 2, 6, .{255, 99, 72, 255});
    }
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: text-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib text checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    font, error := mrknlib.load_font("assets/fonts/6x13.bdf");
    check(font.id && !error, error);
    ok, reason := mrknlib.draw_text(font, SAMPLE, .{}, xx (font.base_size), 0, mrknlib.WHITE);
    check(!ok && reason, "reject drawing outside a frame");
    sprite := open_fixture(title);
    owner := begin();
    for text: string.["", "  \n "] {
        ok, reason = mrknlib.draw_text(font, text, .{}, xx (font.base_size), 0, mrknlib.WHITE);
        check(ok && !reason, reason);
    }
    ok, reason = mrknlib.draw_text(font, SAMPLE, .{}, 0, 0, mrknlib.WHITE);
    check(!ok && reason, "reject zero scale");
    present(owner);
    check(capture.check_clear(title, tprint("%/blank.bmp", args[1]), .[12, 18, 30]), "blank frame");

    for late: bool.[false, true] {
        name := ifx late then "fallback" else "sample";
        pixels := ifx late then fallback else scene;
        for frame: 0..32 {
            reset_temporary_storage();
            inner_owner := begin(cast(s32) (frame == 0));
            draw_scene(font, sprite, late, scrolled = !late && frame == 0);
            present(inner_owner);
            if frame == 0 || frame == 1 || frame == 32 {
                file := tprint("%/%-%.bmp", args[1], name, frame);
                check(capture.check_image(title, file, 320, 160, pixels), file);
            }
        }
    }

    owner = begin();
    ok, reason = mrknlib.draw_text(font, "A", .{-5_242_875, -11_534_325}, xx (font.base_size * 1_048_576), 0, mrknlib.WHITE);
    check(ok && !reason, reason);
    present(owner);
    edge := tprint("%/edge.bmp", args[1]);
    check(capture.check_image(title, edge, 320, 160, clipped_cell), edge);

    owner = begin();
    draw_scene(font, sprite, late = false, texts = ONE_TEXT);
    present(owner);
    one_text := tprint("%/one_text.bmp", args[1]);
    check(capture.check_image(title, one_text, 320, 160, one_text_scene), one_text);
    check(mrknlib.unload_texture(sprite), "release sprite");
    mrknlib.close_window();

    sprite = open_fixture(title);
    owner = begin();
    draw_scene(font, sprite, true);
    check(mrknlib.unload_font(font), "release queued font");
    print("Released queued font\n");
    ok, reason = mrknlib.draw_text(font, SAMPLE, .{}, xx (font.base_size), 0, mrknlib.WHITE);
    check(!ok && reason && !mrknlib.unload_font(font), "reject released font");
    present(owner);
    file := tprint("%/released.bmp", args[1]);
    check(capture.check_image(title, file, 320, 160, fallback), file);
    check(mrknlib.unload_texture(sprite), "release second sprite");
    mrknlib.close_window();
    print("PASS % text\n", renderer_protocol_backend(DRAWING_RENDERER));
}
