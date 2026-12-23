#import "Basic";
m :: #import "mrknlib";
#load "motion.jai";

run :: () -> string {
    ok, error := m.open_window("Timed sprite", 320, 144);
    if !ok return error;
    defer m.close_window();

    texture, texture_error := m.create_texture(1, 1, u8.[255, 203, 0, 255]);
    if texture_error return texture_error;
    defer m.release_texture(texture);

    capped := true;
    m.set_target_fps(30);
    motion: Motion;
    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed return "";
        if m.key_state(.SPACE).pressed {
            capped = !capped;
            m.set_target_fps(cast(s32) (ifx capped then 30 else 0));
        }

        owner, start_error := m.begin_frame(m.DARKBLUE);
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);
        width, _ := m.window_size();
        advance_motion(*motion, width);
        ok, error = draw_motion(texture, motion);
        if !ok return error;

        milliseconds := cast(s64) (m.elapsed_time() * 1000);
        ok, error = m.draw_default_text(tprint("% ms   Space toggles 30 FPS", milliseconds), .{16, 48});
        if !ok return error;

        ok, error = m.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
}

main :: () {
    error := run();
    if error {
        print("%\n", error);
        exit(1);
    }
}
