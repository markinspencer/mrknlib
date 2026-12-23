#import "Basic";
m :: #import "mrknlib";

LABEL :: "A é☃";

show :: (font: m.Font, label: string) -> string {
    metrics, error := m.measure_text(font, label);
    if error return error;
    print("Label %x%, baseline %, fallbacks %\n",
          metrics.width, metrics.height, metrics.first_baseline, metrics.fallback_count);

    ok, reason := m.open_window("TrueType label", 360, 160);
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

        width, height := m.window_size();
        x := cast(float32) ((width - metrics.width) / 2);
        y := cast(float32) ((height - metrics.height) / 2);
        m.draw_rectangle(x - 8, y - 4, xx (metrics.width + 16), xx (metrics.height + 8), m.VIOLET);
        ok, reason = m.draw_text(font, label, .{x, y}, tint = m.RAYWHITE);
        if !ok return reason;
        ok, reason = m.end_frame(owner);
        if reason return reason;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

run :: (override: string = "") -> string {
    path, error := m.package_asset_path("noto-sans/NotoSans-Regular.ttf", override);
    if error return error;
    font, reason := m.load_truetype_font(path, 31);
    if reason return reason;
    defer m.release_font(font);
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
