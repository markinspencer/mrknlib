#import "Basic";
m :: #import "mrknlib";
#load "motion.jai";

run :: () -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(320, 144, "Timed sprite");
    if !ok return error;
    defer m.close_window();

    texture, texture_error := m.load_texture_from_image(.{data = u8.[255, 203, 0, 255], width = 1, height = 1});
    if texture_error return texture_error;
    defer m.unload_texture(texture);

    capped := true;
    m.set_target_fps(30);
    motion: Motion;
    while !m.window_should_close() {
        reset_temporary_storage();
        if m.is_key_pressed(.SPACE) {
            capped = !capped;
            m.set_target_fps(cast(s32) (ifx capped then 30 else 0));
        }

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(m.DARKBLUE);
        width := m.get_screen_width();
        advance_motion(*motion, width);
        ok, error = draw_motion(texture, motion);
        if !ok return error;

        milliseconds := cast(s64) (m.get_time() * 1000);
        ok, error = m.draw_text(tprint("% ms   Space toggles 30 FPS", milliseconds), 16, 48, 10, m.WHITE);
        if !ok return error;

        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    error := run();
    if error {
        print("%\n", error);
        exit(1);
    }
}
