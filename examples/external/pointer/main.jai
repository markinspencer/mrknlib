#import "Basic";
m :: #import "mrknlib";

show :: () -> string {
    ok, error := m.open_window("Pointer", 640, 360);
    if !ok return error;
    defer m.close_window();

    fill := m.Color.{56, 189, 248, 255};
    alternate := m.Color.{251, 146, 60, 255};
    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        if m.mouse_button_state(.LEFT).press_count % 2 == 1 swap(*fill, *alternate);

        owner, start_error := m.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        x, y := m.pointer_position();
        m.draw_rectangle(x - 32, y - 20, 64, 40, fill);
        ok, error = m.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

main :: () {
    error := show();
    if error {
        print("%\n", error);
        exit(1);
    }
}
