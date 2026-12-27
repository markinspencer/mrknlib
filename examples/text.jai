#import "Basic";
mrknlib :: #import "mrknlib";

show_text :: () -> string {
    font, error := mrknlib.load_font("assets/fonts/6x13.bdf");
    if error return error;
    defer mrknlib.unload_font(font);

    title :: "Café";
    labels :: "U+00E9     é\nU+2603     ☃";
    gap :: 24;

    title_size := cast(float32) (font.base_size * 12);
    label_size := cast(float32) (font.base_size * 4);
    heading := mrknlib.measure_text(font, title, title_size, 0);
    rows := mrknlib.measure_text(font, labels, label_size, 0);
    block_width := max(heading.x, rows.x);
    block_height := heading.y + gap + rows.y;

    ok: bool;
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error = mrknlib.init_window(640, 400, "mrknlib text");
    if !ok return error;
    defer mrknlib.close_window();

    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{16, 35, 47, 255});
        left := cast(float32) ((mrknlib.get_screen_width() - cast(s32) block_width) / 2);
        top := cast(float32) ((mrknlib.get_screen_height() - cast(s32) block_height) / 2);
        heading_bottom := top + heading.y;

        ok, error = mrknlib.draw_text(font, title, .{left, top}, title_size, 0, .{255, 189, 102, 255});
        if !ok return error;
        mrknlib.draw_rectangle(.{left, heading_bottom + 10, block_width, 4}, .{56, 112, 119, 255});
        ok, error = mrknlib.draw_text(font, labels, .{left, heading_bottom + gap}, label_size, 0, .{153, 239, 216, 255});
        if !ok return error;
        ok, error = mrknlib.end_drawing();
        if error return error;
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
