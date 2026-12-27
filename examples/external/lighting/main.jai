#import "Basic";
m :: #import "mrknlib";

V :: m.Lit_Mesh_Vertex;
SURFACE :: V.[
    .{.{-1.5, -1, 0}, .{0, 1}, .{-0.6, 0, 0.8}},
    .{.{-0.5, -1, 0.5}, .{0.33, 1}, .{-0.3, 0, 0.95}},
    .{.{ 0.5, -1, 0.5}, .{0.67, 1}, .{ 0.3, 0, 0.95}},
    .{.{ 1.5, -1, 0}, .{1, 1}, .{ 0.6, 0, 0.8}},
    .{.{-1.5,  1, 0}, .{0, 0}, .{-0.6, 0, 0.8}},
    .{.{-0.5,  1, 0.5}, .{0.33, 0}, .{-0.3, 0, 0.95}},
    .{.{ 0.5,  1, 0.5}, .{0.67, 0}, .{ 0.3, 0, 0.95}},
    .{.{ 1.5,  1, 0}, .{1, 0}, .{ 0.6, 0, 0.8}}
];
INDICES :: u32.[0, 1, 5, 0, 5, 4, 1, 2, 6, 1, 6, 5, 2, 3, 7, 2, 7, 6];

show :: (unlit: bool) -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(640, 360, "Directional light");
    if !ok return error;
    defer m.close_window();

    lit_mesh: m.Lit_Mesh;
    mesh: m.Mesh;
    if unlit {
        vertices: [SURFACE.count] m.Mesh_Vertex;
        for vertex, i: SURFACE vertices[i] = .{vertex.position, vertex.uv};
        mesh, error = m.create_mesh(vertices, INDICES);
    } else {
        lit_mesh, error = m.create_lit_mesh(SURFACE, INDICES);
    }
    if error return error;
    defer if unlit m.release_mesh(mesh); else m.release_lit_mesh(lit_mesh);

    texture, texture_error := m.load_texture_from_image(.{data = u8.[
        62, 211, 167, 255, 62, 211, 167, 255,
        79, 157, 223, 255, 79, 157, 223, 255
    ], width = 2, height = 2});
    if texture_error return texture_error;
    defer m.unload_texture(texture);

    camera := m.Camera3D.{position = .{0, 0, 4}, fovy = 60};
    lighting := m.Directional_Light.{direction = .{-0.8, 0.3, 1}};
    while !m.window_should_close() {
        reset_temporary_storage();

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(.{17, 24, 39, 255});
        ok, error = m.begin_mode_3d(camera);
        if !ok return error;
        if unlit ok, error = m.draw_mesh(mesh, texture);
        else ok, error = m.draw_lit_mesh(lit_mesh, texture, lighting);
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
