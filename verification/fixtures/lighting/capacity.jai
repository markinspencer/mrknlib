#import "Basic";
#import "String";
m :: #import "mrknlib";
capture :: #import,dir "../capture";

RGB :: [3] u8;
VERTEX_LIMIT :: 0x1000000;
TITLE :: "mrknlib unlit capacity";

expected :: (x: s64, y: s64) -> RGB {
    if x >= 96 && y < 160 && y > x return .[65, 211, 175];
    return .[17, 24, 39];
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    assert(args.count == 2, "usage: capacity.exe CAPTURE.bmp");
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(256, 256, TITLE);
    assert(ok && !error, error);
    assert(m.set_clip_planes(0.1, 1000), "set clip planes");
    defer m.close_window();

    vertices := NewArray(VERTEX_LIMIT, m.Mesh_Vertex);
    defer free(vertices.data);
    for *vertex: vertices vertex.* = .{};
    vertices[0].position = .{-1, -1, -4};
    vertices[1].position = .{1, -1, -4};
    vertices[VERTEX_LIMIT - 1].position = .{-1, 0.984375, -4};
    indices := u32.[0, 1, VERTEX_LIMIT - 1];

    oversized: [] m.Mesh_Vertex = .{VERTEX_LIMIT + 1, vertices.data};
    too_many_vertices, vertex_error := m.create_mesh(oversized, indices);
    assert(too_many_vertices.id == 0 && contains(vertex_error, "16,777,216"), vertex_error);
    indices_limit :: (0x40000000 - VERTEX_LIMIT * size_of(m.Mesh_Vertex)) / size_of(u32);
    over_limit := indices_limit / 3 * 3 + 3;
    oversized_indices: [] u32 = .{over_limit, indices.data};
    too_many_indices, index_error := m.create_mesh(vertices, oversized_indices);
    assert(too_many_indices.id == 0 && contains(index_error, "1 GiB"), index_error);

    mesh, mesh_error := m.create_mesh(vertices, indices);
    assert(mesh.id != 0 && !mesh_error, mesh_error);
    defer m.release_mesh(mesh);
    texture, texture_error := m.load_texture_from_image(.{data = u8.[65, 211, 175, 255], width = 1, height = 1});
    assert(texture.id != 0 && !texture_error, texture_error);
    defer m.unload_texture(texture);

    m.poll_input_events();
    owner, begin_error := m.begin_frame(.{17, 24, 39, 255});
    assert(owner.status == .READY && !begin_error, begin_error);
    ok, error = m.begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    assert(ok && !error, error);
    ok, error = m.draw_mesh(mesh, texture);
    assert(ok && !error, error);
    ok, error = m.end_mode_3d();
    assert(ok && !error, error);
    _, error, ok = m.end_frame(owner);
    assert(ok && !error && m.frame_stats().native_draws == 1, error);
    assert(capture.check_image(TITLE, args[1], 256, 256, expected), "unlit capacity capture");
    print("PASS % indexed unlit vertices with the highest index visible\n", VERTEX_LIMIT);
}
