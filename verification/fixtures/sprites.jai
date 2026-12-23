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

open_fixture :: (title: string) -> mrknlib.Texture {
    ok, error := mrknlib.open_window(title, 400, 240);
    check(ok && !error, tprint("open_window %", error));
    mrknlib.poll_events();
    w, h := mrknlib.window_size();
    check(w == 400 && h == 240, tprint("expected 400x240 logical units, got %x%", w, h));
    atlas, reason := mrknlib.create_texture(4, 4, ATLAS);
    check(atlas.id != 0 && !reason, reason);
    check(!mrknlib.draw_sprite(atlas, .{}), "reject draw outside frame");
    return atlas;
}

begin :: (limit: s32 = 0) -> mrknlib.Frame_Owner {
    mrknlib.poll_events();
    owner, error := mrknlib.begin_frame(.{18, 36, 54, 255}, limit);
    check(owner.status == .READY && !error, tprint("begin_frame %", error));
    return owner;
}

present :: (owner: mrknlib.Frame_Owner, title: string, file: string, rectangles: s64, draws: s64,
            rgb_at: (x: s64, y: s64) -> [3] u8) {
    ok, error := mrknlib.end_frame(owner);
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

fresh :: (x: s64, y: s64) -> [3] u8 {
    if x >= 200 && x < 204 && y >= 120 && y < 124 return cell(x - 200, y - 120);
    if x >= 136 && x < 264 && y >= 148 && y < 212 return cell(1 + (x - 136) / 64, 1);
    return .[18, 36, 54];
}

reject_invalid :: (atlas: mrknlib.Texture, stale: mrknlib.Texture) {
    sources := mrknlib.Sprite_Source.[.{-1,0,1,1}, .{0,-1,1,1}, .{0,0,0,1}, .{0,0,1,0},
                                     .{1,1,0,0}, .{1,1,-1,1}, .{1,1,1,-1}, .{3,1,2,1}, .{1,3,1,2},
                                     .{0x7fffffff,0,2,1}, .{0,2,1,0x7fffffff}];
    for source: sources {
        check(!mrknlib.draw_sprite(atlas, .{}, source), tprint("reject source %", source));
    }
    altered := atlas;
    altered.width = 1000;
    check(!mrknlib.draw_sprite(altered, .{}, .{4, 0, 1, 1}), "check bounds against uploaded texture");
    check(!mrknlib.draw_sprite(.{}, .{}), "reject zero texture");
    check(!mrknlib.draw_sprite(stale, .{}), "reject texture from closed window");
    check(!mrknlib.draw_sprite(atlas, .{math.FLOAT32_NAN, 0}), "reject NaN position");
    check(!mrknlib.draw_sprite(atlas, .{}, origin = .{0, math.FLOAT32_INFINITY}), "reject infinite origin");
    check(!mrknlib.draw_sprite(atlas, .{}, rotation = math.FLOAT32_NAN), "reject NaN angle");
    check(!mrknlib.draw_sprite(atlas, .{}, scale = .{0, 1}), "reject zero scale");
    check(!mrknlib.draw_sprite(atlas, .{}, scale = .{1, -1}), "reject negative scale");
    check(!mrknlib.draw_sprite(atlas, .{}, scale = .{1, math.FLOAT32_INFINITY}), "reject infinite scale");
    check(!mrknlib.draw_sprite(atlas, .{}, scale = .{math.FLOAT32_MAX, 1}), "reject transformed overflow");
    print("Rejected % source rectangles, invalid textures and transforms\n", sources.count);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: sprite-check.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib sprite checks %", Win.GetCurrentProcessId());
    defer free(title);
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    a := open_fixture(title);
    b, error := mrknlib.create_texture(1, 1, u8.[216, 54, 189, 85]);
    check(b.id != 0 && !error, error);
    for limit: s32.[1, 0] {
        suffix := ifx limit == 1 then "-ref" else "";
        owner := begin(limit);
        check(mrknlib.draw_sprite(a, .{100, 95}, .{1, 1, 2, 2}, .{0.5, 1.5}, .{60, 40},
                                  math.PI / 2, .{85, 170, 255, 255}), "quarter turn");
        check(mrknlib.draw_sprite(a, .{262, 115}, .{1, 1, 2, 2}, .{1, 1}, .{55, 40}, 0.6435011), "oblique");
        present(owner, title, tprint("%/atlas%.bmp", args[1], suffix), 0, ifx limit == 1 then 2 else 1, transforms);

        owner = begin(limit);
        check(mrknlib.draw_sprite(a, .{20, 40}, .{1, 1, 1, 1}, scale = .{360, 160}), "base A");
        check(mrknlib.draw_sprite(a, .{60, 40}, .{2, 1, 1, 1}, scale = .{320, 160}), "overlay A");
        check(mrknlib.draw_sprite(b, .{100, 40}, scale = .{280, 160}), "overlay B");
        check(mrknlib.draw_sprite(a, .{140, 40}, .{1, 2, 1, 1}, scale = .{240, 160},
                                  tint = .{255, 255, 255, 85}), "A over B");
        mrknlib.draw_rectangle(180, 90, 170, 60, .{246, 183, 27, 255});
        mrknlib.draw_rectangle(220, 90, 100, 60, .{30, 87, 207, 85});
        check(mrknlib.draw_sprite(a, .{245, 90}, .{2, 1, 1, 1}, scale = .{50, 60},
                                  tint = .{255, 255, 255, 153}), "A over rectangles");
        present(owner, title, tprint("%/order%.bmp", args[1], suffix), 2, ifx limit == 1 then 7 else 5, blend);
    }

    owner := begin();
    check(mrknlib.draw_sprite(b, .{400, 40}), "accept offscreen sprite without a draw");
    check(mrknlib.draw_sprite(a, .{-20, 40}, scale = .{20, 20}), "clipped atlas");
    check(mrknlib.release_texture(a), "release queued atlas");
    print("Released queued atlas %\n", a.id);
    check(!mrknlib.draw_sprite(a, .{}), "reject released atlas");
    c, reason := mrknlib.create_texture(1, 1, u8.[24, 223, 199, 255]);
    check(c.id != 0 && !reason, reason);
    check(!mrknlib.draw_sprite(a, .{}) && !mrknlib.release_texture(a), "reject stale atlas after replacement");
    check(mrknlib.draw_sprite(c, .{120, 40}, scale = .{160, 80}), "draw replacement");
    present(owner, title, tprint("%/released.bmp", args[1]), 0, 2, replacement);

    begin();
    check(mrknlib.draw_sprite(c, .{}) && mrknlib.release_texture(c), "discard frame with released sprite");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && !mrknlib.frame_stats().native_draws, "reset on close");

    reopened := open_fixture(title);
    owner = begin();
    reject_invalid(reopened, b);
    check(mrknlib.draw_sprite(reopened, .{200, 120}), "whole texture at unit scale");
    check(mrknlib.draw_sprite(reopened, .{136, 148}, .{1, 1, 2, 1}, scale = .{64, 64}), "wide atlas region");
    present(owner, title, tprint("%/restart.bmp", args[1]), 0, 1, fresh);
    check(mrknlib.release_texture(reopened), "release after restart");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "close after restart");
    print("PASS % sprites\n", renderer_protocol_backend(DRAWING_RENDERER));
}
