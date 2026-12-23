#import "Basic";
mrknlib :: #import "mrknlib";

background :: mrknlib.Color.{17, 24, 39, 255};
route :: mrknlib.Color.{45, 212, 191, 255};
destination :: mrknlib.Color.{251, 146, 60, 255};

draw_route :: (camera: mrknlib.Camera2) {
    width, height := mrknlib.window_size();
    size := mrknlib.Vec2.{cast(float32) width, cast(float32) height};
    stops := mrknlib.Vec2.[.{-216, 80}, .{-108, -28}, .{0, 32}, .{108, -76}, .{216, -76}];
    for *stop: stops {
        point, valid := mrknlib.world_to_screen(camera, stop.*, size);
        if !valid return;
        stop.* = point;
    }

    zoom := camera.zoom;
    for i: 1..stops.count-1 {
        stop := stops[i-1];
        mrknlib.draw_line(stop, stops[i], 6 * zoom, route);
        mrknlib.draw_circle(stop, 16 * zoom, background);
        mrknlib.draw_circle_outline(stop, 16 * zoom, 4 * zoom, route);
    }
    last := stops[stops.count-1];
    mrknlib.draw_circle(last, 28 * zoom, background);
    mrknlib.draw_circle(last, 16 * zoom, destination);
    mrknlib.draw_circle_outline(last, 28 * zoom, 3 * zoom, destination);
}

main :: () {
    camera: mrknlib.Camera2;
    ok, error := mrknlib.open_window("mrknlib shapes", 640, 360);
    while !error {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;
        if mrknlib.key_state(.I).pressed camera.zoom = 2;
        if mrknlib.key_state(.O).pressed camera.zoom = 1;

        owner, start_error := mrknlib.begin_frame(background);
        if owner.status == .FAILED {
            error = start_error;
            break;
        }
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        draw_route(camera);
        ok, error = mrknlib.end_frame(owner);
        if !ok && !error sleep_milliseconds(16);
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
