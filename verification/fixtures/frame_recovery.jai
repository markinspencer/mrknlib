#import "Basic";
#import "String";
Win :: #import "Windows";
m :: #import "mrknlib";
capture :: #import,dir "capture";
#load "renderer_check.jai";

WIDTH :: 320;
HEIGHT :: 192;
RESIZED_WIDTH :: 400;
RESIZED_HEIGHT :: 240;
OLD :: m.Color.{17, 83, 211, 255};
BACKGROUND :: m.Color.{17, 24, 39, 255};
MARKER :: m.Color.{240, 168, 96, 255};
TARGET :: m.Color.{39, 170, 99, 255};
ABANDONED :: m.Color.{255, 0, 255, 255};
CAMERA :: m.Camera3.{near = 1, far = 8};
Scope :: enum { VIEW; TARGET; EFFECT; }

#if DRAWING_RENDERER == .D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}

check :: (condition: bool, detail: string) {
    if condition return;
    print("FAIL %\n", detail);
    m.close_window();
    exit(1);
}

stats_are :: (rectangles: s64, draws: s64) -> bool {
    stats := m.frame_stats();
    return stats.rectangle_calls == rectangles && stats.native_draws == draws;
}

start :: (background: m.Color) -> m.Frame_Owner {
    owner, error := m.begin_frame(background);
    check(owner.status == .READY && !error, tprint("ready frame: %", error));
    return owner;
}

finish :: (owner: m.Frame_Owner) {
    ok, error := m.end_frame(owner);
    check(ok && !error, tprint("present owned frame: %", error));
}

reject_owner :: (owner: m.Frame_Owner, reason: string) {
    presented, present_error := m.end_frame(owner);
    cancelled, cancel_error := m.cancel_frame(owner);
    check(!presented && contains(present_error, reason), tprint("reject end: %", present_error));
    check(!cancelled && contains(cancel_error, reason), tprint("reject cancellation: %", cancel_error));
}

color_at :: (x: s64, y: s64) -> [3] u8 {
    if 8 <= x && x < 56 && 12 <= y && y < 44 return .[240, 168, 96];
    if 96 <= x && x < 128 && 16 <= y && y < 48 return .[39, 170, 99];
    return .[17, 24, 39];
}

finish_recovery :: (owner: m.Frame_Owner, target: m.Texture) {
    m.draw_rectangle(8, 12, 48, 32, MARKER);
    check(m.draw_sprite(target, .{96, 16}, scale = .{16, 16}), m.draw_sprite_error());
    finish(owner);
    check(stats_are(1, 2), "recovery records one rectangle and two draws");
}

inside_scope :: (scope: Scope, target: m.Texture, mesh: m.Mesh, image: m.Texture) -> string {
    if scope == .VIEW {
        ok, error := m.begin_3d(CAMERA);
        if !ok return error;
        ok, error = m.draw_mesh(mesh, image, tint = ABANDONED);
        if !ok return error;
        check(m.release_mesh(mesh) && m.release_texture(image), "release both queued resources");
        ok, error = m.draw_triangle_3d(.{0, 0, -2}, .{1, 0, -2}, .{2, 0, -2}, ABANDONED);
        check(!ok, "reject collinear triangle after queued mesh");
        return error;
    }
    if scope == .TARGET {
        ok, error := m.begin_target(target, ABANDONED);
        if !ok return error;
        m.draw_rectangle(0, 0, 2, 2, ABANDONED);
        ok, error = m.begin_3d(CAMERA);
        check(!ok, "reject view inside target");
        return error;
    }

    ok, error := m.begin_effect(.[0, 0, 0, 1]);
    if !ok return error;
    m.draw_rectangle(0, 0, WIDTH, HEIGHT, ABANDONED);
    drawn := m.draw_sprite(image, .{}, scale = .{0, 1});
    check(!drawn, "reject invalid sprite scale inside effect");
    return m.draw_sprite_error();
}

draw_or_abandon :: (scope: Scope, target: m.Texture, mesh: m.Mesh, image: m.Texture) -> string {
    owner, error := m.begin_frame(ABANDONED);
    if owner.status != .READY return error;
    defer m.cancel_frame(owner);

    m.draw_rectangle(0, 0, WIDTH, HEIGHT, ABANDONED);
    error = inside_scope(scope, target, mesh, image);
    if error return error;
    _, error = m.end_frame(owner);
    return error;
}

check_target :: (target: m.Texture) {
    bytes: [16] u8;
    ok, error := backend.read_texture(target.id, bytes);
    check(ok && !error, tprint("preview of retained target: %", error));
    for byte, index: bytes {
        expected := u8.[39, 170, 99, 255];
        check(byte == expected[index % 4], tprint("target byte % expected %, got %", index, expected[index % 4], byte));
    }
}

check_unwritten :: (target: m.Texture) {
    bytes: [16] u8;
    ok, error := backend.read_texture(target.id, bytes);
    check(!ok && contains(error, "no submitted contents"), tprint("reject unwritten target: %", error));
}

phase :: (kind: string, scope: Scope) {
    print("% %\n", kind, scope);
}

scopes :: (title: string, output: string) -> m.Texture {
    target, target_error := m.create_render_target(2, 2);
    check(target.id != 0 && !target_error, target_error);
    fresh, fresh_error := m.create_render_target(2, 2);
    check(fresh.id != 0 && !fresh_error, fresh_error);
    defer m.release_texture(fresh);
    mesh, mesh_error := m.create_mesh(m.Mesh_Vertex.[.{.{-16, -16, -2}, .{0, 1}}, .{.{16, -16, -2}, .{1, 1}},
                                                    .{.{16, 16, -2}, .{1, 0}}, .{.{-16, 16, -2}, .{0, 0}}],
                                     u32.[0, 1, 2, 0, 2, 3]);
    check(mesh.id != 0 && !mesh_error, mesh_error);
    image, image_error := m.create_texture(1, 1, u8.[17, 83, 211, 255]);
    check(image.id != 0 && !image_error, image_error);

    check_unwritten(fresh);
    prior := start(BACKGROUND);
    ok, error := m.begin_target(target, TARGET);
    check(ok && !error, error);
    ok, error = m.end_target();
    check(ok && !error, error);
    ok, error = m.begin_3d(CAMERA);
    check(ok && !error, error);
    ok, error = m.draw_mesh(mesh, image);
    check(ok && !error, error);
    ok, error = m.end_3d();
    check(ok && !error, error);
    finish(prior);
    check(stats_are(0, 1), "prior frame records a mesh draw");

    phase("BEGIN cancel", .VIEW);
    reason := draw_or_abandon(.VIEW, target, mesh, image);
    phase("END cancel", .VIEW);
    check(reason == "A 3D triangle needs three noncollinear points.", reason);
    check(stats_are(1, 0), "cancel view with one rectangle and zero native draws");
    check(!m.release_mesh(mesh) && !m.release_texture(image), "released handles stay invalid");
    check(capture.check_clear(title, tprint("%/prior-mesh.bmp", output), .[17, 83, 211]),
          "prior GPU submission survives cancel and retirement");
    check_target(target);
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    after_view := start(BACKGROUND);
    reject_owner(prior, "different frame");
    finish_recovery(after_view, target);
    check(capture.check_image(title, tprint("%/after-view.bmp", output), WIDTH, HEIGHT, color_at), "recover from view");

    for output_target, index: m.Texture.[target, fresh] {
        phase("BEGIN cancel", .TARGET);
        reason = draw_or_abandon(.TARGET, output_target, .{}, .{});
        phase("END cancel", .TARGET);
        check(contains(reason, "end_target"), tprint("keep original target error: %", reason));
        check(stats_are(2, 0), "cancel target with two rectangles and zero native draws");
        check(capture.check_image(title, tprint("%/retained-after-target-%.bmp", output, index), WIDTH, HEIGHT, color_at),
              "cancel target leaves previous frame visible");
        check_target(target);
        check_unwritten(fresh);
        after_target := start(BACKGROUND);
        if output_target.id == fresh.id {
            drawn := m.draw_sprite(fresh, .{96, 16});
            sprite_error := m.draw_sprite_error();
            check(!drawn && contains(sprite_error, "Uninitialized render target"),
                  tprint("abandoned fresh target cannot be drawn. Got %", sprite_error));
        }
        finish_recovery(after_target, target);
        check(capture.check_image(title, tprint("%/after-target-%.bmp", output, index), WIDTH, HEIGHT, color_at),
              "recover from abandoned target scope");
    }

    phase("BEGIN cancel", .EFFECT);
    reason = draw_or_abandon(.EFFECT, target, .{}, target);
    phase("END cancel", .EFFECT);
    check(reason == "Both sprite scale factors must be positive.", reason);
    check(stats_are(2, 0), "cancel effect with two rectangles and zero native draws");
    reset_temporary_storage();
    check(reason == "Both sprite scale factors must be positive." && m.draw_sprite_error() == reason,
          "sprite diagnostic survives cancellation and temporary storage reset");
    check(capture.check_image(title, tprint("%/retained-after-effect.bmp", output), WIDTH, HEIGHT, color_at),
          "cancel effect leaves previous frame visible");
    after_effect := start(BACKGROUND);
    sprite_error := m.draw_sprite_error();
    check(!sprite_error, tprint("ready frame clears prior sprite error before drawing. Got %", sprite_error));
    finish_recovery(after_effect, target);
    check(capture.check_image(title, tprint("%/after-effect.bmp", output), WIDTH, HEIGHT, color_at), "recover from effect");
    return target;
}

wait_size :: (width: s32, height: s32) {
    deadline := Win.GetTickCount64() + 5000;
    while true {
        m.poll_events();
        w, h := m.drawable_size();
        if w == width && h == height return;
        check(!m.window_should_close() && Win.GetTickCount64() < deadline, tprint("drawable %x%, expected %x%", w, h, width, height));
        sleep_milliseconds(1);
    }
}

resize_abort :: (title: string, output: string, target: m.Texture) {
    hwnd := Win.FindWindowA(null, temp_c_string(title));
    check(hwnd != null, "find our fixture window");
    client, outer: Win.RECT;
    check(Win.GetClientRect(hwnd, *client) && Win.GetWindowRect(hwnd, *outer), "measure window for resize");

    during_resize := start(ABANDONED);
    m.draw_rectangle(0, 0, WIDTH, HEIGHT, ABANDONED);
    check(Win.SetWindowPos(hwnd, null, 0, 0, RESIZED_WIDTH + outer.right - outer.left - client.right,
          RESIZED_HEIGHT + outer.bottom - outer.top - client.bottom, Win.SWP_NOACTIVATE | Win.SWP_NOMOVE | Win.SWP_NOZORDER) != 0,
          "resize inside an owned frame");
    wait_size(RESIZED_WIDTH, RESIZED_HEIGHT);
    print("BEGIN cancel resize\n");
    ok, error := m.cancel_frame(during_resize);
    print("END cancel resize\n");
    check(ok && !error && stats_are(1, 0), "cancel after native resize");
    previous := m.renderer_info();
    check(previous.width == WIDTH && previous.height == HEIGHT, "cancel keeps the previous swapchain extent");
    after_resize := start(BACKGROUND);
    reject_owner(during_resize, "different frame");
    finish_recovery(after_resize, target);
    check(capture.check_image(title, tprint("%/after-resize.bmp", output), RESIZED_WIDTH, RESIZED_HEIGHT, color_at),
          "recovery uses resized drawable and default coordinates");

    before_minimize := start(ABANDONED);
    m.draw_rectangle(0, 0, WIDTH, HEIGHT, ABANDONED);
    Win.ShowWindow(hwnd, Win.SW_SHOWMINNOACTIVE);
    wait_size(0, 0);
    ok, error = m.end_frame(before_minimize);
    check(!ok && !error && stats_are(1, 0), "end consumes the owner when drawable is minimized");
    reject_owner(before_minimize, "no active frame");

    skipped, skip_error := m.begin_frame(ABANDONED);
    check(skipped.status == .SKIPPED && !skip_error && stats_are(1, 0), "begin reports a skip and preserves counters");
    reject_owner(skipped, "ready frame owner");
    Win.ShowWindow(hwnd, Win.SW_SHOWNOACTIVATE);
    wait_size(RESIZED_WIDTH, RESIZED_HEIGHT);
    ready := start(BACKGROUND);
    reject_owner(skipped, "ready frame owner");
    finish(ready);
    reject_owner(ready, "no active frame");
    check(stats_are(0, 0), "rejected cleanup after submission leaves clear stats");
    check(capture.check_clear(title, tprint("%/after-restore.bmp", output), .[17, 24, 39]), "clear after skipped begin");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: frame_recovery.exe OUTPUT_DIRECTORY");
    title := sprint("mrknlib frame recovery %", Win.GetCurrentProcessId());
    defer free(title);
    failed, failed_error := m.begin_frame(ABANDONED);
    check(failed.status == .FAILED && failed_error && stats_are(0, 0), "closed window gives a failed begin");
    reject_owner(.{}, "ready frame owner");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");

    ok, error := m.open_window(title, WIDTH, HEIGHT);
    check(ok && !error, error);
    m.poll_events();
    target := scopes(title, args[1]);
    resize_abort(title, args[1], target);
    check(m.release_texture(target), "release initialized target");
    closing := start(ABANDONED);
    m.draw_rectangle(0, 0, WIDTH, HEIGHT, ABANDONED);
    m.close_window();
    check(stats_are(0, 0), "close resets counts and discards unfinished owner");
    reject_owner(closing, "no active frame");

    ok, error = m.open_window(title, WIDTH, HEIGHT);
    check(ok && !error, error);
    m.poll_events();
    new_owner := start(OLD);
    reject_owner(closing, "different frame");
    reject_owner(failed, "ready frame owner");
    finish(new_owner);
    check(capture.check_clear(title, tprint("%/reopened.bmp", args[1]), .[17, 83, 211]), "new window frames own their work");
    m.close_window();
    print("PASS % frame ownership and recovery\n", renderer_protocol_backend(DRAWING_RENDERER));
}
