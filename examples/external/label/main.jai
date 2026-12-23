#import "Basic";
m :: #import "mrknlib";

LABEL :: "Score";
SCALE :: 3;

show :: (font: m.Font) -> string {
    metrics, error := m.measure_text(font, LABEL, scale = SCALE);
    if error return error;
    print("Label %x%, baseline %\n", metrics.width, metrics.height, metrics.first_baseline);

    ok, reason := m.open_window("Label", 320, 144);
    if !ok return reason;
    defer m.close_window();

    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        owner, start_error := m.begin_frame(m.DARKBLUE);
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);

        width, _ := m.window_size();
        center := cast(float32) width * 0.5;
        left := cast(float32) ((width - metrics.width) / 2);
        m.draw_rectangle(center - 58, 25, 116, 48, m.VIOLET);
        ok, reason = m.draw_text(font, LABEL, .{left, 29},
                                 scale = SCALE, tint = m.RAYWHITE);
        if !ok return reason;
        ok, reason = m.end_frame(owner);
        if reason return reason;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

run :: (path: string) -> string {
    font := m.get_font_default();
    if !path return show(font);

    override, error := m.load_font(path);
    if error return error;
    defer m.release_font(override);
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
