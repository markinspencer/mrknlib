#import "Basic";
#import "mrknlib";

COLUMN :: 4;
ROW :: 4;

place :: (column: int, row: int) -> Vector3 {
    return .{cast(float32) ((column - 2) * COLUMN), 0, cast(float32) ((row - 1) * ROW)};
}

draw_solids :: () {
    draw_cube(place(0, 0) + .{0, 1, 0}, 2, 2, 2, RED);
    draw_sphere(place(1, 0) + .{0, 1.2, 0}, 1.2, GREEN);
    draw_cylinder(place(2, 0), 0.7, 1.2, 2.2, 12, SKYBLUE);
    draw_cylinder(place(3, 0), 0, 1.3, 2.4, 4, GOLD);
    draw_capsule(place(4, 0) + .{-0.5, 0.8, 0}, place(4, 0) + .{0.5, 2, 0}, 0.7, 8, 12, VIOLET);
}

draw_solids_with_wires :: () {
    draw_cube(place(0, 1) + .{0, 1, 0}, .{2, 2, 2}, PINK);
    draw_cube_wires(place(0, 1) + .{0, 1, 0}, .{2, 2, 2}, MAROON);
    draw_sphere(place(1, 1) + .{0, 1.2, 0}, 1.2, 8, 10, LIME);
    draw_sphere_wires(place(1, 1) + .{0, 1.2, 0}, 1.2, 8, 10, DARKGREEN);
    draw_cylinder(place(2, 1) + .{-0.8, 0.8, 0}, place(2, 1) + .{0.8, 1.6, 0}, 0.8, 0.4, 8, BLUE);
    draw_cylinder_wires(place(2, 1) + .{-0.8, 0.8, 0}, place(2, 1) + .{0.8, 1.6, 0}, 0.8, 0.4, 8, DARKBLUE);
    draw_cylinder(place(3, 1), 0, 1.3, 2.4, 8, ORANGE);
    draw_cylinder_wires(place(3, 1), 0, 1.3, 2.4, 8, BROWN);
    draw_capsule(place(4, 1) + .{0, 0.7, 0}, place(4, 1) + .{0, 1.9, 0}, 0.7, 4, 8, PURPLE);
    draw_capsule_wires(place(4, 1) + .{0, 0.7, 0}, place(4, 1) + .{0, 1.9, 0}, 0.7, 4, 8, DARKPURPLE);
}

draw_flat_shapes :: () {
    draw_plane(place(0, 2) + .{0, 0.1, 0}, .{2.4, 2.4}, BEIGE);
    for 0..5 draw_circle_3d(place(1, 2) + .{0, 1.2, 0}, 1.2, .{0, 1, 0}, it * 30.0, DARKGREEN);
    p := place(2, 2);
    draw_triangle_strip_3d(.[p + .{-1.2, 2, 0}, p + .{-1.2, 0, 0}, p + .{0, 2, 0.8}, p + .{0, 0, 0.8}, p + .{1.2, 2, 0}, p + .{1.2, 0, 0}], BLUE);
    draw_triangle_3d(place(3, 2) + .{-1.2, 0, 0}, place(3, 2) + .{1.2, 0, 0}, place(3, 2) + .{0, 2, 0}, ORANGE);
    for 0..9 draw_point_3d(place(4, 2) + .{it * 0.2 - 0.9, 0.5, 0}, BLACK);
    draw_line_3d(place(4, 2) + .{-0.9, 1, 0}, place(4, 2) + .{0.9, 1.5, 0}, RED);
    draw_ray(.{place(4, 2) + .{0, 2, 0}, .{1, 0.2, 0}}, PURPLE);
}

main :: () {
    opened, error := init_window(960, 600, "Shapes in 3D");
    if !opened {
        print("%\n", error);
        exit(1);
    }
    defer close_window();
    set_target_fps(60);

    camera := Camera3D.{position = .{0, 13, 15}, target = .{0, 0, 0.5}};
    turning := true;
    while !window_should_close() {
        reset_temporary_storage();
        if is_key_pressed(.SPACE) turning = !turning;
        if turning update_camera(*camera, .ORBITAL);

        begin_drawing();
        clear_background(RAYWHITE);
        begin_mode_3d(camera);
        draw_grid(24, 1);
        draw_solids();
        draw_solids_with_wires();
        draw_flat_shapes();
        end_mode_3d();
        draw_text("Space stops the camera", 16, 16, 20, DARKGRAY);
        end_drawing();
    }
}
