#import "Basic";
mrknlib :: #import "mrknlib";

main :: () {
    fill := mrknlib.Color.{r = 56, g = 189, b = 248};
    alternate := mrknlib.Color.{r = 251, g = 146, b = 60};
    width  :: 64.0;
    height :: 40.0;

    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib pointer");
    while !error && !mrknlib.window_should_close() {
        reset_temporary_storage();
        if mrknlib.is_mouse_button_pressed(.LEFT) swap(*fill, *alternate);

        ok, error = mrknlib.begin_drawing();
        if error break;
        mrknlib.clear_background(.{r = 17, g = 24, b = 39});
        mouse := mrknlib.get_mouse_position();
        mrknlib.draw_rectangle(.{mouse.x - width / 2, mouse.y - height / 2, width, height}, fill);
        ok, error = mrknlib.end_drawing();
    }

    mrknlib.close_window();
    if error {
        print("%\n", error);
        exit(1);
    }
}
