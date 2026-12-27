#load "lighting_scene.jai";
#load "mesh_shared.jai";

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    assert(args.count == 2 && (args[1] == "lit" || args[1] == "unlit"), "usage: lighting_workload.exe lit|unlit");
    lit := args[1] == "lit";

    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(800, 600, "Directional light workload");
    assert(ok && !error, error);
    assert(m.set_clip_planes(0.1, 1000), "set clip planes");
    defer m.close_window();

    mesh: m.Mesh;
    lit_mesh: m.Lit_Mesh;
    if lit lit_mesh, error = lit_surface();
    else mesh, error = unlit_surface();
    assert(!error, error);
    defer if lit m.release_lit_mesh(lit_mesh); else m.unload_mesh(mesh);

    texture, texture_error := m.load_texture_from_image(.{data = ifx lit then TEXEL else OPAQUE_TEXEL, width = 1, height = 1});
    assert(texture.id != 0 && !texture_error, texture_error);
    defer m.unload_texture(texture);

    copies: [1025] m.Mesh_Instance;
    for *copy, i: copies {
        copy.transform = .{offset = .{cast(float32) (i % 41 - 20) * 7, cast(float32) (i / 41 - 12) * 5, -110}};
        copy.tint = TINT;
    }
    transforms: [copies.count] m.Matrix;
    tints: [copies.count] m.Color;
    for copies transforms[it_index], tints[it_index] = matrix_of(it.transform), it.tint;

    presented: s64;
    while !m.window_should_close() && presented < 120 {
        reset_temporary_storage();
        m.poll_input_events();
        owner, begin_error := m.begin_frame(DARK);
        assert(!begin_error, begin_error);
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);
        ok, error = m.begin_mode_3d(.{target = .{0, 0, -1}, fovy = 60});
        assert(ok && !error, error);
        if lit ok, error = m.draw_lit_mesh_instances(lit_mesh, texture, copies, LIGHT);
        else ok, error = m.draw_mesh_instanced(mesh, showing(texture), transforms, tints);
        assert(ok && !error, error);
        ok, error = m.end_mode_3d();
        assert(ok && !error, error);
        _, error, ok = m.end_frame(owner);
        assert(!error, error);
        if !ok continue;
        assert(m.frame_stats().native_draws == 2, "expected 1024 and 1 indexed instances");
        presented += 1;
    }
    assert(presented == 120, "incomplete lighting workload");
    print("% 120 rendered frames, 1025 instances and two native draws per frame\n", args[1]);
}
