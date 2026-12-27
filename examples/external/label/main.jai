#import "Basic";
m :: #import "mrknlib";

LABEL :: "Score";
SCALE :: 3;
SPACING :: 3;

show :: (font: m.Font) -> string {
    font_size := cast(float32) (font.base_size * SCALE);
    metrics, measure_error := m.measure_text_lines(font, LABEL, font_size, SPACING);
    if measure_error return measure_error;
    print("Label %x%, baseline %\n", metrics.width, metrics.height, metrics.first_baseline);

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(320, 144, "Label");
    if !ok return error;
    defer m.close_window();

    while !m.window_should_close() {
        reset_temporary_storage();
        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(m.DARKBLUE);

        width := m.get_screen_width();
        center := cast(float32) width * 0.5;
        left := cast(float32) ((width - metrics.width) / 2);
        m.draw_rectangle(.{center - 58, 25, 116, 48}, m.VIOLET);
        ok, error = m.draw_text(font, LABEL, .{left, 29}, font_size, SPACING, m.RAYWHITE);
        if error return error;
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

run :: (path: string) -> string {
    font := m.get_font_default();
    if !path return show(font);

    override, error := m.load_font(path);
    if error return error;
    defer m.unload_font(override);
    return show(override);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count > 2 {
        print("Usage: main.exe [BDF_PATH]\n");
        exit(1);
    }
    path := ifx args.count == 2 then args[1] else "";
    error := run(path);
    if error {
        print("%\n", error);
        exit(1);
    }
}
