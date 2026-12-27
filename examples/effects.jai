#import "Basic";
mrknlib :: #import "mrknlib";
effects :: #import "mrknlib/effects";

main :: () {
    peach :: mrknlib.Color.{240, 168, 96, 255};
    cool := false;
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(480, 200, "mrknlib effects");
    while !error && !mrknlib.window_should_close() {
        reset_temporary_storage();
        if mrknlib.is_key_pressed(.SPACE) cool = !cool;

        ok, error = mrknlib.begin_drawing();
        if error break;
        mrknlib.clear_background(.{17, 24, 39, 255});
        mrknlib.draw_circle(.{88, 100}, 60, peach);
        tint := ifx cool then float32.[0.25, 1, 1, 1] else float32.[1, 0.5, 0.25, 1];
        ok, error = effects.begin_effect(tint);
        if !ok break;
        mrknlib.draw_circle(.{240, 100}, 60, peach);
        ok, error = effects.end_effect();
        if !ok break;
        mrknlib.draw_circle(.{392, 100}, 60, peach);
        ok, error = mrknlib.end_drawing();
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
