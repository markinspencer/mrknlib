#import "Basic";
mrknlib :: #import "mrknlib";

show_targets :: () -> string {
    ok, error := mrknlib.open_window("mrknlib targets", 640, 320);
    if !ok return error;
    defer mrknlib.close_window();

    scene: mrknlib.Texture;
    scene, error = mrknlib.create_render_target(48, 32);
    if error return error;
    defer mrknlib.release_texture(scene);

    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        ok, error = mrknlib.begin_target(scene, .{255, 149, 105, 255});
        if !ok return error;
        draw_coast();
        ok, error = mrknlib.end_target();
        if !ok return error;

        ok, error = mrknlib.draw_sprite(scene, .{48, 128}, scale = .{2, 2});
        if !ok return error;
        ok, error = mrknlib.draw_sprite(scene, .{208, 32}, scale = .{8, 8});
        if !ok return error;
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

draw_coast :: () {
    sunlight :: mrknlib.Color.{255, 235, 152, 255};
    ink :: mrknlib.Color.{32, 39, 69, 255};
    red :: mrknlib.Color.{212, 52, 68, 255};

    mrknlib.draw_circle(.{34, 15}, 7, sunlight);
    mrknlib.draw_rectangle(0, 19, 48, 13, .{15, 139, 149, 255});
    mrknlib.draw_rectangle(29, 20, 10, 1, sunlight);
    mrknlib.draw_rectangle(32, 23, 5, 1, sunlight);
    mrknlib.draw_rectangle(0, 22, 21, 10, ink);
    mrknlib.draw_rectangle(0, 26, 25, 6, ink);
    mrknlib.draw_rectangle(8, 9, 6, 13, .{255, 245, 229, 255});
    mrknlib.draw_rectangle(8, 13, 6, 4, red);
    mrknlib.draw_rectangle(7, 8, 8, 2, ink);
    mrknlib.draw_rectangle(9, 5, 4, 3, sunlight);
    mrknlib.draw_rectangle(8, 3, 6, 2, red);
}

main :: () {
    error := show_targets();
    if error {
        print("%\n", error);
        exit(1);
    }
}
