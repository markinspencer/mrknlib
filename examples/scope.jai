#import "Basic";
m :: #import "mrknlib";

BLACK :: m.Color.{0, 0, 0, 255};
WHITE :: m.Color.{255, 255, 255, 255};
BLUE :: m.Color.{56, 120, 248, 255};

draw_frame :: () -> bool, string {
    owner, error := m.begin_frame(BLACK);
    if owner.status != .READY return false, error;
    defer m.cancel_frame(owner);

    ok: bool;
    ok, error = m.begin_3d(.{});
    if !ok return false, error;
    ok, error = m.draw_triangle_3d(.{-1, -0.7, -2}, .{1, -0.7, -2}, .{0, 1, -2}, BLUE);
    if !ok return false, error;
    ok, error = m.end_3d();
    if !ok return false, error;

    ok, error = m.draw_rectangle(8, 12, 12, 6, WHITE);
    if !ok return false, error;
    return m.end_frame(owner);
}

main :: () {
    ok, error := m.open_window("mrknlib draw scope", 320, 192);
    if !ok {
        print("%\n", error);
        exit(1);
    }

    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;
        ok, error = draw_frame();
        if error {
            print("%\n", error);
            m.close_window();
            exit(1);
        }
        if !ok sleep_milliseconds(16);
    }
    m.close_window();
}
