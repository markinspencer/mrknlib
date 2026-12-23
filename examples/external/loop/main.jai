#import "Basic";
m :: #import "mrknlib";

run :: () -> string {
    ok, error := m.open_window("First loop", 400, 240);
    if !ok return error;
    defer m.close_window();

    m.set_target_fps(30);
    x: float32 = 16;
    gold := true;
    while !m.window_should_close() {
        reset_temporary_storage();
        _, frame_error := m.draw_frame(m.DARKBLUE, #code {
            if m.key_state(.ESCAPE).pressed break;
            if m.key_state(.SPACE).pressed gold = !gold;

            width, _ := m.window_size();
            x += cast(float32) (100 * m.frame_time());
            if x >= cast(float32) width x = -32;

            color := ifx gold then m.GOLD else m.WHITE;
            drawn, draw_error := m.draw_rectangle(x, 100, 32, 32, color);
            if !drawn return draw_error;
        });
        if frame_error return frame_error;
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
