#import "Basic";
m :: #import "mrknlib";

SURFACE :: m.Mesh.{
    vertex_count = 8, triangle_count = 6,
    vertices = float32.[-1.5, -1, 0,  -0.5, -1, 0.5,  0.5, -1, 0.5,  1.5, -1, 0,
                        -1.5,  1, 0,  -0.5,  1, 0.5,  0.5,  1, 0.5,  1.5,  1, 0],
    texcoords = float32.[0, 1,  0.33, 1,  0.67, 1,  1, 1,  0, 0,  0.33, 0,  0.67, 0,  1, 0],
    normals = float32.[-0.6, 0, 0.8,  -0.3, 0, 0.95,  0.3, 0, 0.95,  0.6, 0, 0.8,
                       -0.6, 0, 0.8,  -0.3, 0, 0.95,  0.3, 0, 0.95,  0.6, 0, 0.8],
    indices = u32.[0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6]
};

show :: (unlit: bool) -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(640, 360, "Directional light");
    if !ok return error;
    defer m.close_window();

    mesh := SURFACE;
    ok, error = m.upload_mesh(*mesh, dynamic = false);
    if !ok return error;
    defer m.unload_mesh(mesh);

    texture, texture_error := m.load_texture_from_image(.{data = u8.[
        62, 211, 167, 255, 62, 211, 167, 255,
        79, 157, 223, 255, 79, 157, 223, 255
    ], width = 2, height = 2});
    if texture_error return texture_error;
    ok, error = m.set_texture_wrap(texture, .CLAMP);
    if !ok return error;

    material := m.load_material_default();
    defer m.unload_material(material);
    ok, error = m.set_material_texture(*material, .DIFFUSE, texture);
    if !ok return error;
    if !unlit {
        material.shader, error = m.load_shader("assets/shaders/sun.vs", "assets/shaders/sun.fs");
        if error return error;
        direction := m.get_shader_location(material.shader, "direction");
        ok, error = m.set_shader_value(material.shader, direction, m.Vector3.{-0.8, 0.3, 1});
        if !ok return error;
    }

    camera := m.Camera3D.{position = .{0, 0, 4}, fovy = 60};
    while !m.window_should_close() {
        reset_temporary_storage();

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(.{17, 24, 39, 255});
        ok, error = m.begin_mode_3d(camera);
        if !ok return error;
        ok, error = m.draw_mesh(mesh, material, m.matrix_identity());
        if !ok return error;
        ok, error = m.end_mode_3d();
        if !ok return error;
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    error := show(args.count == 2 && args[1] == "unlit");
    if error {
        print("%\n", error);
        exit(1);
    }
}
