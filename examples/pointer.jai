#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    fill := mrknlib.Color.{red = 56, green = 189, blue = 248};
    alternate := mrknlib.Color.{red = 251, green = 146, blue = 60};
    width  :: 64.0;
    height :: 40.0;

    ok, error := mrknlib.open_window("mrknlib pointer", 640, 360);
    while !error {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;
        if mrknlib.mouse_button_state(.LEFT).press_count % 2 == 1 swap(*fill, *alternate);

        owner, start_error := mrknlib.begin_frame(.{red = 17, green = 24, blue = 39});
        if owner.status == .FAILED {
            error = start_error;
            break;
        }
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        x, y := mrknlib.pointer_position();
        mrknlib.draw_rectangle(x - width / 2, y - height / 2, width, height, fill);
        ok, error = mrknlib.end_frame(owner);
        if !ok && !error sleep_milliseconds(16);
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
