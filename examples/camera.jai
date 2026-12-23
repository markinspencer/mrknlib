#import "Basic";
mrknlib :: #import "mrknlib";

move_camera :: (camera: *mrknlib.Camera2) {
    camera.center.x += 20 * cast(float32) mrknlib.key_state(.RIGHT).press_count;
    camera.center.x -= 20 * cast(float32) mrknlib.key_state(.LEFT).press_count;
    camera.center.y += 20 * cast(float32) mrknlib.key_state(.DOWN).press_count;
    camera.center.y -= 20 * cast(float32) mrknlib.key_state(.UP).press_count;

    for 1..mrknlib.key_state(.I).press_count camera.zoom = min(4.0, camera.zoom * 2);
    for 1..mrknlib.key_state(.O).press_count camera.zoom = max(0.5, camera.zoom / 2);
    if mrknlib.key_state(.R).pressed camera.* = .{};
}

draw_markers :: (camera: mrknlib.Camera2) {
    width, height := mrknlib.window_size();
    size := mrknlib.Vec2.{cast(float32) width, cast(float32) height};
    x, y := mrknlib.pointer_position();
    pointer, found := mrknlib.screen_to_world(camera, .{x, y}, size);

    half_size :: 10.0;
    half := half_size * camera.zoom;
    for marker: mrknlib.Vec2.[.{-80, -40}, .{0, 0}, .{100, 60}] {
        screen, valid := mrknlib.world_to_screen(camera, marker, size);
        if !valid continue;

        color := mrknlib.Color.{red = 56, green = 189, blue = 248};
        if found && pointer.x >= marker.x - half_size && pointer.x < marker.x + half_size &&
                    pointer.y >= marker.y - half_size && pointer.y < marker.y + half_size {
            color = .{red = 251, green = 146, blue = 60};
        }
        mrknlib.draw_rectangle(screen.x - half, screen.y - half, 2 * half, 2 * half, color);
    }
}

main :: () {
    camera: mrknlib.Camera2;
    ok, error := mrknlib.open_window("mrknlib camera", 640, 360);
    while !error {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;
        move_camera(*camera);

        owner, start_error := mrknlib.begin_frame(.{red = 17, green = 24, blue = 39});
        if owner.status == .FAILED {
            error = start_error;
            break;
        }
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        draw_markers(camera);
        ok, error = mrknlib.end_frame(owner);
        if !ok && !error sleep_milliseconds(16);
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
