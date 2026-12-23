#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    camera := mrknlib.Camera3.{position = .{0, 0, 3}, target = .{0, 0, 0}};
    other_position := mrknlib.Vec3.{1.8, 0, 2.4};
    coral :: mrknlib.Color.{255, 119, 96, 255};
    teal :: mrknlib.Color.{41, 181, 170, 255};
    white :: mrknlib.Color.{255, 255, 255, 255};
    ok, error := mrknlib.open_window("mrknlib 3D camera", 640, 360);
    while !error {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;
        if mrknlib.key_state(.SPACE).press_count % 2 == 1 swap(*camera.position, *other_position);

        owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED {
            error = start_error;
            break;
        }
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        ok, error = mrknlib.begin_3d(camera);
        if !ok break;
        ok, error = mrknlib.draw_triangle_3d(.{-1, -0.7, 1}, .{0.6, -0.7, 1}, .{-0.2, 0.6, 1}, coral);
        if !ok break;
        ok, error = mrknlib.draw_triangle_3d(.{-1, -0.8, 0}, .{1.8, -0.8, 0}, .{0.4, 1.3, 0}, teal);
        if !ok break;
        ok, error = mrknlib.end_3d();
        if !ok break;

        width, height := mrknlib.window_size();
        x := cast(float32) width / 2;
        y := cast(float32) height / 2;
        mrknlib.draw_rectangle(x - 8, y - 1, 16, 2, white);
        mrknlib.draw_rectangle(x - 1, y - 8, 2, 16, white);
        ok, error = mrknlib.end_frame(owner);
        if !ok && !error sleep_milliseconds(16);
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
