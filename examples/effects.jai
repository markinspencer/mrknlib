#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    peach :: mrknlib.Color.{240, 168, 96, 255};
    cool := false;
    ok, error := mrknlib.open_window("mrknlib effects", 480, 200);
    while !error {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;
        if mrknlib.key_state(.SPACE).pressed cool = !cool;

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
        mrknlib.draw_circle(.{88, 100}, 60, peach);
        tint := ifx cool then float32.[0.25, 1, 1, 1] else float32.[1, 0.5, 0.25, 1];
        ok, error = mrknlib.begin_effect(tint);
        if !ok break;
        mrknlib.draw_circle(.{240, 100}, 60, peach);
        ok, error = mrknlib.end_effect();
        if !ok break;
        mrknlib.draw_circle(.{392, 100}, 60, peach);
        ok, error = mrknlib.end_frame(owner);
        if !ok && !error sleep_milliseconds(16);
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
