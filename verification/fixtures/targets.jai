#import "Basic";
#import "File";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "texture_readback.jai";

Texture :: mrknlib.Texture;
RGB :: [3] u8;
RGBA :: [4] u8;
Palette :: struct {
    clear, disk: RGBA;
}
transparent :: Palette.{.[0, 0, 0, 0], .[81, 27, 18, 85]};
opaque :: Palette.{.[24, 36, 48, 255], .[97, 51, 50, 255]};
window :: Palette.{.[18, 36, 54, 255], .[93, 51, 54, 255]};
pattern :: string.[
    "RR....GG",
    "RR.DD.GG",
    "LLLLDD..",
    "..DDDD..",
    "BB.DD.YY",
    "BB....YY"
];

texel :: (x: s64, y: s64, palette: Palette) -> RGBA {
    mark := pattern[y][x];
    if mark == #char "R" return .[240, 48, 48, 255];
    if mark == #char "G" return .[48, 208, 112, 255];
    if mark == #char "B" return .[72, 128, 232, 255];
    if mark == #char "Y" return .[252, 216, 72, 255];
    if mark == #char "L" return .[50, 110, 252, 255];
    if mark == #char "D" return palette.disk;
    return palette.clear;
}

rgb :: (x: s64, y: s64, palette: Palette) -> RGB {
    color := texel(x, y, palette);
    return .[color[0], color[1], color[2]];
}

scene :: (x: s64, y: s64) -> RGB {
    if 16 <= x && x < 144 && 32 <= y && y < 128 return rgb((x-16)/16, (y-32)/16, window);
    if 192 <= x && x < 288 && 96 <= y && y < 144 return rgb((x-192)/12, (y-96)/8, opaque);
    if 192 <= x && x < 224 && 32 <= y && y < 64 return .[120, 48, 12];
    dx := 2*x + 1 - 528;
    dy := 2*y + 1 - 96;
    if dx*dx + dy*dy < 32*32 return .[118, 104, 16];
    if x >= 176 && 78 <= y && y < 82 return .[120, 200, 248];
    if x < 160 return .[18, 36, 54];
    return .[12, 18, 36];
}

resized :: (x: s64, y: s64) -> RGB {
    if y >= 112 return rgb(x/40, (y-112)/8, opaque);
    if y >= 96 return .[18, 36, 54];
    if x < 128 return rgb(x/16, y/16, window);
    if x < 224 return .[54, 210, 234];
    if x >= 272 && y >= 32 return .[72, 128, 232];
    return .[228, 108, 24];
}

ordinary :: (x: s64, y: s64) -> RGB {
    if x >= 288 && y >= 128 return .[252, 216, 72];
    return .[36, 72, 108];
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

begin :: (limit: s32, clear: mrknlib.Color) -> mrknlib.Frame_Owner {
    mrknlib.poll_events();
    owner, error := mrknlib.begin_frame(clear, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

start_target :: (target: Texture, clear: mrknlib.Color) {
    ok, error := mrknlib.begin_target(target, clear);
    check(ok && !error, tprint("begin_target %", error));
}

finish_target :: () {
    ok, error := mrknlib.end_target();
    check(ok && !error, tprint("end_target %", error));
}

present :: (owner: mrknlib.Frame_Owner, rectangles: s64, draws: s64) {
    ok, error := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("rectangles % draws %\n", stats.rectangle_calls, stats.native_draws);
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangles and % draws", rectangles, draws));
}

readback :: (target: Texture, palette: Palette, file: string) {
    actual: [8*6*4] u8;
    ok, error := backend.read_texture(target.id, actual);
    check(ok && !error, tprint("read_texture %", error));
    check(write_entire_file(file, actual.data, actual.count), file);
    for y: 0..5 for x: 0..7 {
        expected := texel(x, y, palette);
        i := 4*(y*8+x);
        got := u8.[actual[i], actual[i+1], actual[i+2], actual[i+3]];
        if memcmp(got.data, expected.data, 4) != 0 {
            check(false, tprint("target % (%, %) RGBA % expected %", target.id, x, y, got, expected));
        }
    }
    print("target % all 48 texels matched in %\n", target.id, file);
}

reject_feedback :: (target: Texture) {
    drawn, diagnostic := mrknlib.draw_sprite(target, .{3, 2});
    check(!drawn && contains(diagnostic, "active render target") && contains(diagnostic, "end_target()"),
          tprint("reject feedback with a corrective diagnostic: %", diagnostic));
    print("Rejected feedback %\n", diagnostic);
}

reject_stale :: (target: Texture) {
    ok, error := mrknlib.begin_target(target, .{});
    drawn, diagnostic := mrknlib.draw_sprite(target, .{});
    check(!ok && error && !drawn && diagnostic && !mrknlib.release_texture(target),
          tprint("reject stale target %", target.id));
    print("Rejected stale target %\n", target.id);
}

draw_scene :: (first: Texture, second: Texture, yellow: Texture) {
    check(first.width == 8 && first.height == 6, "8x6 target");
    drawn, diagnostic := mrknlib.draw_sprite(first, .{});
    check(!drawn && contains(diagnostic, "Uninitialized render target"),
          tprint("reject uninitialized target: %", diagnostic));
    ok, error := mrknlib.begin_effect(.[0.5, 1, 0.25, 1]);
    check(ok && !error, error);
    mrknlib.draw_rectangle(0, 0, 160, 160, .{36, 36, 216, 255});

    alias := Texture.{first.id, 1, 1};
    start_target(alias, .{255, 0, 255, 0});
    ok, error = mrknlib.begin_target(second, .{});
    check(!ok && error, "reject nested target");
    replacement, reason := mrknlib.resize_render_target(first, 4, 3);
    check(!replacement.id && reason && !mrknlib.release_texture(first), "keep the active target live");
    mrknlib.draw_rectangle(-1, -1, 3, 3, .{240, 48, 48, 255});
    reject_feedback(first);
    mrknlib.draw_rectangle(6, -1, 3, 3, .{48, 208, 112, 255});
    mrknlib.draw_rectangle(-1, 4, 3, 3, .{72, 128, 232, 255});
    mrknlib.draw_circle(.{4, 3}, 2, .{243, 81, 54, 85});
    ok, error = mrknlib.begin_effect(.[0.25, 0.5, 1, 1]);
    check(ok && !error, error);
    ok, error = mrknlib.end_target();
    check(!ok && contains(error, "end_effect"), "keep the inner effect active");
    mrknlib.draw_line(.{-1, 2.5}, .{4, 2.5}, 1, .{200, 220, 252, 255});
    ok, error = mrknlib.end_effect();
    check(ok && !error, error);
    drawn, diagnostic = mrknlib.draw_sprite(yellow, .{6, 4}, scale = .{3, 3});
    check(drawn && !diagnostic, tprint("draw clipped sprite after rejected feedback: %", diagnostic));
    finish_target();

    drawn, diagnostic = mrknlib.draw_sprite(first, .{192, 32}, .{0, 0, 2, 2}, scale = .{16, 16});
    check(drawn && !diagnostic, tprint("tint corner: %", diagnostic));
    mrknlib.draw_circle(.{264, 48}, 16, .{236, 104, 64, 255});
    ok, error = mrknlib.end_effect();
    check(ok && !error, error);
    w, h := mrknlib.window_size();
    position, valid := mrknlib.world_to_screen(.{center = .{80, 56}, zoom = 2}, .{8, 32}, .{xx w, xx h});
    check(valid, "map first target position");
    drawn, diagnostic = mrknlib.draw_sprite(first, position, scale = .{16, 16});
    check(drawn && !diagnostic, tprint("sample first target: %", diagnostic));
    start_target(second, .{24, 36, 48, 255});
    drawn, diagnostic = mrknlib.draw_sprite(first, .{});
    check(drawn && !diagnostic, tprint("compose into second target: %", diagnostic));
    finish_target();
    drawn, diagnostic = mrknlib.draw_sprite(second, .{192, 96}, scale = .{12, 8});
    check(drawn && !diagnostic, tprint("sample second target: %", diagnostic));
    mrknlib.draw_line(.{176, 80}, .{336, 80}, 4, .{120, 200, 248, 255});
}

replace_queued :: (first: Texture, second: Texture) {
    drawn, diagnostic := mrknlib.draw_sprite(first, .{}, scale = .{16, 16});
    check(drawn && !diagnostic, tprint("sample previous frame: %", diagnostic));
    start_target(first, .{54, 210, 234, 255});
    reject_feedback(.{first.id, 1, 1});
    finish_target();
    drawn, diagnostic = mrknlib.draw_sprite(first, .{128, 0}, scale = .{12, 16});
    check(drawn && !diagnostic, tprint("sample after clear: %", diagnostic));
    replacement, error := mrknlib.resize_render_target(first, 4, 3);
    check(replacement.id && replacement.width == 4 && replacement.height == 3 && !error, error);
    reject_stale(first);
    start_target(replacement, .{228, 108, 24, 255});
    mrknlib.draw_rectangle(2, 1, 3, 3, .{72, 128, 232, 255});
    finish_target();
    drawn, diagnostic = mrknlib.draw_sprite(replacement, .{224, 0}, scale = .{24, 32});
    check(drawn && !diagnostic, tprint("sample resized target: %", diagnostic));
    check(mrknlib.release_texture(replacement), "release queued target");
    print("Released queued target %\n", replacement.id);
    reject_stale(replacement);
    drawn, diagnostic = mrknlib.draw_sprite(second, .{0, 112}, scale = .{40, 8});
    check(drawn && !diagnostic, tprint("keep earlier composition: %", diagnostic));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: target-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib target checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := mrknlib.open_window(title, 320, 160);
    check(ok && !error, error);
    yellow, message := mrknlib.create_texture(1, 1, u8.[252, 216, 72, 255]);
    check(yellow.id && !message, message);
    first, reason := mrknlib.create_render_target(8, 6);
    check(first.id && !reason, reason);
    owner := begin(0, .{});
    start_target(first, .{});
    mrknlib.draw_rectangle(0, 0, 8, 6, .{255, 0, 0, 255});
    ok, error = mrknlib.end_frame(owner);
    stats := mrknlib.frame_stats();
    check(!ok && contains(error, "end_target") && stats.rectangle_calls == 1 && stats.native_draws == 0,
          "discard unfinished target");
    print("Rejected frame %\n", error);

    previous: Texture;
    for limit: s32.[1, 0] {
        suffix := ifx limit == 1 then "-ref" else "";
        second, detail := mrknlib.create_render_target(8, 6);
        check(second.id && !detail, detail);
        owner = begin(limit, .{12, 18, 36, 255});
        if previous.id reject_stale(previous);
        draw_scene(first, second, yellow);
        present(owner, 4, ifx limit == 1 then 13 else 10);
        check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
        readback(first, transparent, tprint("%/first%.rgba", args[1], suffix));
        readback(second, opaque, tprint("%/second%.rgba", args[1], suffix));
        file := tprint("%/scene%.bmp", args[1], suffix);
        check(capture.check_image(title, file, 320, 160, scene), file);

        owner = begin(limit, .{18, 36, 54, 255});
        replace_queued(first, second);
        present(owner, 1, 5);
        previous = second;
        if limit == 1 {
            first, reason = mrknlib.resize_render_target(second, 8, 6);
            check(first.id && !reason, reason);
            print("Resized submitted target % to %\n", second.id, first.id);
        } else {
            check(mrknlib.release_texture(second), "release submitted target");
            print("Released submitted target %\n", second.id);
        }
        file = tprint("%/resized%.bmp", args[1], suffix);
        check(capture.check_image(title, file, 320, 160, resized), file);
    }

    owner = begin(0, .{});
    reject_stale(previous);
    mrknlib.draw_rectangle(0, 0, 320, 160, .{36, 72, 108, 255});
    drawn, diagnostic := mrknlib.draw_sprite(yellow, .{288, 128}, scale = .{32, 32});
    check(drawn && !diagnostic, tprint("ordinary sprite: %", diagnostic));
    check(mrknlib.release_texture(yellow), "release sprite");
    present(owner, 1, 2);
    file := tprint("%/ordinary.bmp", args[1]);
    check(capture.check_image(title, file, 320, 160, ordinary), file);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close window and renderer");
    print("PASS % targets\n", renderer_protocol_backend(DRAWING_RENDERER));
}
