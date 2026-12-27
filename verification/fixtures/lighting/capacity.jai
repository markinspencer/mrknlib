#import "Basic";
#import "String";
m :: #import "mrknlib";
capture :: #import,dir "../capture";
#load "../mesh_shared.jai";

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

    vertices := NewArray(VERTEX_LIMIT, m.Vector3);
    defer free(vertices.data);
    texcoords := NewArray(VERTEX_LIMIT, m.Vector2);
    defer free(texcoords.data);
    vertices[0] = .{-1, -1, -4};
    vertices[1] = .{1, -1, -4};
    vertices[VERTEX_LIMIT - 1] = .{-1, 0.984375, -4};
    indices := u32.[0, 1, VERTEX_LIMIT - 1];
    mesh := m.Mesh.{
        vertex_count = VERTEX_LIMIT, triangle_count = 1, indices = indices,
        vertices = .{3 * VERTEX_LIMIT, xx vertices.data}, texcoords = .{2 * VERTEX_LIMIT, xx texcoords.data}
    };

    oversized := mesh;
    oversized.vertex_count += 1;
    oversized.vertices.count += 3;
    oversized.texcoords.count += 2;
    ok, error = m.upload_mesh(*oversized, false);
    assert(!ok && contains(error, "16,777,216"), error);
    BYTES_PER_VERTEX :: 20;
    TRIANGLES_THAT_FIT :: (0x40000000 - VERTEX_LIMIT * BYTES_PER_VERTEX) / size_of([3] u32);
    oversized = mesh;
    oversized.triangle_count = TRIANGLES_THAT_FIT + 1;
    oversized.indices.count = 3 * oversized.triangle_count;
    ok, error = m.upload_mesh(*oversized, false);
    assert(!ok && contains(error, "1 GiB"), error);

    ok, error = m.upload_mesh(*mesh, false);
    assert(ok && !error, error);
    defer m.unload_mesh(mesh);
    texture, texture_error := m.load_texture_from_image(.{data = u8.[65, 211, 175, 255], width = 1, height = 1});
    assert(texture.id != 0 && !texture_error, texture_error);
    defer m.unload_texture(texture);

    m.poll_input_events();
    owner, begin_error := m.begin_frame(.{17, 24, 39, 255});
    assert(owner.status == .READY && !begin_error, begin_error);
    ok, error = m.begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    assert(ok && !error, error);
    ok, error = m.draw_mesh(mesh, showing(texture), m.matrix_identity());
    assert(ok && !error, error);
    ok, error = m.end_mode_3d();
    assert(ok && !error, error);
    _, error, ok = m.end_frame(owner);
    assert(ok && !error && m.frame_stats().native_draws == 1, error);
    assert(capture.check_image(TITLE, args[1], 256, 256, expected), "unlit capacity capture");
    print("PASS % indexed unlit vertices with the highest index visible\n", VERTEX_LIMIT);
}
