#import "Basic";
mrknlib :: #import "mrknlib";
#load "shared/cube.jai";

show_mesh :: () -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 360, "mrknlib mesh");
    if !ok return error;
    defer mrknlib.close_window();

    cube: mrknlib.Mesh;
    cube, error = create_cube();
    if error return error;
    defer mrknlib.release_mesh(cube);

    arrow: mrknlib.Texture2D;
    arrow, error = create_arrow();
    if error return error;
    defer mrknlib.unload_texture(arrow);

    camera := mrknlib.Camera3D.{position = .{0, 3, 5}, target = .{0, 0, 0}, fovy = 60};
    left := mrknlib.Transform3.{
        x_axis = .{0.8, 0, -0.6}, z_axis = .{0.6, 0, 0.8}, offset = .{-1.8, 0, 0}
    };
    right := mrknlib.Transform3.{
        x_axis = .{0, 1, 0}, y_axis = .{-0.8, 0, -0.6}, z_axis = .{-0.6, 0, 0.8}, offset = .{1.8, 0, 0}
    };
    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{17, 24, 39, 255});
        ok, error = mrknlib.begin_mode_3d(camera);
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cube, arrow, left, .{74, 237, 220, 255});
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cube, arrow, right, .{255, 151, 101, 255});
        if !ok return error;
        ok, error = mrknlib.end_mode_3d();
        if !ok return error;
        ok, error = mrknlib.end_drawing();
        if error return error;
    }
    return "";
}

create_arrow :: () -> mrknlib.Texture2D, string {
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
    return mrknlib.load_texture_from_image(.{data = .{size_of(pixels), xx pixels.data}, width = 11, height = 11});
}

main :: () {
    error := show_mesh();
    if error {
        print("%\n", error);
        exit(1);
    }
}
