#import "Basic";
m :: #import "mrknlib";

LABEL :: "A é☃";

show :: (font: m.Font, label: string) -> string {
    metrics, measure_error := m.measure_text_lines(font, label, xx font.base_size, 0);
    if measure_error return measure_error;
    print("Label %x%, baseline %, fallbacks %\n",
          metrics.width, metrics.height, metrics.first_baseline, metrics.fallback_count);

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(360, 160, "TrueType label");
    if !ok return error;
    defer m.close_window();
    while !m.window_should_close() {
        reset_temporary_storage();

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(m.DARKBLUE);

        width, height := m.get_screen_width(), m.get_screen_height();
        x := cast(float32) ((width - metrics.width) / 2);
        y := cast(float32) ((height - metrics.height) / 2);
        m.draw_rectangle(.{x - 8, y - 4, xx (metrics.width + 16), xx (metrics.height + 8)}, m.VIOLET);
        ok, error = m.draw_text(font, label, .{x, y}, xx font.base_size, 0, m.RAYWHITE);
        if error return error;
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

run :: (override: string = "") -> string {
    path, error := m.package_asset_path("noto-sans/NotoSans-Regular.ttf", override);
    if error return error;
    font, reason := m.load_font(path, 31);
    if reason return reason;
    defer m.unload_font(font);
    return show(font, LABEL);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count > 2 {
        print("usage: main.exe [TTF_PATH]\n");
        exit(1);
    }
    error := run(ifx args.count == 2 then args[1] else "");
    if error {
        print("%\n", error);
        exit(1);
    }
}
