#import "Basic";
#import "String";
Win :: #import "Windows";
m :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

TITLE :: "mrknlib draw scope check";
WIDTH :: 128;
HEIGHT :: 96;
BLACK :: m.Color.{0, 0, 0, 255};
WHITE :: m.Color.{255, 255, 255, 255};
RED :: m.Color.{255, 0, 0, 255};
GREEN :: m.Color.{0, 255, 0, 255};
BLUE :: m.Color.{0, 0, 255, 255};
VIEW :: m.Camera3D.{target = .{0, 0, -1}, fovy = 60};

check :: (ok: bool, detail: string) {
    if ok return;
    print("FAIL %\n", detail);
    m.close_window();
    exit(1);
}

check_stats :: (rectangles: s64, draws: s64) {
    stats := m.frame_stats();
    check(stats.rectangle_calls == rectangles && stats.native_draws == draws,
          tprint("expected % rectangle calls and % native draws, got %", rectangles, draws, stats));
    print("Rectangle calls %, native draws %\n", stats.rectangle_calls, stats.native_draws);
}

start :: (limit: s32 = 0) -> m.FrameOwner {
    m.poll_input_events();
    owner, error := m.begin_frame(BLACK, rectangle_batch_limit = limit);
    check(owner.status == .READY && !error, error);
    return owner;
}

finish :: (owner: m.FrameOwner, rectangles: s64, draws: s64) {
    _, error, ok := m.end_frame(owner);
    check(ok && !error, error);
    check_stats(rectangles, draws);
}

reject :: (ok: bool, error: string, operation: string, recovery: string) {
    check(!ok && contains(error, operation) && contains(error, recovery),
          tprint("expected % to direct the caller to %, got %", operation, recovery, error));
    print("%\n", error);
}

check_rejections :: (texture: m.Texture2D, recovery: string) {
    rect_ok, rect_error := m.draw_rectangle(8, 12, 12, 6, WHITE);
    ok, error := m.draw_line(.{24, 12}, .{36, 12}, 2, WHITE);
    reject(ok, error, "draw_line()", recovery);
    circle_ok, circle_error := m.draw_circle(.{48, 18}, 4, WHITE);
    ok, error = m.draw_circle_lines(.{60, 18}, 4, 2, WHITE);
    reject(ok, error, "draw_circle_lines()", recovery);
    ok, error = m.draw_texture(texture, .{72, 12}, 0, 3);
    reject(ok, error, "draw_texture()", recovery);
    ok, error = m.draw_text(m.get_font_default(), "A", .{84, 12}, xx (m.get_font_default().base_size), 0, m.WHITE);
    reject(ok, error, "draw_text()", recovery);
    ok, error = m.draw_text("B", 96, 12, 10, m.WHITE);
    reject(ok, error, "draw_text()", recovery);
    reject(rect_ok, rect_error, "draw_rectangle()", recovery);
    reject(circle_ok, circle_error, "draw_circle()", recovery);

    saved_rect, saved_circle: string;
    {
        push_allocator(context.default_allocator);
        saved_rect = copy_string(rect_error);
        saved_circle = copy_string(circle_error);
    }
    defer free(saved_rect.data, context.default_allocator);
    defer free(saved_circle.data, context.default_allocator);
    reset_temporary_storage();
    check(contains(saved_rect, "draw_rectangle()") && contains(saved_rect, recovery), saved_rect);
    check(contains(saved_circle, "draw_circle()") && contains(saved_circle, recovery), saved_circle);
}

check_clipping :: (texture: m.Texture2D) {
    ok, error := m.draw_rectangle(-24, 12, 12, 6, WHITE);
    check(ok && !error, error);
    ok, error = m.draw_line(.{-24, 12}, .{-12, 12}, 2, WHITE);
    check(ok && !error, error);
    ok, error = m.draw_circle(.{-24, 18}, 4, WHITE);
    check(ok && !error, error);
    ok, error = m.draw_circle_lines(.{-24, 18}, 4, 2, WHITE);
    check(ok && !error, error);
    ok, error = m.draw_texture(texture, .{-24, 12}, 0, 3);
    check(ok && !error, error);
    ok, error = m.draw_text(m.get_font_default(), "A", .{-24, 12}, xx (m.get_font_default().base_size), 0, m.WHITE);
    check(ok && !error, error);
}

white_box :: (x: s64, y: s64) -> [3] u8 {
    if 8 <= x && x < 20 && 12 <= y && y < 18 return .[255, 255, 255];
    return .[0, 0, 0];
}

layer_colors :: (x: s64, y: s64) -> [3] u8 {
    if 22 <= x && x < 28 && 36 <= y && y < 40 return .[255, 255, 255];
    if 20 <= x && x < 30 && 34 <= y && y < 42 return .[0, 0, 255];
    if 16 <= x && x < 40 && 37 <= y && y < 39 return .[0, 255, 0];
    if 16 <= x && x < 40 && 32 <= y && y < 44 return .[255, 0, 0];
    return .[0, 0, 0];
}

layers :: (path: string, texture: m.Texture2D, limit: s32, draws: s64) {
    owner := start(limit);
    ok, error := m.draw_rectangle(16, 32, 24, 12, RED);
    check(ok && !error, error);
    check_clipping(texture);
    ok, error = m.draw_line(.{16, 38}, .{40, 38}, 2, GREEN);
    check(ok && !error, error);
    ok, error = m.draw_texture(texture, .{0, 0, 1, 1}, .{20, 34, 10, 8}, .{}, 0, BLUE);
    check(ok && !error, error);
    m.draw_rectangle(22, 36, 6, 4, WHITE);
    finish(owner, 3, draws);
    check(capture.check_image(TITLE, path, WIDTH, HEIGHT, layer_colors), path);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "pass an existing output directory");
    output := args[1];
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(WIDTH, HEIGHT, TITLE);
    check(ok && !error, error);
    check(m.set_clip_planes(0.1, 1000), "set clip planes");
    defer m.close_window();
    width, height := m.get_render_width(), m.get_render_height();
    check(width == WIDTH && height == HEIGHT, "use one drawable pixel per logical unit");

    texture, texture_error := m.load_texture_from_image(.{data = u8.[255, 255, 255, 255], width = 1, height = 1});
    check(texture.id != 0 && !texture_error, texture_error);
    defer m.unload_texture(texture);
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    print("BEGIN before-frame\n");
    check_rejections(texture, "begin_drawing()");
    check_stats(0, 0);
    print("END before-frame\n");

    print("BEGIN reference\n");
    owner := start();
    finish(owner, 0, 0);
    check(capture.check_clear(TITLE, tprint("%/reference.bmp", output), .[0, 0, 0]), "reference capture");
    print("END reference\n");

    print("BEGIN misplaced\n");
    owner = start();
    ok, error = m.begin_mode_3d(VIEW);
    check(ok && !error, error);
    check_rejections(texture, "end_mode_3d()");
    ok, error = m.end_mode_3d();
    check(ok && !error, error);
    finish(owner, 1, 0);
    check(capture.check_clear(TITLE, tprint("%/misplaced.bmp", output), .[0, 0, 0]), "misplaced capture");
    print("END misplaced\n");

    print("BEGIN corrected\n");
    owner = start();
    ok, error = m.begin_mode_3d(VIEW);
    check(ok && !error, error);
    ok, error = m.end_mode_3d();
    check(ok && !error, error);
    check_clipping(texture);
    ok, error = m.draw_rectangle(8, 12, 12, 6, WHITE);
    check(ok && !error, error);
    finish(owner, 2, 1);
    check(capture.check_image(TITLE, tprint("%/corrected.bmp", output), WIDTH, HEIGHT, white_box), "corrected capture");
    print("END corrected\n");

    print("BEGIN cancelled\n");
    owner = start();
    m.draw_rectangle(.{0, 0, WIDTH, HEIGHT}, RED);
    ok, error = m.begin_mode_3d(VIEW);
    check(ok && !error, error);
    ok, error = m.cancel_frame(owner);
    check(ok && !error, error);
    check_rejections(texture, "begin_drawing()");
    check_stats(1, 0);
    check(capture.check_image(TITLE, tprint("%/cancelled.bmp", output), WIDTH, HEIGHT, white_box), "cancelled capture");
    print("END cancelled\n");

    print("BEGIN batched\n");
    layers(tprint("%/batched.bmp", output), texture, 0, 3);
    print("END batched\n");

    print("BEGIN unbatched\n");
    layers(tprint("%/unbatched.bmp", output), texture, 1, 4);
    print("END unbatched\n");

    print("PASS drawing scopes\n");
}
