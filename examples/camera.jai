#import "Basic";
#import "mrknlib";

NIGHT :: Color.{17, 24, 39, 255};
BLUE_MARKER :: Color.{56, 189, 248, 255};
ORANGE_MARKER :: Color.{251, 146, 60, 255};
MARKER_SIZE :: 20.0;
MARKERS :: Vector2.[.{-80, -40}, .{0, 0}, .{100, 60}];

steer :: (camera: *Camera2D) {
    if is_key_pressed(.RIGHT) camera.target.x += 20;
    if is_key_pressed(.LEFT)  camera.target.x -= 20;
    if is_key_pressed(.DOWN)  camera.target.y += 20;
    if is_key_pressed(.UP)    camera.target.y -= 20;

    if is_key_pressed(.I) camera.zoom = min(4.0, camera.zoom * 2);
    if is_key_pressed(.O) camera.zoom = max(0.5, camera.zoom / 2);
    if is_key_pressed(.R) camera.* = .{};
    camera.offset = .{cast(float32) get_screen_width() / 2, cast(float32) get_screen_height() / 2};
}

draw_markers :: (mouse: Vector2) {
    for MARKERS {
        marker := Rectangle.{it.x - MARKER_SIZE / 2, it.y - MARKER_SIZE / 2, MARKER_SIZE, MARKER_SIZE};
        draw_rectangle(marker, ifx check_collision_point_rec(mouse, marker) then ORANGE_MARKER else BLUE_MARKER);
    }
}

main :: () {
    set_config_flags(.WINDOW_RESIZABLE);
    if !init_window(640, 360, "mrknlib camera") exit(1);
    defer close_window();
    set_target_fps(60);

    camera: Camera2D;
    while !window_should_close() {
        steer(*camera);

        begin_drawing();
        clear_background(NIGHT);
        begin_mode_2d(camera);
        draw_markers(get_screen_to_world_2d(get_mouse_position(), camera));
        end_mode_2d();
        draw_text("Arrow keys move, I and O zoom, R starts over", 10, 10, 20, RAYWHITE);
        end_drawing();
        reset_temporary_storage();
    }
}
