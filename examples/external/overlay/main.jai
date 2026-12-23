#import "Basic";
m :: #import "mrknlib";

draw_overlay :: (font: m.Font) -> bool, string {
    info := m.renderer_info();
    stats := m.frame_stats();
    m.draw_rectangle(8, 8, 464, 44, .{28, 39, 55, 255});
    status := m.renderer_description(info);
    ok, error := m.draw_text(font, status, .{16, 14});
    if !ok return false, error;
    return m.draw_text(font, tprint("Last frame: % native draws", stats.native_draws), .{16, 30});
}

run :: (font_path: string) -> string {
    font, font_error := m.load_font(font_path);
    if font_error return font_error;
    defer m.release_font(font);

    ok, error := m.open_window("mrknlib renderer overlay", 480, 160);
    if !ok return error;
    defer m.close_window();
    print("%\n", m.renderer_description(m.renderer_info()));

    while !m.window_should_close() {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() break;
        owner, start_error := m.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);
        ok, error = draw_overlay(font);
        if !ok return error;
        ok, error = m.end_frame(owner);
        if !ok {
            if error return error;
            sleep_milliseconds(16);
        }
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
