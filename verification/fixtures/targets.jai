#import "Basic";
#import "File";
#import "String";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
effects :: #import "mrknlib/effects";
capture :: #import,dir "capture";
#load "texture_readback.jai";

Texture :: mrknlib.Texture2D;
Target :: mrknlib.RenderTexture2D;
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

begin :: (limit: s32, clear: mrknlib.Color) -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(clear, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

start_target :: (target: Target, clear: mrknlib.Color) {
    ok, error := mrknlib.begin_texture_mode(target);
    check(ok && !error, tprint("begin_texture_mode %", error));
    ok, error = mrknlib.clear_background(clear);
    check(ok && !error, tprint("clear_background %", error));
}

finish_target :: () {
    ok, error := mrknlib.end_texture_mode();
    check(ok && !error, tprint("end_texture_mode %", error));
}

present :: (owner: mrknlib.FrameOwner, rectangles: s64, draws: s64) {
    _, error, ok := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("rectangles % draws %\n", stats.rectangle_calls, stats.native_draws);
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangles and % draws", rectangles, draws));
}

readback :: (target: Target, palette: Palette, file: string) {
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

reject_feedback :: (target: Target) {
    drawn, diagnostic := mrknlib.draw_texture(target.texture, .{3, 2});
    check(!drawn && contains(diagnostic, "into itself") && contains(diagnostic, "end_texture_mode()"),
          tprint("reject feedback with a corrective diagnostic: %", diagnostic));
    print("Rejected feedback %\n", diagnostic);
}

reject_stale :: (target: Target) {
    ok, error := mrknlib.begin_texture_mode(target);
    drawn, diagnostic := mrknlib.draw_texture(target.texture, .{});
    check(!ok && error && !drawn && diagnostic && !mrknlib.unload_render_texture(target),
          tprint("reject stale target %", target.id));
    print("Rejected stale target %\n", target.id);
}

draw_scene :: (first: Target, second: Target, yellow: Texture) {
    check(first.texture.width == 8 && first.texture.height == 6, "8x6 target");
    drawn, diagnostic := mrknlib.draw_texture(first.texture, .{});
    check(!drawn && contains(diagnostic, "no contents"),
          tprint("reject uninitialized target: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(first.depth, .{});
    check(!drawn && contains(diagnostic, "depth"), tprint("reject drawing the depth: %", diagnostic));
    ok, error := effects.begin_effect(.[0.5, 1, 0.25, 1]);
    check(ok && !error, error);
    mrknlib.draw_rectangle(0, 0, 160, 160, .{36, 36, 216, 255});

    alias := first;
    alias.texture.width = 1;
    alias.texture.height = 1;
    start_target(alias, .{255, 0, 255, 0});
    ok, error = mrknlib.begin_texture_mode(second);
    check(!ok && error, "reject nested target");
    replacement, reason := mrknlib.resize_render_texture(first, 4, 3);
    check(!replacement.id && reason && !mrknlib.unload_render_texture(first), "keep the active target live");
    mrknlib.draw_rectangle(-1, -1, 3, 3, .{240, 48, 48, 255});
    reject_feedback(first);
    mrknlib.draw_rectangle(6, -1, 3, 3, .{48, 208, 112, 255});
    mrknlib.draw_rectangle(-1, 4, 3, 3, .{72, 128, 232, 255});
    mrknlib.draw_circle(.{4, 3}, 2, .{243, 81, 54, 85});
    ok, error = effects.begin_effect(.[0.25, 0.5, 1, 1]);
    check(ok && !error, error);
    ok, error = mrknlib.end_texture_mode();
    check(!ok && contains(error, "end_effect"), "keep the inner effect active");
    mrknlib.draw_line(.{-1, 2.5}, .{4, 2.5}, 1, .{200, 220, 252, 255});
    ok, error = effects.end_effect();
    check(ok && !error, error);
    drawn, diagnostic = mrknlib.draw_texture(yellow, .{6, 4}, 0, 3);
    check(drawn && !diagnostic, tprint("draw clipped sprite after rejected feedback: %", diagnostic));
    finish_target();

    drawn, diagnostic = mrknlib.draw_texture(first.texture, .{0, 0, 2, 2}, .{192, 32, 32, 32}, .{}, 0);
    check(drawn && !diagnostic, tprint("tint corner: %", diagnostic));
    mrknlib.draw_circle(.{264, 48}, 16, .{236, 104, 64, 255});
    ok, error = effects.end_effect();
    check(ok && !error, error);
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    position := mrknlib.get_world_to_screen_2d(.{8, 32}, .{offset = .{xx (w / 2), xx (h / 2)}, target = .{80, 56}, zoom = 2});
    drawn, diagnostic = mrknlib.draw_texture(first.texture, position, 0, 16);
    check(drawn && !diagnostic, tprint("sample first target: %", diagnostic));
    start_target(second, .{24, 36, 48, 255});
    drawn, diagnostic = mrknlib.draw_texture(first.texture, .{});
    check(drawn && !diagnostic, tprint("compose into second target: %", diagnostic));
    finish_target();
    drawn, diagnostic = mrknlib.draw_texture(second.texture, .{0, 0, 8, 6}, .{192, 96, 96, 48}, .{}, 0);
    check(drawn && !diagnostic, tprint("sample second target: %", diagnostic));
    mrknlib.draw_line(.{176, 80}, .{336, 80}, 4, .{120, 200, 248, 255});
}

replace_queued :: (first: Target, second: Target) {
    drawn, diagnostic := mrknlib.draw_texture(first.texture, .{}, 0, 16);
    check(drawn && !diagnostic, tprint("sample previous frame: %", diagnostic));
    start_target(first, .{54, 210, 234, 255});
    alias := first;
    alias.texture.width = 1;
    alias.texture.height = 1;
    reject_feedback(alias);
    finish_target();
    drawn, diagnostic = mrknlib.draw_texture(first.texture, .{0, 0, 8, 6}, .{128, 0, 96, 96}, .{}, 0);
    check(drawn && !diagnostic, tprint("sample after clear: %", diagnostic));
    replacement, error := mrknlib.resize_render_texture(first, 4, 3);
    check(replacement.id && replacement.texture.width == 4 && replacement.texture.height == 3 && !error, error);
    reject_stale(first);
    start_target(replacement, .{228, 108, 24, 255});
    mrknlib.draw_rectangle(2, 1, 3, 3, .{72, 128, 232, 255});
    finish_target();
    drawn, diagnostic = mrknlib.draw_texture(replacement.texture, .{0, 0, 4, 3}, .{224, 0, 96, 96}, .{}, 0);
    check(drawn && !diagnostic, tprint("sample resized target: %", diagnostic));
    check(mrknlib.unload_render_texture(replacement), "release queued target");
    print("Released queued target %\n", replacement.id);
    reject_stale(replacement);
    drawn, diagnostic = mrknlib.draw_texture(second.texture, .{0, 0, 8, 6}, .{0, 112, 320, 48}, .{}, 0);
    check(drawn && !diagnostic, tprint("keep earlier composition: %", diagnostic));
}

keep_ordinary_texture :: (texture: Texture) {
    ok, error := mrknlib.unload_render_texture(.{id = texture.id, texture = texture});
    check(!ok && contains(error, "ordinary texture") && mrknlib.is_texture_valid(texture),
          tprint("keep an ordinary texture alive: %", error));
}

check_depth :: () {
    target, error := mrknlib.load_render_texture(10, 7);
    check(target.id && !error, error);
    depth := target.depth;
    check(mrknlib.is_texture_valid(depth) && depth.width == 10 && depth.height == 7 && depth.format == .UNCOMPRESSED_R32,
          tprint("depth of a render texture: %", depth));
    next:, error = mrknlib.load_texture_from_image(.{data = u8.[1, 2, 3, 255], width = 1, height = 1});
    check(next.id && next.id != depth.id && depth.id != target.id, tprint("own number for the depth: % % %", target.id, depth.id, next.id));

    image, reason := mrknlib.load_image_from_texture(depth);
    check(!image.data.data && contains(reason, "depth"), tprint("reject reading the depth: %", reason));
    ok:, reason = mrknlib.unload_texture(depth);
    check(!ok && contains(reason, "unload_render_texture()") && mrknlib.is_render_texture_valid(target),
          tprint("keep the render texture of a depth: %", reason));

    resized:, error = mrknlib.resize_render_texture(target, 5, 3);
    check(resized.depth.width == 5 && resized.depth.height == 3 && !error, error);
    check(!mrknlib.is_texture_valid(depth) && mrknlib.is_texture_valid(resized.depth), "a new depth after a resize");
    check(mrknlib.unload_render_texture(resized) && !mrknlib.is_texture_valid(resized.depth), "release the depth with its render texture");
    check(mrknlib.is_texture_valid(next) && mrknlib.unload_texture(next), "keep the next texture");
    print("Depth handles\n");
}

expect_no_frame :: (operation: string, ok: bool, error: string) {
    check(!ok && error == tprint("Call begin_drawing() before %.", operation),
          tprint("reject % outside begin_drawing: %", operation, error));
}

reject_window_draws :: (texture: Texture) {
    ok, error := mrknlib.draw_rectangle(0, 0, 320, 160, .{255, 0, 255, 255});
    expect_no_frame("draw_rectangle()", ok, error);
    ok, error = mrknlib.draw_texture(texture, 0, 0);
    expect_no_frame("draw_texture()", ok, error);
    ok, error = mrknlib.draw_text("no frame", 0, 0, 20, mrknlib.WHITE);
    expect_no_frame("draw_text()", ok, error);
    ok, error = mrknlib.clear_background(.{255, 0, 255, 255});
    expect_no_frame("clear_background()", ok, error);
    ok, error = effects.begin_effect(.[1, 1, 1, 1]);
    expect_no_frame("begin_effect()", ok, error);
    ok, error = mrknlib.begin_3d(.{position = .{0, 0, 5}});
    expect_no_frame("begin_3d()", ok, error);
}

fill_halves :: (target: Target, left: mrknlib.Color, right: mrknlib.Color) {
    start_target(target, right);
    ok, error := mrknlib.draw_rectangle(0, 0, 4, 6, left);
    check(ok, error);
    finish_target();
}

draw_halves :: (before: Target, within: Target) {
    fill_halves(within, .{72, 128, 232, 255}, .{252, 216, 72, 255});
    ok, error := mrknlib.draw_texture(before.texture, .{0, 0}, 0, 20);
    check(ok, error);
    ok, error = mrknlib.draw_texture(within.texture, .{160, 0}, 0, 20);
    check(ok, error);
}

halves :: (x: s64, y: s64) -> RGB {
    if y >= 120 return .[36, 72, 108];
    if x < 80 return .[240, 48, 48];
    if x < 160 return .[48, 208, 112];
    if x < 240 return .[72, 128, 232];
    return .[252, 216, 72];
}

draw_before_and_within_a_frame :: (title: string, directory: string) {
    before, error := mrknlib.load_render_texture(8, 6);
    check(before.id && !error, error);
    within:, error = mrknlib.load_render_texture(8, 6);
    check(within.id && !error, error);
    PAPER :: mrknlib.Color.{36, 72, 108, 255};
    for way: string.["begin_drawing", "begin_frame", "draw_frame"] {
        reject_window_draws(before.texture);
        fill_halves(before, .{255, 0, 255, 255}, .{255, 0, 255, 255});
        reject_window_draws(before.texture);
        fill_halves(before, .{240, 48, 48, 255}, .{48, 208, 112, 255});
        reject_window_draws(before.texture);
        ok: bool;
        if way == {
            case "begin_drawing";
                ok, error = mrknlib.begin_drawing();
                check(ok, error);
                ok, error = mrknlib.clear_background(PAPER);
                check(ok, error);
                draw_halves(before, within);
                ok, error = mrknlib.end_drawing();
                check(ok, error);
            case "begin_frame";
                owner := begin(0, PAPER);
                draw_halves(before, within);
                ok, error = mrknlib.end_frame(owner);
                check(ok, error);
            case "draw_frame";
                status, reason := mrknlib.draw_frame(PAPER, #code draw_halves(before, within));
                check(status == .PRESENTED, reason);
        }
        file := tprint("%/%.bmp", directory, way);
        check(capture.check_image(title, file, 320, 160, halves), file);
    }
    check(mrknlib.unload_render_texture(before) && mrknlib.unload_render_texture(within), "release the half targets");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: target-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib target checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(320, 160, title);
    check(ok && !error, error);
    yellow, message := mrknlib.load_texture_from_image(.{data = u8.[252, 216, 72, 255], width = 1, height = 1});
    check(yellow.id && !message, message);
    keep_ordinary_texture(yellow);
    check_depth();
    first, reason := mrknlib.load_render_texture(8, 6);
    check(first.id && !reason, reason);
    owner := begin(0, .{});
    start_target(first, .{});
    mrknlib.draw_rectangle(0, 0, 8, 6, .{255, 0, 0, 255});
    _, error, ok = mrknlib.end_frame(owner);
    stats := mrknlib.frame_stats();
    check(!ok && contains(error, "end_texture_mode") && stats.rectangle_calls == 1 && stats.native_draws == 0,
          "discard unfinished target");
    print("Rejected frame %\n", error);

    previous: Target;
    for limit: s32.[1, 0] {
        suffix := ifx limit == 1 then "-ref" else "";
        second, detail := mrknlib.load_render_texture(8, 6);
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
            first, reason = mrknlib.resize_render_texture(second, 8, 6);
            check(first.id && !reason, reason);
            print("Resized submitted target % to %\n", second.id, first.id);
        } else {
            check(mrknlib.unload_render_texture(second), "release submitted target");
            print("Released submitted target %\n", second.id);
        }
        file = tprint("%/resized%.bmp", args[1], suffix);
        check(capture.check_image(title, file, 320, 160, resized), file);
    }

    owner = begin(0, .{});
    reject_stale(previous);
    mrknlib.draw_rectangle(0, 0, 320, 160, .{36, 72, 108, 255});
    drawn, diagnostic := mrknlib.draw_texture(yellow, .{288, 128}, 0, 32);
    check(drawn && !diagnostic, tprint("ordinary sprite: %", diagnostic));
    check(mrknlib.unload_texture(yellow), "release sprite");
    present(owner, 1, 2);
    file := tprint("%/ordinary.bmp", args[1]);
    check(capture.check_image(title, file, 320, 160, ordinary), file);
    draw_before_and_within_a_frame(title, args[1]);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close window and renderer");
    print("PASS % targets\n", renderer_protocol_backend(DRAWING_RENDERER));
}
