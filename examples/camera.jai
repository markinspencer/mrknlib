#import "Basic";
mrknlib :: #import "mrknlib";

move_camera :: (camera: *mrknlib.Camera2D) {
    if mrknlib.is_key_pressed(.RIGHT) camera.target.x += 20;
    if mrknlib.is_key_pressed(.LEFT) camera.target.x -= 20;
    if mrknlib.is_key_pressed(.DOWN) camera.target.y += 20;
    if mrknlib.is_key_pressed(.UP) camera.target.y -= 20;

    if mrknlib.is_key_pressed(.I) camera.zoom = min(4.0, camera.zoom * 2);
    if mrknlib.is_key_pressed(.O) camera.zoom = max(0.5, camera.zoom / 2);
    if mrknlib.is_key_pressed(.R) camera.* = .{};
    camera.offset = .{cast(float32) mrknlib.get_screen_width() / 2, cast(float32) mrknlib.get_screen_height() / 2};
}

draw_markers :: (camera: mrknlib.Camera2D) {
    pointer := mrknlib.get_screen_to_world_2d(mrknlib.get_mouse_position(), camera);
    half_size :: 10.0;
    half := half_size * camera.zoom;
    for marker: mrknlib.Vector2.[.{-80, -40}, .{0, 0}, .{100, 60}] {
        screen := mrknlib.get_world_to_screen_2d(marker, camera);
        color := mrknlib.Color.{r = 56, g = 189, b = 248};
        area := mrknlib.Rectangle.{marker.x - half_size, marker.y - half_size, 2 * half_size, 2 * half_size};
        if mrknlib.check_collision_point_rec(pointer, area) color = .{r = 251, g = 146, b = 60};
        mrknlib.draw_rectangle(.{screen.x - half, screen.y - half, 2 * half, 2 * half}, color);
    }
}

main :: () {
    camera: mrknlib.Camera2D;
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib camera");
    while !error && !mrknlib.window_should_close() {
        reset_temporary_storage();
        move_camera(*camera);

        ok, error = mrknlib.begin_drawing();
        if error break;
        mrknlib.clear_background(.{r = 17, g = 24, b = 39});
        draw_markers(camera);
        ok, error = mrknlib.end_drawing();
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
