#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
effects :: #import "mrknlib/effects";
capture :: #import,dir "capture";
#load "renderer_check.jai";

peach :: mrknlib.Color.{240, 168, 96, 255};
warm :: float32.[1, 0.5, 0.25, 1];
cool :: float32.[0.25, 1, 1, 1];
RGB :: [3] u8;
Palette :: struct {
    warm_solid, cool_solid, cool_sprite, blended: RGB;
}
expected: Palette;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

open :: (title: string) {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(360, 144, title);
    check(ok && !error, tprint("init_window %", error));
}

begin :: (limit: s32 = 0) -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(.{17, 24, 39, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

effect :: (parameters: [4] float32) {
    ok, error := effects.begin_effect(parameters);
    check(ok && !error, tprint("begin_effect %", error));
}

normal :: () {
    ok, error := effects.end_effect();
    check(ok && !error, tprint("end_effect %", error));
}

present :: (owner: mrknlib.FrameOwner, title: string, file: string, rectangles: s64, draws: s64, rgb_at: (x: s64, y: s64) -> RGB) {
    _, error, ok := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("% rectangles % draws %\n", file, stats.rectangle_calls, stats.native_draws);
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangles and % draws", rectangles, draws));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_image(title, file, 360, 144, rgb_at), file);
}

three :: (parameters: [4] float32) -> mrknlib.FrameOwner {
    owner := begin();
    mrknlib.draw_rectangle(0, 0, 120, 144, peach);
    copy := parameters;
    effect(copy);
    copy = .[0, 0, 0, 0];
    ok, error := effects.begin_effect(copy);
    check(!ok && contains(error, "end_effect"), "reject nesting and keep the original parameters");
    mrknlib.draw_rectangle(120, 0, 120, 144, peach);
    normal();
    mrknlib.draw_rectangle(240, 0, 120, 144, peach);
    return owner;
}

first :: (x: s64, y: s64) -> RGB {
    if 120 <= x && x < 240 return expected.warm_solid;
    return .[240, 168, 96];
}

second :: (x: s64, y: s64) -> RGB {
    if 120 <= x && x < 240 return expected.cool_solid;
    return .[240, 168, 96];
}

sprite :: (texture: mrknlib.Texture2D, x: float32) {
    drawn, diagnostic := mrknlib.draw_texture(texture, .{1, 0, 1, 1}, .{x, 24, 60, 96}, .{0, 0}, 0, .{85, 255, 255, 255});
    check(drawn && !diagnostic, tprint("draw atlas region: %", diagnostic));
}

layers :: (texture: mrknlib.Texture2D) {
    effect(warm);
    mrknlib.draw_rectangle(0, 0, 120, 144, peach);
    normal();
    effect(cool);
    mrknlib.draw_rectangle(120, 0, 240, 144, peach);
    mrknlib.draw_circle(.{60, 72}, 40, peach);
    sprite(texture, 120);
    normal();
    effect(cool);
    sprite(texture, 180);
    normal();
    effect(.[1, 1, 1, 1.0 / 3]);
    sprite(texture, 240);
    normal();
    sprite(texture, 300);
    mrknlib.draw_line(.{150, 72}, .{330, 72}, 8, .{17, 24, 39, 255});
}

layer_rgb :: (x: s64, y: s64) -> RGB {
    if 150 <= x && x < 330 && 68 <= y && y < 76 return .[17, 24, 39];
    if x < 120 {
        dx := 2*x + 1 - 120;
        dy := 2*y + 1 - 144;
        if dx*dx + dy*dy < 80*80 return expected.cool_solid;
        return expected.warm_solid;
    }
    if y < 24 || y >= 120 return expected.cool_solid;
    if x < 240 return expected.cool_sprite;
    if x < 300 return expected.blended;
    return .[72, 144, 96];
}

plain :: (x: s64, y: s64) -> RGB {
    if 150 <= x && x < 210 && 24 <= y && y < 120 return .[72, 144, 96];
    return .[240, 168, 96];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    missing := args.count == 3 && args[2] == "missing";
    swizzle := args.count == 3 && args[2] == "swizzle";
    check(args.count == 2 || missing || swizzle, "usage: effect-check.exe OUTPUT_DIRECTORY [swizzle|missing]");
    expected = .{.[240, 84, 24], .[60, 168, 96], .[18, 144, 96], .[64, 160, 96]};
    if swizzle expected = .{.[96, 84, 60], .[24, 168, 240], .[24, 144, 72], .[48, 160, 184]};

    title := sprint("mrknlib effect checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    open(title);
    ok, error := effects.begin_effect(warm);
    check(!ok && contains(error, "begin_drawing"), "reject effect outside a frame");
    begin();
    ok, error = effects.end_effect();
    check(!ok && contains(error, "begin_effect"), "reject unmatched end");
    for value: float32.[math.FLOAT32_NAN, math.FLOAT32_INFINITY, -math.FLOAT32_INFINITY] {
        ok, error = effects.begin_effect(.[1, 1, 1, value]);
        check(!ok && contains(error, "finite"), "reject nonfinite parameter");
    }
    effect(warm);
    mrknlib.close_window();
    open(title);
    texture, reason := mrknlib.load_texture_from_image(.{data = u8.[255, 0, 255, 255, 216, 144, 96, 255], width = 2, height = 1});
    check(texture.id != 0 && !reason, reason);
    owner := begin();
    effect(cool);
    mrknlib.draw_rectangle(0, 0, 360, 144, peach);
    sprite(texture, 150);
    _, error, ok = mrknlib.end_frame(owner);
    stats := mrknlib.frame_stats();
    check(!ok && contains(error, "end_effect") && stats.rectangle_calls == 1 && stats.native_draws == 0,
          tprint("discard unfinished scope %", error));

    if missing {
        owner = begin();
        layers(texture);
        _, error, ok = mrknlib.end_frame(owner);
        print("Rejected frame: %\n", error);
        check(!ok && contains(error, "build-shaders.ps1") && mrknlib.frame_stats().native_draws == 0,
              "reject missing effect before recording draws");
    } else {
        owner = three(warm);
        present(owner, title, tprint("%/warm.bmp", args[1]), 3, 3, first);
        owner = three(cool);
        present(owner, title, tprint("%/cool.bmp", args[1]), 3, 3, second);
        owner = begin(1);
        layers(texture);
        present(owner, title, tprint("%/layers-ref.bmp", args[1]), 2, 8, layer_rgb);
        owner = begin();
        layers(texture);
        present(owner, title, tprint("%/layers.bmp", args[1]), 2, 6, layer_rgb);
    }
    owner = begin();
    mrknlib.draw_rectangle(0, 0, 360, 144, peach);
    sprite(texture, 150);
    check(mrknlib.unload_texture(texture), "release texture before presenting");
    present(owner, title, tprint("%/plain.bmp", args[1]), 1, 2, plain);
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close window and renderer");
    print("PASS % effects\n", renderer_protocol_backend(DRAWING_RENDERER));
}
