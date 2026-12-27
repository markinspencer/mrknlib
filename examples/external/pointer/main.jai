#import "Basic";
m :: #import "mrknlib";

show :: () -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(640, 360, "Pointer");
    if !ok return error;
    defer m.close_window();

    fill := m.Color.{56, 189, 248, 255};
    alternate := m.Color.{251, 146, 60, 255};
    while !m.window_should_close() {
        reset_temporary_storage();
        if m.is_mouse_button_pressed(.LEFT) swap(*fill, *alternate);

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(.{17, 24, 39, 255});
        mouse := m.get_mouse_position();
        m.draw_rectangle(.{mouse.x - 32, mouse.y - 20, 64, 40}, fill);
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    error := show();
    if error {
        print("%\n", error);
        exit(1);
    }
}
