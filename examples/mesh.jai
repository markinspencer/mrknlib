#import "Basic";
mrknlib :: #import "mrknlib";
#load "shared/cube.jai";

show_mesh :: () -> string {
    ok, error := mrknlib.open_window("mrknlib mesh", 640, 360);
    if !ok return error;
    defer mrknlib.close_window();

    cube: mrknlib.Mesh;
    cube, error = create_cube();
    if error return error;
    defer mrknlib.release_mesh(cube);

    arrow: mrknlib.Texture;
    arrow, error = create_arrow();
    if error return error;
    defer mrknlib.release_texture(arrow);

    camera := mrknlib.Camera3.{position = .{0, 3, 5}, target = .{0, 0, 0}};
    left := mrknlib.Transform3.{
        x_axis = .{0.8, 0, -0.6}, z_axis = .{0.6, 0, 0.8}, offset = .{-1.8, 0, 0}
    };
    right := mrknlib.Transform3.{
        x_axis = .{0, 1, 0}, y_axis = .{-0.8, 0, -0.6}, z_axis = .{-0.6, 0, 0.8}, offset = .{1.8, 0, 0}
    };
    while true {
        reset_temporary_storage();
        mrknlib.poll_events();
        if mrknlib.window_should_close() || mrknlib.key_state(.ESCAPE).pressed break;

        owner, start_error := mrknlib.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer mrknlib.cancel_frame(owner);
        ok, error = mrknlib.begin_3d(camera);
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cube, arrow, left, .{74, 237, 220, 255});
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cube, arrow, right, .{255, 151, 101, 255});
        if !ok return error;
        ok, error = mrknlib.end_3d();
        if !ok return error;
        ok, error = mrknlib.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
    }
    return "";
}

create_arrow :: () -> mrknlib.Texture, string {
    rows := string.[
        "...........",
        ".         .",
        ".    #    .",
        ".   ###   .",
        ".  #####  .",
        ". ####### .",
        ".   ###   .",
        ".   ###   .",
        ".   ###   .",
        ".         .",
        "..........."
    ];
    pixels: [11 * 11] mrknlib.Color;
    for row, y: rows {
        for cell, x: row {
            color := mrknlib.Color.{124, 139, 177, 255};
            if cell == #char "." color = .{54, 63, 86, 255};
            if cell == #char "#" color = .{255, 255, 255, 255};
            pixels[11*y + x] = color;
        }
    }
    return mrknlib.create_texture(11, 11, .{size_of(pixels), xx pixels.data});
}

main :: () {
    error := show_mesh();
    if error {
        print("%\n", error);
        exit(1);
    }
}
