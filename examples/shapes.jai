#import "Basic";
mrknlib :: #import "mrknlib";

background :: mrknlib.Color.{17, 24, 39, 255};
route :: mrknlib.Color.{45, 212, 191, 255};
destination :: mrknlib.Color.{251, 146, 60, 255};

draw_route :: (camera: mrknlib.Camera2D) {
    stops := mrknlib.Vector2.[.{-216, 80}, .{-108, -28}, .{0, 32}, .{108, -76}, .{216, -76}];
    for *stop: stops stop.* = mrknlib.get_world_to_screen_2d(stop.*, camera);

    zoom := camera.zoom;
    for i: 1..stops.count-1 {
        stop := stops[i-1];
        mrknlib.draw_line(stop, stops[i], 6 * zoom, route);
        mrknlib.draw_circle(stop, 16 * zoom, background);
        mrknlib.draw_circle_lines(stop, 16 * zoom, 4 * zoom, route);
    }
    last := stops[stops.count-1];
    mrknlib.draw_circle(last, 28 * zoom, background);
    mrknlib.draw_circle(last, 16 * zoom, destination);
    mrknlib.draw_circle_lines(last, 28 * zoom, 3 * zoom, destination);
}

main :: () {
    camera: mrknlib.Camera2D;
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib shapes");
    while !error && !mrknlib.window_should_close() {
        reset_temporary_storage();
        if mrknlib.is_key_pressed(.I) camera.zoom = 2;
        if mrknlib.is_key_pressed(.O) camera.zoom = 1;
        camera.offset = .{cast(float32) mrknlib.get_screen_width() / 2, cast(float32) mrknlib.get_screen_height() / 2};

        ok, error = mrknlib.begin_drawing();
        if error break;
        mrknlib.clear_background(background);
        draw_route(camera);
        ok, error = mrknlib.end_drawing();
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
