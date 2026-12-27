#import "Basic";
mrknlib :: #import "mrknlib";

create_facade :: () -> mrknlib.Texture2D, string {
    red :: mrknlib.Color.{245, 101, 78, 255};
    oak :: mrknlib.Color.{185, 104, 77, 255};
    tan :: mrknlib.Color.{255, 219, 160, 255};
    ink :: mrknlib.Color.{70, 46, 60, 255};
    sea :: mrknlib.Color.{24, 139, 143, 255};
    sun :: mrknlib.Color.{255, 232, 86, 255};
    pixels := mrknlib.Color.[
        red, red, red, red, red, red, red, red, red, red, red, red, red, red, red, red,
        oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak,
        tan, tan, ink, ink, ink, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sun, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, tan, tan, tan, tan, tan, tan, tan, tan,
        ink, ink, ink, sea, sea, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink
    ];
    return mrknlib.load_texture_from_image(.{data = .{size_of(pixels), xx pixels.data}, width = 16, height = 8});
}

show_model :: () -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(640, 400, "mrknlib model");
    if !ok return error;
    defer mrknlib.close_window();

    cabin:, error = mrknlib.load_obj("assets/models/cabin.obj");
    if error return error;
    defer mrknlib.release_model(*cabin);
    ok, error = mrknlib.upload_mesh(*cabin.mesh, dynamic = false);
    if !ok return error;
    defer mrknlib.unload_mesh(cabin.mesh);

    facade: mrknlib.Texture2D;
    facade, error = create_facade();
    if error return error;
    material := mrknlib.load_material_default();
    defer mrknlib.unload_material(material);
    ok, error = mrknlib.set_material_texture(*material, .DIFFUSE, facade);
    if !ok return error;

    font: mrknlib.Font;
    font, error = mrknlib.load_font("assets/fonts/6x13.bdf");
    if error return error;
    defer mrknlib.unload_font(font);

    camera := mrknlib.Camera3D.{position = .{3, 2.5, 5}, target = .{0, 0, 0}, fovy = 60};
    while !mrknlib.window_should_close() {
        reset_temporary_storage();

        ok, error = mrknlib.begin_drawing();
        if error return error;
        mrknlib.clear_background(.{21, 34, 58, 255});
        ok, error = mrknlib.begin_mode_3d(camera);
        if !ok return error;
        ok, error = mrknlib.draw_mesh(cabin.mesh, material, mrknlib.matrix_identity());
        if !ok return error;
        ok, error = mrknlib.draw_triangle_3d(.{-2.25, -1, 1.75}, .{2.25, -1, 1.75},
                                            .{-2.25, -1, -1.75}, .{62, 178, 152, 255});
        if !ok return error;
        ok, error = mrknlib.draw_triangle_3d(.{2.25, -1, 1.75}, .{2.25, -1, -1.75},
                                            .{-2.25, -1, -1.75}, .{28, 130, 122, 255});
        if !ok return error;
        ok, error = mrknlib.end_mode_3d();
        if !ok return error;

        ok, error = mrknlib.draw_texture(facade, .{20, 20}, 0, 4);
        if !ok return error;
        ok, error = mrknlib.draw_text(font, "cabin.obj", .{96, 23}, xx (font.base_size * 2), 0, mrknlib.WHITE);
        if !ok return error;
        ok, error = mrknlib.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    error := show_model();
    if error {
        print("%\n", error);
        exit(1);
    }
}
