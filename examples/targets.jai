#import "Basic";
mrknlib :: #import "mrknlib";

show_targets :: () -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 320, "mrknlib targets");
    if !ok return error;
    defer mrknlib.close_window();

    scene: mrknlib.RenderTexture2D;
    scene, error = mrknlib.load_render_texture(48, 32);
    if error return error;
    defer mrknlib.unload_render_texture(scene);

    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{17, 24, 39, 255});
        ok, error = mrknlib.begin_texture_mode(scene);
        if error return error;
        mrknlib.clear_background(.{255, 149, 105, 255});
        draw_coast();
        ok, error = mrknlib.end_texture_mode();
        if !ok return error;

        ok, error = mrknlib.draw_texture(scene.texture, .{48, 128}, 0, 2);
        if !ok return error;
        ok, error = mrknlib.draw_texture(scene.texture, .{208, 32}, 0, 8);
        if !ok return error;
        ok, error = mrknlib.end_drawing();
        if error return error;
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
