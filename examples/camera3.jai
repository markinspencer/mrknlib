#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    camera := mrknlib.Camera3D.{position = .{0, 0, 3}, target = .{0, 0, 0}, fovy = 60};
    other_position := mrknlib.Vector3.{1.8, 0, 2.4};
    coral :: mrknlib.Color.{255, 119, 96, 255};
    teal :: mrknlib.Color.{41, 181, 170, 255};
    white :: mrknlib.Color.{255, 255, 255, 255};
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib 3D camera");
    while !error && !mrknlib.window_should_close() {
        reset_temporary_storage();
        if mrknlib.is_key_pressed(.SPACE) swap(*camera.position, *other_position);

        ok, error = mrknlib.begin_drawing();
        if error break;
        mrknlib.clear_background(.{17, 24, 39, 255});
        ok, error = mrknlib.begin_mode_3d(camera);
        if !ok break;
        ok, error = mrknlib.draw_triangle_3d(.{-1, -0.7, 1}, .{0.6, -0.7, 1}, .{-0.2, 0.6, 1}, coral);
        if !ok break;
        ok, error = mrknlib.draw_triangle_3d(.{-1, -0.8, 0}, .{1.8, -0.8, 0}, .{0.4, 1.3, 0}, teal);
        if !ok break;
        ok, error = mrknlib.end_mode_3d();
        if !ok break;

        width, height := mrknlib.get_screen_width(), mrknlib.get_screen_height();
        x := cast(float32) width / 2;
        y := cast(float32) height / 2;
        mrknlib.draw_rectangle(.{x - 8, y - 1, 16, 2}, white);
        mrknlib.draw_rectangle(.{x - 1, y - 8, 2, 16}, white);
        ok, error = mrknlib.end_drawing();
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
