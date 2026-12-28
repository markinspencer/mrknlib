#import "Basic";
#import "mrknlib";
Win :: #import "Windows";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
capture :: #import,dir "capture";

TITLE :: "mrknlib kept targets";
WIDTH :: 320;
HEIGHT :: 200;
PANEL :: Color.{20, 30, 40, 255};
PAPER :: Color.{100, 50, 200, 255};
STEPS :: 8;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_rejected :: (ok: bool, error: string, expected: string) {
    check(!ok && error == expected, tprint("expected the error '%', got '%'", expected, error));
}

new_target :: (width: s32, height: s32) -> RenderTexture2D {
    target, error := load_render_texture(width, height);
    check(is_render_texture_valid(target), error);
    return target;
}

start :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
}

finish :: () {
    ok, error := end_texture_mode();
    check(ok, error);
}

box :: (x: s32, y: s32, width: s32, height: s32, color: Color) {
    ok, error := draw_rectangle(xx x, xx y, xx width, xx height, color);
    check(ok, error);
}

show :: (target: RenderTexture2D, x: s32, y: s32) {
    ok, error := draw_texture(target.texture, x, y);
    check(ok, error);
}

present :: () {
    ok, error := end_drawing();
    check(ok, error);
}

extend_trail :: (trail: RenderTexture2D, step: s32) {
    start(trail);
    box(step * 10, 0, 10, 20, step_color(step));
    finish();
}

step_color :: (step: s64) -> Color {
    return .{xx (250 - step * 30), xx (step * 30), 120, 255};
}

add_light :: (light: RenderTexture2D) {
    start(light);
    begin_blend_mode(.ADDITIVE);
    box(0, 0, 40, 20, .{5, 10, 20, 255});
    end_blend_mode();
    finish();
}

draw_in_two_parts :: (parts: RenderTexture2D) {
    start(parts);
    clear_background(PAPER);
    box(0, 0, 20, 20, RED);
    finish();
    show(parts, 10, 70);
    start(parts);
    finish();
    start(parts);
    box(20, 0, 20, 20, GREEN);
    clear_background(PAPER);
    box(10, 10, 20, 20, BLACK);
    finish();
    start(parts);
    box(30, 0, 10, 10, WHITE);
    finish();
    show(parts, 60, 70);
}

clear_a_new_target_in_a_clip :: () {
    fresh := new_target(40, 40);
    start(fresh);
    begin_scissor_mode(10, 10, 20, 20);
    ok, error := clear_background(.{0, 255, 0, 51});
    check(ok, error);
    end_scissor_mode();
    finish();
    show(fresh, 110, 70);
    check(unload_render_texture(fresh), "unload a target that is still drawn in this frame");
}

show_an_empty_target :: () {
    empty := new_target(40, 40);
    ok, error := draw_texture(empty.texture, 160, 70);
    check_rejected(ok, error, "This render texture has no contents. Draw into it after begin_texture_mode() first.");
    start(empty);
    finish();
    show(empty, 160, 70);
    check(unload_render_texture(empty), "unload an empty target");
}

blend_with_a_cleared_alpha :: () {
    begin_scissor_mode(210, 70, 40, 40);
    clear_background(.{200, 100, 50, 51});
    set_blend_factors(.DST_ALPHA, .ONE_MINUS_DST_ALPHA, .ADD);
    ok, error := begin_blend_mode(.CUSTOM);
    check(ok, error);
    box(230, 70, 20, 40, .{0, 200, 250, 255});
    end_blend_mode();
    end_scissor_mode();
}

draw_scene :: (trail: RenderTexture2D, light: RenderTexture2D, parts: RenderTexture2D) {
    box(0, 0, WIDTH, HEIGHT, MAGENTA);
    clear_background(PANEL);
    show(trail, 10, 10);
    show(light, 110, 10);
    draw_in_two_parts(parts);
    clear_a_new_target_in_a_clip();
    show_an_empty_target();
    blend_with_a_cleared_alpha();
}

expected_color :: (x: s64, y: s64) -> Color {
    inside :: (left: s64, top: s64, width: s64, height: s64) -> bool #expand {
        return x >= left && y >= top && x < left + width && y < top + height;
    }
    if inside(10, 10, STEPS * 10, 20) return step_color((x - 10) / 10);
    if inside(110, 10, 40, 20) return .{STEPS * 5, STEPS * 10, STEPS * 20, 255};
    if inside(10, 70, 20, 20) return RED;
    if inside(90, 70, 10, 10) return WHITE;
    if inside(70, 80, 20, 20) return BLACK;
    if inside(10, 70, 40, 40) || inside(60, 70, 40, 40) return PAPER;
    if inside(120, 80, 20, 20) return .{16, 75, 32, 255};
    if inside(230, 70, 20, 40) return .{160, 120, 90, 255};
    if inside(210, 70, 20, 40) return .{200, 100, 50, 255};
    return PANEL;
}

expected :: (x: s64, y: s64) -> [3] u8 {
    color := expected_color(x, y);
    return .[color.r, color.g, color.b];
}

discard_a_frame :: (trail: RenderTexture2D, unused: RenderTexture2D) {
    begin_drawing();
    for RenderTexture2D.[trail, unused] {
        start(it);
        clear_background(MAGENTA);
        box(0, 0, 80, 20, WHITE);
        finish();
    }
    begin_mode_2d(.{});
    ok, error := end_drawing();
    check_rejected(ok, error, "Frame discarded. Call end_mode_2d() before the frame ends.");
}

draw_in_a_new_window :: (file: string) {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    trail := new_target(STEPS * 10, 20);
    light := new_target(40, 20);
    parts := new_target(40, 40);
    unused := new_target(80, 20);
    for step: 0..STEPS - 1 {
        extend_trail(trail, xx step);
        if step % 2 begin_drawing();
        add_light(light);
        if step % 2 == 0 begin_drawing();
        clear_background(PANEL);
        present();
        discard_a_frame(trail, unused);
    }
    begin_drawing();
    ok, error = draw_texture(unused.texture, 0, 0);
    check_rejected(ok, error, "This render texture has no contents. Draw into it after begin_texture_mode() first.");
    present();
    for 1..3 {
        begin_drawing();
        draw_scene(trail, light, parts);
        present();
    }
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
}

lose_the_renderer_with_a_waiting_drawing :: (file: string) {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    target := new_target(16, 16);
    begin_drawing();
    start(target);
    box(0, 0, 16, 16, PAPER);
    finish();
    present();
    begin_drawing();
    start(target);
    box(0, 0, 8, 8, PANEL);
    finish();
    error = graphics.backend.shutdown();
    check(!error, error);
    ok, error = end_drawing();
    check_rejected(ok, error, "Renderer reset before presentation. Recreate the render targets.");
    check(!is_render_texture_valid(target), "a lost renderer takes its render textures along");
    for 1..3 {
        begin_drawing();
        clear_background(PAPER);
        present();
    }
    check(capture.check_clear(TITLE, file, .[PAPER.r, PAPER.g, PAPER.b]), file);
    close_window();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: kept_targets.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    draw_in_a_new_window(tprint("%/kept-targets.bmp", args[1]));
    draw_in_a_new_window(tprint("%/kept-targets-reopened.bmp", args[1]));
    lose_the_renderer_with_a_waiting_drawing(tprint("%/after-lost-renderer.bmp", args[1]));
    print("PASS kept targets\n");
}
