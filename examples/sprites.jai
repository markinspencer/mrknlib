#import "Basic";
mrknlib :: #import "mrknlib";

show_sprites :: () -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib sprites");
    if !ok return error;
    defer mrknlib.close_window();

    atlas: mrknlib.Texture2D;
    atlas, error = mrknlib.load_texture("verification/fixtures/texture.bmp");
    if error return error;
    defer mrknlib.unload_texture(atlas);

    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{17, 24, 39, 255});
        ok, error = mrknlib.draw_texture(atlas, .{80, 116}, 0, 64);
        if !ok return error;
        ok, error = mrknlib.draw_texture(atlas, .{0, 0, 2, 2}, .{464, 180, 128, 128}, .{64, 64}, 90, .{128, 255, 255, 255});
        if !ok return error;
        ok, error = mrknlib.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    error := show_sprites();
    if error {
        print("%\n", error);
        exit(1);
    }
}
