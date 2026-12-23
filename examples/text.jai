#import "Basic";
mrknlib :: #import "mrknlib";

show_text :: () -> string {
    font, error := mrknlib.load_font("assets/fonts/6x13.bdf");
    if error return error;
    defer mrknlib.release_font(font);

    title :: "Café";
    title_scale :: 12;
    labels :: "U+00E9     é\nU+2603     ☃";
    label_scale :: 4;
    gap :: 24;

    heading, rows: mrknlib.Text_Metrics;
    heading, error = mrknlib.measure_text(font, title, title_scale);
    if error return error;
    rows, error = mrknlib.measure_text(font, labels, label_scale);
    if error return error;
    block_width := max(heading.width, rows.width);
    block_height := heading.height + gap + rows.height;

    ok: bool;
    ok, error = mrknlib.open_window("mrknlib text", 640, 400);
    if !ok return error;
    defer mrknlib.close_window();

    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        owner, start_error := mrknlib.begin_frame(.{16, 35, 47, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        width, height := mrknlib.window_size();
        left := cast(float32) ((width - block_width) / 2);
        top := cast(float32) ((height - block_height) / 2);
        heading_bottom := top + cast(float32) heading.height;

        ok, error = mrknlib.draw_text(font, title, .{left, top}, title_scale, .{255, 189, 102, 255});
        if !ok return error;
        mrknlib.draw_rectangle(left, heading_bottom + 10, cast(float32) block_width, 4,
                               .{56, 112, 119, 255});
        ok, error = mrknlib.draw_text(font, labels, .{left, heading_bottom + gap},
                                      label_scale, .{153, 239, 216, 255});
        if !ok return error;
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show_text();
    if error {
        print("%\n", error);
        exit(1);
    }
}
