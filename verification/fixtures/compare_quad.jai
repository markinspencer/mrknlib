#load "benchmark.jai";
#load "compare_driver.jai";
Hash :: #import "Hash";

Comparison_Scene :: struct {
    mesh: mrknlib.Mesh;
    texture: mrknlib.Texture2D;
    camera: mrknlib.Camera3D;
    objects: Copies;
    renderer: mrknlib.RendererInfo;
    path: Draw_Path;
    visible: s64;
}

quad_frame :: (scene: Comparison_Scene, serialized: bool) -> Compare_Frame {
    mrknlib.bench_state().frame = .{};
    sample := render(scene.mesh, scene.texture, scene.camera, scene.objects, scene.renderer, scene.path, scene.visible);
    return record_frame(sample.frame_ticks, sample.submission_ticks, serialized);
}

quad_case :: (config: Compare_Config, workload: Workload, scene: Comparison_Scene, title: string) {
    scene := scene;
    objects := NewArray(workload.count, mrknlib.Mesh_Instance);
    defer free(objects.data);
    scene.camera, scene.visible = set_scene(objects, workload.sparse);
    scene.objects = copies_of(objects);
    defer free_copies(scene.objects);
    numbers := camera_numbers(scene.camera, CLIP_NEAR, CLIP_FAR);
    camera_hash := Hash.fnv1a_hash(numbers.data, size_of(type_of(numbers)));
    object_hash := Hash.fnv1a_hash(objects.data, objects.count * size_of(mrknlib.Mesh_Instance));
    mesh_hash := Hash.fnv1a_hash(VERTICES.data, size_of(type_of(VERTICES)));
    index_hash := Hash.fnv1a_hash(INDICES.data, size_of(type_of(INDICES)));
    pixel_hash := Hash.fnv1a_hash(PIXELS.data, size_of(type_of(PIXELS)));
    name := sprint("quad-%-%-%", workload.count, view_name(workload), path_name(scene.path));
    defer free(name);
    fingerprint := tprint("%:%:%:%:%:%", SEED, camera_hash, object_hash, mesh_hash, index_hash, pixel_hash);
    inspect := config.mode == "check";
    compare_case(name, fingerprint, ifx inspect then 1 else 0);

    if inspect {
        samples: [1] Compare_Frame;
        start := ticks();
        samples[0] = quad_frame(scene, true);
        finish := ticks();
        image := tprint("%/%.bmp", config.output, name);
        check(capture.check_image(title, image, WIDTH, HEIGHT, expected_pixel), image);
        write_case(start, .{finish = finish}, samples);
        return;
    }

    serialized := config.mode == "serialized";
    for 1..config.warmup quad_frame(scene, serialized);
    if !serialized compare_drain();
    samples := NewArray(config.count, Compare_Frame);
    defer free(samples.data);
    start := ticks();
    for *sample: samples sample.* = quad_frame(scene, serialized);
    write_case(start, end_comparison(config.mode), samples);
}

main :: () {
    config := compare_config();
    check(config.selection == "quads", "expected quads");
    before_open := ticks();
    title := compare_open(config);
    defer free(title);
    before_texture := ticks();
    texture, texture_error := clamped_texture(2, 2, PIXELS);
    check(texture.id && !texture_error, texture_error);
    before_mesh := ticks();
    mesh, mesh_error := mesh_from(VERTICES, INDICES);
    check(mesh.id && !mesh_error, mesh_error);
    mesh_done := ticks();
    renderer := compare_device();
    renderer.device_name = copy_string(renderer.device_name);
    defer free(renderer.device_name);
    write_setup(0, before_texture - before_open, before_mesh - before_texture, mesh_done - before_mesh);

    paths := Draw_Path.[.REFERENCE, .INSTANCED, .CULLED];
    for unused, i: WORKLOADS {
        workload := WORKLOADS[ifx config.reverse then WORKLOADS.count - 1 - i else i];
        for unused_path, j: paths {
            path := paths[ifx config.reverse then paths.count - 1 - j else j];
            quad_case(config, workload, .{mesh = mesh, texture = texture, renderer = renderer, path = path}, title);
        }
    }
    for count: 1023..1025 {
        quad_case(config, .{count, false}, .{mesh = mesh, texture = texture, renderer = renderer, path = .INSTANCED}, title);
        quad_case(config, .{count, false}, .{mesh = mesh, texture = texture, renderer = renderer, path = .CULLED}, title);
    }
    write_memory();
    check(mrknlib.unload_mesh(mesh) && mrknlib.unload_texture(texture), "release shared mesh and texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS\n");
}
