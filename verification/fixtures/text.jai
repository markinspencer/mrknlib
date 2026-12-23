#import "Basic";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

SAMPLE :: "Café ?\nA B";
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

panel :: (x: s64, y: s64, scale: s64, color: RGB) -> RGB {
    if y == 11 * scale || y == 24 * scale return .[114, 132, 156];
    if y < 13 * scale {
        if ink(.[C, LOWER_A, LOWER_F, ACUTE_E, SPACE, QUESTION], x / scale, y / scale) return color;
    } else {
        if ink(.[A, SPACE, B], x / scale, y / scale - 13) return color;
    }
    return .[24, 36, 48];
}

scene :: (x: s64, y: s64) -> RGB {
    if 48 <= x && x < 84 && 40 <= y && y < 66 return panel(x-48, y-40, 1, .[24, 210, 180]);
    if 116 <= x && x < 188 && 40 <= y && y < 92 return panel(x-116, y-40, 2, .[172, 144, 36]);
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

open_fixture :: (title: string) -> mrknlib.Texture {
    ok, error := mrknlib.open_window(title, 320, 160);
    check(ok && !error, error);
    mrknlib.poll_events();
    sprite, reason := mrknlib.create_texture(1, 1, u8.[42, 60, 102, 255]);
    check(sprite.id && !reason, reason);
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    return sprite;
}

begin :: (limit: s32 = 0) -> mrknlib.Frame_Owner {
    mrknlib.poll_events();
    owner, error := mrknlib.begin_frame(.{12, 18, 30, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

present :: (owner: mrknlib.Frame_Owner) {
    ok, error := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("rectangles % draws %\n", stats.rectangle_calls, stats.native_draws);
}

guides :: (font: mrknlib.Font, x: float32, scale: s32) {
    m, error := mrknlib.measure_text(font, SAMPLE, scale);
    check(!error && m.width == 36 * scale && m.height == 26 * scale &&
          m.line_count == 2 && m.line_height == 13 * scale && m.first_baseline == 11 * scale &&
          !m.fallback_count, tprint("sample at scale % measured % %", scale, m, error));
    mrknlib.draw_rectangle(x, 40, xx m.width, xx m.height, .{24, 36, 48, 255});
    for line: 0..1 {
        y := 40 + m.first_baseline + line * m.line_height;
        mrknlib.draw_rectangle(x, xx y, xx m.width, 1, .{114, 132, 156, 255});
    }
}

draw_scene :: (font: mrknlib.Font, sprite: mrknlib.Texture, late: bool, scrolled := false) {
    guides(font, 48, 1);
    guides(font, 116, 2);
    ok, error := mrknlib.draw_text(font, SAMPLE, .{48, 40}, 1, .{24, 210, 180, 255});
    check(ok && !error, error);
    ok, error = mrknlib.draw_text(font, SAMPLE, .{116, 40}, 2, .{246, 198, 30, 170});
    check(ok && !error, error);
    if scrolled {
        lines :: 1_290_557;
        spaces :: 5_592_407;
        bytes := cast(*u8) alloc(lines + spaces + 1);
        defer free(bytes);
        memset(bytes, #char "\n", lines);
        memset(bytes + lines, #char " ", spaces);
        bytes[lines + spaces] = #char "A";
        ok, error = mrknlib.draw_text(font, .{lines + spaces + 1, bytes}, .{-33_554_444, -16_777_246});
    } else {
        ok, error = mrknlib.draw_text(font, "A", .{-2, -5});
    }
    check(ok && !error, error);
    ok, error = mrknlib.draw_text(font, "A", .{314, 148}, 2);
    check(ok && !error, error);
    drawn, diagnostic := mrknlib.draw_sprite(sprite, .{224, 40}, scale = .{48, 26});
    check(drawn && !diagnostic, tprint("draw sprite: %", diagnostic));
    if late {
        m, reason := mrknlib.measure_text(font, LATE, 2);
        check(!reason && m.width == 48 && m.height == 26 && m.fallback_count == 2,
              tprint("late text measured % %", m, reason));
        ok, error = mrknlib.draw_text(font, LATE, .{224, 40}, 2);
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
    ok, reason := mrknlib.draw_text(font, SAMPLE, .{});
    check(!ok && reason, "reject drawing outside a frame");
    sprite := open_fixture(title);
    owner := begin();
    for text: string.["", "  \n "] {
        ok, reason = mrknlib.draw_text(font, text, .{});
        check(ok && !reason, reason);
    }
    ok, reason = mrknlib.draw_text(font, SAMPLE, .{}, 0);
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
    ok, reason = mrknlib.draw_text(font, "A", .{-83_886_080, -184_549_376}, 16_777_217);
    check(ok && !reason, reason);
    present(owner);
    edge := tprint("%/edge.bmp", args[1]);
    check(capture.check_image(title, edge, 320, 160, clipped_cell), edge);
    check(mrknlib.release_texture(sprite), "release sprite");
    mrknlib.close_window();

    sprite = open_fixture(title);
    owner = begin();
    draw_scene(font, sprite, true);
    check(mrknlib.release_font(font), "release queued font");
    print("Released queued font\n");
    ok, reason = mrknlib.draw_text(font, SAMPLE, .{});
    check(!ok && reason && !mrknlib.release_font(font), "reject released font");
    present(owner);
    file := tprint("%/released.bmp", args[1]);
    check(capture.check_image(title, file, 320, 160, fallback), file);
    check(mrknlib.release_texture(sprite), "release second sprite");
    mrknlib.close_window();
    print("PASS % text\n", renderer_protocol_backend(DRAWING_RENDERER));
}
