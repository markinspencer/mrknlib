#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

ATLAS :: u8.[255,0,255,255, 255,0,255,255,   255,0,255,255, 255,0,255,255,
             255,0,255,255, 243,27,54,255,   54,216,27,85,  255,0,255,255,
             255,0,255,255, 27,54,243,255,   216,162,81,0,  255,0,255,255,
             255,0,255,255, 255,0,255,255,   255,0,255,255, 255,0,255,255];

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

open_fixture :: (title: string) -> mrknlib.Texture2D {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    mrknlib.poll_input_events();
    w, h := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    check(w == 400 && h == 240, tprint("expected 400x240 logical units, got %x%", w, h));
    atlas, reason := mrknlib.load_texture_from_image(.{data = ATLAS, width = 4, height = 4});
    check(atlas.id != 0 && !reason, reason);
    drawn, diagnostic := mrknlib.draw_texture(atlas, .{});
    check(!drawn && contains(diagnostic, "begin_drawing()"), tprint("reject draw outside frame: %", diagnostic));
    return atlas;
}

begin :: (limit: s32 = 0) -> mrknlib.FrameOwner {
    mrknlib.poll_input_events();
    owner, error := mrknlib.begin_frame(.{18, 36, 54, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

present :: (owner: mrknlib.FrameOwner, title: string, file: string, rectangles: s64, draws: s64,
            rgb_at: (x: s64, y: s64) -> [3] u8) {
    _, error, ok := mrknlib.end_frame(owner);
    check(ok && !error, tprint("end_frame %", error));
    stats := mrknlib.frame_stats();
    print("% rectangles % draws %\n", file, stats.rectangle_calls, stats.native_draws);
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangles and % draws", rectangles, draws));
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
    check(capture.check_image(title, file, 400, 240, rgb_at), file);
}

cell :: (col: s64, row: s64) -> [3] u8 {
    if col == 1 && row == 1 return .[243, 27, 54];
    if col == 2 && row == 1 return .[30, 96, 45];
    if col == 1 && row == 2 return .[27, 54, 243];
    if col == 2 && row == 2 return .[18, 36, 54];
    return .[255, 0, 255];
}

transforms :: (x: s64, y: s64) -> [3] u8 {
    if x >= 80 && x < 160 && y >= 65 && y < 185 {
        if x < 120 && y < 125 return .[9, 36, 243];
        if x >= 120 && y < 125 return .[81, 18, 54];
        if x >= 120 return .[18, 72, 45];
    }
    dx := 2 * (x - 262) + 1;
    dy := 2 * (y - 115) + 1;
    u := 550 + 4 * dx + 3 * dy;
    v := 400 - 3 * dx + 4 * dy;
    if u >= 0 && u < 1100 && v >= 0 && v < 800 return cell(1 + u / 550, 1 + v / 400);
    return .[18, 36, 54];
}

blend :: (x: s64, y: s64) -> [3] u8 {
    if x < 20 || x >= 380 || y < 40 || y >= 200 return .[18, 36, 54];
    if x < 60 return .[243, 27, 54];
    if x < 100 return .[180, 90, 45];
    if x < 140 return .[192, 78, 93];
    if x >= 180 && x < 350 && y >= 90 && y < 150 {
        if x >= 245 && x < 295 return .[150, 164, 75];
        if x >= 220 && x < 320 return .[174, 151, 87];
        return .[246, 183, 27];
    }
    return .[137, 70, 143];
}

replacement :: (x: s64, y: s64) -> [3] u8 {
    if y >= 40 && y < 120 {
        if x < 60 return cell(1 + x / 20, (y - 40) / 20);
        if x >= 120 && x < 280 return .[24, 223, 199];
    }
    return .[18, 36, 54];
}

mirrored :: (x: s64, y: s64) -> [3] u8 {
    column, row := 1 + (x % 100 - 20) / 20, 1 + (y - 40) / 20;
    if y < 40 || y >= 80 || x % 100 < 20 || x % 100 >= 60 return .[18, 36, 54];
    if x < 100 return cell(3 - column, row);
    if x < 200 return cell(column, 3 - row);
    if x < 300 return cell(3 - column, 3 - row);
    return cell(column, row);
}

fresh :: (x: s64, y: s64) -> [3] u8 {
    if x >= 200 && x < 204 && y >= 120 && y < 124 return cell(x - 200, y - 120);
    if x >= 136 && x < 264 && y >= 148 && y < 212 return cell(1 + (x - 136) / 64, 1);
    return .[18, 36, 54];
}

reject_invalid :: (atlas: mrknlib.Texture2D, stale: mrknlib.Texture2D) {
    for mrknlib.Rectangle.[.{math.FLOAT32_NAN,0,1,1}, .{0,math.FLOAT32_INFINITY,1,1}] {
        reject_source(atlas, it);
    }
    if DRAWING_RENDERER == .D3D12 {
        for mrknlib.Rectangle.[.{-1,0,1,1}, .{0,-1,1,1}, .{3,1,2,1}, .{1,3,1,2},
                               .{0x7fffffff,0,2,1}, .{0,2,1,0x7fffffff}] reject_source(atlas, it);
        altered := atlas;
        altered.width = 1000;
        reject_source(altered, .{4, 0, 1, 1});
    }
    drawn, diagnostic := mrknlib.draw_texture(.{}, .{});
    check(!drawn && diagnostic, tprint("reject zero texture: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(stale, .{});
    check(!drawn && diagnostic, tprint("reject texture from closed window: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(atlas, .{math.FLOAT32_NAN, 0});
    check(!drawn && diagnostic, tprint("reject NaN position: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(atlas, .{0, 0, 4, 4}, .{0, 0, 4, 4}, .{0, math.FLOAT32_INFINITY}, 0);
    check(!drawn && diagnostic, tprint("reject infinite origin: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(atlas, .{}, math.FLOAT32_NAN, 1);
    check(!drawn && diagnostic, tprint("reject NaN angle: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(atlas, .{0, 0, 4, 4}, .{0, 0, 4, math.FLOAT32_INFINITY}, .{}, 0);
    check(!drawn && diagnostic, tprint("reject infinite size: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(atlas, .{0, 0, 4, 4}, .{math.FLOAT32_MAX, 0, math.FLOAT32_MAX, 4}, .{}, 0);
    check(!drawn && diagnostic, tprint("reject transformed overflow: %", diagnostic));
    print("Rejected source rectangles, invalid textures and transforms\n");
}

reject_source :: (texture: mrknlib.Texture2D, source: mrknlib.Rectangle) {
    drawn, diagnostic := mrknlib.draw_texture(texture, source, .{});
    check(!drawn && contains(diagnostic, "source rectangle"), tprint("reject source %: %", source, diagnostic));
}

check_mirrors :: (atlas: mrknlib.Texture2D, title: string, output: string) {
    Mirror :: struct { source, dest: mrknlib.Rectangle; }
    owner := begin();
    for Mirror.[.{.{1, 1, -2, 2}, .{20, 40, 40, 40}}, .{.{1, 1, 2, -2}, .{120, 40, 40, 40}},
                .{.{1, 1, -2, -2}, .{220, 40, 40, 40}}, .{.{1, 1, 2, 2}, .{320, 40, -40, -40}},
                .{.{1, 1, 2, 2}, .{20, 120, 0, 40}}, .{.{0, 0, 4, 4}, .{120, 120, 40, 0}}] {
        drawn, diagnostic := mrknlib.draw_texture(atlas, it.source, it.dest, .{}, 0);
        check(drawn && !diagnostic, tprint("mirror %: %", it_index, diagnostic));
    }
    present(owner, title, tprint("%/mirrored.bmp", output), 0, 1, mirrored);
}

stale_reason :: (stale: mrknlib.Texture2D) -> string {
    drawn, diagnostic := mrknlib.draw_texture(stale, .{320, 100});
    check(!drawn, "reject stale texture");
    return diagnostic;
}

check_bad_region :: (atlas: mrknlib.Texture2D) {
    drawn, diagnostic := mrknlib.draw_texture(atlas, .{math.FLOAT32_NAN, 1, 2, 1}, .{300, 80, 40, 20}, .{0, 0}, 0);
    check(!drawn && contains(diagnostic, "source rectangle") && contains(diagnostic, "finite"),
          tprint("reject region with a corrective diagnostic: %", diagnostic));
    print("Rejected source region: %\n", diagnostic);
}

check_diagnostic_lifetime :: (atlas: mrknlib.Texture2D, stale: mrknlib.Texture2D) {
    owner := begin();
    diagnostic := stale_reason(stale);
    check(contains(diagnostic, "already unloaded"), diagnostic);
    check_bad_region(atlas);
    check(contains(diagnostic, "already unloaded"), "keep the stale texture diagnostic after an invalid region draw");
    drawn, error := mrknlib.draw_texture(atlas, .{200, 120});
    check(drawn && !error, error);
    check(contains(diagnostic, "already unloaded"), "keep the stale texture diagnostic after a successful sprite draw");
    drawn, error = mrknlib.draw_text("A", 20, 20, 10, mrknlib.WHITE);
    check(drawn && !error, error);
    check(contains(diagnostic, "Load a texture"), "keep the corrective action after drawing text");

    retained := copy_string(diagnostic);
    defer free(retained);
    cancelled, cancel_error := mrknlib.cancel_frame(owner);
    check(cancelled && !cancel_error, cancel_error);
    reset_temporary_storage();
    check(contains(retained, "already unloaded") && contains(retained, "Load a texture"),
          "retain the stale texture diagnostic through a temporary storage reset");
    print("Retained sprite diagnostic after reset: %\n", retained);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: sprite-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib sprite checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    a := open_fixture(title);
    b, error := mrknlib.load_texture_from_image(.{data = u8.[216, 54, 189, 85], width = 1, height = 1});
    check(b.id != 0 && !error, error);
    for limit: s32.[1, 0] {
        suffix := ifx limit == 1 then "-ref" else "";
        owner := begin(limit);
        drawn, diagnostic := mrknlib.draw_texture(a, .{1, 1, 2, 2}, .{100, 95, 120, 80}, .{30, 60}, 90, .{85, 170, 255, 255});
        check(drawn && !diagnostic, tprint("quarter turn: %", diagnostic));
        drawn, diagnostic = mrknlib.draw_texture(a, .{1, 1, 2, 2}, .{262, 115, 110, 80}, .{55, 40}, 36.869897);
        check(drawn && !diagnostic, tprint("oblique: %", diagnostic));
        present(owner, title, tprint("%/atlas%.bmp", args[1], suffix), 0, ifx limit == 1 then 2 else 1, transforms);

        owner = begin(limit);
        drawn, diagnostic = mrknlib.draw_texture(a, .{1, 1, 1, 1}, .{20, 40, 360, 160}, .{0, 0}, 0);
        check(drawn && !diagnostic, tprint("base A: %", diagnostic));
        drawn, diagnostic = mrknlib.draw_texture(a, .{2, 1, 1, 1}, .{60, 40, 320, 160}, .{0, 0}, 0);
        check(drawn && !diagnostic, tprint("overlay A: %", diagnostic));
        drawn, diagnostic = mrknlib.draw_texture(b, .{0, 0, 1, 1}, .{100, 40, 280, 160}, .{}, 0);
        check(drawn && !diagnostic, tprint("overlay B: %", diagnostic));
        drawn, diagnostic = mrknlib.draw_texture(a, .{1, 2, 1, 1}, .{140, 40, 240, 160}, .{0, 0}, 0, .{255, 255, 255, 85});
        check(drawn && !diagnostic, tprint("A over B: %", diagnostic));
        mrknlib.draw_rectangle(180, 90, 170, 60, .{246, 183, 27, 255});
        mrknlib.draw_rectangle(220, 90, 100, 60, .{30, 87, 207, 85});
        drawn, diagnostic = mrknlib.draw_texture(a, .{2, 1, 1, 1}, .{245, 90, 50, 60}, .{0, 0}, 0, .{255, 255, 255, 153});
        check(drawn && !diagnostic, tprint("A over rectangles: %", diagnostic));
        present(owner, title, tprint("%/order%.bmp", args[1], suffix), 2, ifx limit == 1 then 7 else 5, blend);
    }

    owner := begin();
    drawn, diagnostic := mrknlib.draw_texture(b, .{400, 40});
    check(drawn && !diagnostic, tprint("accept offscreen sprite without a draw: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(a, .{-20, 40}, 0, 20);
    check(drawn && !diagnostic, tprint("clipped atlas: %", diagnostic));
    check(mrknlib.unload_texture(a), "release queued atlas");
    print("Released queued atlas %\n", a.id);
    drawn, diagnostic = mrknlib.draw_texture(a, .{});
    check(!drawn && diagnostic, tprint("reject released atlas: %", diagnostic));
    c, reason := mrknlib.load_texture_from_image(.{data = u8.[24, 223, 199, 255], width = 1, height = 1});
    check(c.id != 0 && !reason, reason);
    drawn, diagnostic = mrknlib.draw_texture(a, .{});
    check(!drawn && diagnostic && !mrknlib.unload_texture(a), tprint("reject stale atlas after replacement: %", diagnostic));
    drawn, diagnostic = mrknlib.draw_texture(c, .{0, 0, 1, 1}, .{120, 40, 160, 80}, .{}, 0);
    check(drawn && !diagnostic, tprint("draw replacement: %", diagnostic));
    present(owner, title, tprint("%/released.bmp", args[1]), 0, 2, replacement);

    begin();
    drawn, diagnostic = mrknlib.draw_texture(c, .{});
    check(drawn && !diagnostic && mrknlib.unload_texture(c), tprint("discard frame with released sprite: %", diagnostic));
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && !mrknlib.frame_stats().native_draws, "reset on close");

    reopened := open_fixture(title);
    owner = begin();
    reject_invalid(reopened, b);
    drawn, diagnostic = mrknlib.draw_texture(reopened, .{200, 120});
    check(drawn && !diagnostic, tprint("whole texture at unit scale: %", diagnostic));
    check_bad_region(reopened);
    diagnostic = stale_reason(b);
    check(contains(diagnostic, "already unloaded") && contains(diagnostic, "Load a texture"),
          tprint("propagate stale texture and corrective action: %", diagnostic));
    print("Rejected stale texture: %\n", diagnostic);
    drawn, diagnostic = mrknlib.draw_texture(reopened, .{1, 1, 2, 1}, .{136, 148, 128, 64}, .{0, 0}, 0);
    check(drawn && !diagnostic, tprint("wide atlas region: %", diagnostic));
    present(owner, title, tprint("%/restart.bmp", args[1]), 0, 1, fresh);
    check_mirrors(reopened, title, args[1]);
    check_diagnostic_lifetime(reopened, b);
    check(mrknlib.unload_texture(reopened), "release after restart");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close after restart");
    print("PASS % sprites\n", renderer_protocol_backend(DRAWING_RENDERER));
}
