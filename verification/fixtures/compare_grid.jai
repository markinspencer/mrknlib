#load "large_mesh.jai";
#load "compare_driver.jai";

grid_frame :: (mesh: mrknlib.Mesh, texture: mrknlib.Texture2D, camera: mrknlib.Camera3D,
               background: mrknlib.Color, renderer: mrknlib.RendererInfo, serialized: bool) -> Compare_Frame {
    mrknlib.bench_state().frame = .{};
    sample := render(mesh, texture, camera, background, renderer);
    return record_frame(sample.frame_ticks, sample.submission_ticks, serialized);
}

main :: () {
    config := compare_config();
    name := config.selection;
    check(name == "small" || name == "large" || name == "upload", "unknown grid workload");
    camera := CAMERA;
    numbers := camera_numbers(camera, CLIP_NEAR, CLIP_FAR);
    start := ticks();
    source := make_grid(ifx name == "large" then LARGE else SMALL);
    generated := ticks();
    vertex_bytes := source.vertices.count * size_of(Mesh_Vertex);
    index_bytes := source.indices.count * size_of(u32);
    fingerprint := sprint("%:%:%:%", fnv1a_hash(source.vertices.data, vertex_bytes),
                          fnv1a_hash(source.indices.data, index_bytes),
                          fnv1a_hash(source.pixels.data, source.pixels.count),
                          fnv1a_hash(numbers.data, size_of(type_of(numbers))));
    defer free(fingerprint);

    window_start := ticks();
    title := compare_open(config);
    defer free(title);
    before_texture := ticks();
    texture, texture_error := clamped_texture(3, 2, source.pixels);
    check(texture.id && !texture_error, texture_error);
    uploadable := arrays_from(source.vertices, source.indices);
    before_mesh := ticks();
    meshes: [8] mrknlib.Mesh;
    upload_count := ifx name == "upload" then meshes.count else 1;
    for i: 0..upload_count - 1 {
        meshes[i] = uploadable;
        uploaded, error := mrknlib.upload_mesh(*meshes[i], false);
        check(uploaded && meshes[i].id && !error, error);
    }
    mesh_done := ticks();
    mesh := meshes[upload_count - 1];
    for i: 0..upload_count - 1 {
        if i != upload_count - 1 check(mrknlib.unload_mesh(meshes[i]), "release one mesh from the upload burst");
    }
    memset(source.vertices.data, 0, vertex_bytes);
    memset(source.indices.data, 0, index_bytes);
    memset(source.pixels.data, 0, source.pixels.count);
    free_vertices(*uploadable);
    free(source.vertices.data);
    free(source.indices.data);

    renderer := compare_device();
    renderer.device_name = copy_string(renderer.device_name);
    defer free(renderer.device_name);
    write_setup(generated - start, before_texture - window_start, before_mesh - before_texture, mesh_done - before_mesh);
    inspect := config.mode == "check";
    compare_case(name, fingerprint, ifx inspect then 2 else 0);
    if inspect {
        samples: [2] Compare_Frame;
        first_start := ticks();
        samples[0] = grid_frame(mesh, texture, camera, BACKGROUND, renderer, true);
        first := tprint("%/%-1.bmp", config.output, name);
        check(capture.check_image(title, first, WIDTH, HEIGHT, expected_pixel), first);
        samples[1] = grid_frame(mesh, texture, camera, LATER_BACKGROUND, renderer, true);
        last_end := ticks();
        last := tprint("%/%-2.bmp", config.output, name);
        check(capture.check_image(title, last, WIDTH, HEIGHT, later_pixel), last);
        write_case(first_start, .{finish = last_end}, samples);
    } else {
        serialized := config.mode == "serialized";
        for 1..config.warmup grid_frame(mesh, texture, camera, BACKGROUND, renderer, serialized);
        if !serialized compare_drain();
        samples := NewArray(config.count, Compare_Frame);
        defer free(samples.data);
        first := ticks();
        for *sample: samples sample.* = grid_frame(mesh, texture, camera, BACKGROUND, renderer, serialized);
        write_case(first, end_comparison(config.mode), samples);
    }
    write_memory();
    check(mrknlib.unload_mesh(mesh) && mrknlib.unload_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS\n");
}
