#import "Basic";
m :: #import "mrknlib";

draw_overlay :: (font: m.Font) -> bool, string {
    info := m.renderer_info();
    stats := m.frame_stats();
    m.draw_rectangle(8, 8, 464, 44, .{28, 39, 55, 255});
    status := m.renderer_description(info);
    ok, error := m.draw_text(font, status, .{16, 14}, xx font.base_size, 0, m.WHITE);
    if error return false, error;
    return m.draw_text(font, tprint("Last frame: % native draws", stats.native_draws), .{16, 30}, xx font.base_size, 0, m.WHITE);
}

run :: (font_path: string) -> string {
    font, font_error := m.load_font(font_path);
    if font_error return font_error;
    defer m.unload_font(font);

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(480, 160, "mrknlib renderer overlay");
    if !ok return error;
    defer m.close_window();
    m.set_exit_key(.NULL);
    print("%\n", m.renderer_description(m.renderer_info()));

    while !m.window_should_close() {
        reset_temporary_storage();
        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(.{17, 24, 39, 255});
        ok, error = draw_overlay(font);
        if error return error;
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count != 2 {
        print("Usage: overlay <font.bdf>\n");
        exit(1);
    }
    error := run(args[1]);
    if error {
        print("%\n", error);
        exit(1);
    }
}
