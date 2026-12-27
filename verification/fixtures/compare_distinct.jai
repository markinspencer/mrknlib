#load "benchmark.jai";
#load "compare_driver.jai";

DISTINCT_DRAWS :: 1000;
REUSED_SLOT :: 499;
CHECK_CLEAR :: mrknlib.Color.{231, 43, 197, 255};

Distinct_Scene :: struct {
    objects: Copies;
    meshes: [DISTINCT_DRAWS] mrknlib.Mesh;
    texture: mrknlib.Texture2D;
    camera: mrknlib.Camera3D;
    fingerprint: string;
}

Distinct_Sample :: struct {
    frame: Compare_Frame;
    validate_start, validate_end, record_start, record_end: s64;
}

assigned_slot :: (object: s64, count: s64, reverse: bool) -> s64 {
    if count == 1 return REUSED_SLOT;
    position := object % count;
    if reverse position = count - 1 - position;
    if count == 100 return position * 10 + 4 + position / 50;
    return position;
}

distinct_frame :: (scene: *Distinct_Scene, assignment: [] mrknlib.Mesh, serialized: bool,
                   retired: mrknlib.Mesh = .{}, background: mrknlib.Color = BACKGROUND) -> Distinct_Sample, mrknlib.Mesh {
    reset_temporary_storage();
    mrknlib.poll_input_events();
    check(!mrknlib.window_should_close(), "window closed during distinct case");
    width, height := mrknlib.get_screen_width(), mrknlib.get_screen_height();
    drawable_width, drawable_height := mrknlib.get_render_width(), mrknlib.get_render_height();
    check(width == WIDTH && height == HEIGHT && drawable_width == width && drawable_height == height,
          "distinct case requires the original drawable size");

    mrknlib.bench_state().frame = .{};
    detail := mrknlib.bench_mesh_detail();
    detail.mesh_count = 0;
    detail.record_start = 0;
    material := showing(scene.texture);
    start := ticks();
    owner, error := mrknlib.begin_frame(background);
    check(owner.status == .READY && !error, error);
    queue_start := ticks();
    ok: bool;
    ok, error = mrknlib.begin_mode_3d(scene.camera);
    check(ok && !error, error);
    for mesh, index: assignment {
        material.maps[0].color = scene.objects.tints[index];
        ok, error = mrknlib.draw_mesh(mesh, material, scene.objects.transforms[index]);
        check(ok && !error, error);
    }
    replacement: mrknlib.Mesh;
    if retired.id {
        check(mrknlib.unload_mesh(retired), "retire an already queued mesh");
        vertices := VERTICES;
        for *vertex: vertices {
            vertex.position.x *= 0.5;
            vertex.position.y *= 0.5;
        }
        replacement, error = mesh_from(vertices, INDICES);
        check(replacement.id && replacement.id != retired.id && !error, "create a smaller replacement mesh");
        ok, error = mrknlib.draw_mesh(retired, material, scene.objects.transforms[0]);
        check(!ok && error && !mrknlib.unload_mesh(retired), "reject the stale mesh after replacement");
    }
    ok, error = mrknlib.end_mode_3d();
    queue_end := ticks();
    check(ok && !error, error);
    _, error, ok = mrknlib.end_frame(owner);
    finish := ticks();
    check(ok && !error, error);
    compare_clock = .{start, queue_start, queue_end, finish};
    return .{record_frame(finish - start, queue_end - queue_start, serialized),
             detail.validate_start, detail.validate_end, detail.record_start, detail.record_end}, replacement;
}

write_distinct_case :: (start: s64, end: Block_End, samples: [] Distinct_Sample) {
    frames := NewArray(samples.count, Compare_Frame);
    defer free(frames.data);
    for sample, i: samples frames[i] = sample.frame;
    write_case(start, end, frames);
    for sample: samples {
        print("ENCODE\t%\t%\t%\t%\n", sample.validate_start, sample.validate_end, sample.record_start, sample.record_end);
    }
}

write_mesh_ids :: (label: string, ids: [] u64) {
    builder: String_Builder;
    append(*builder, label);
    for id: ids print_to_builder(*builder, "\t%", id);
    append(*builder, "\n");
    line := builder_to_string(*builder);
    print("%", line);
    free(line.data);
    free_buffers(*builder);
}

inspect_frame :: (config: Compare_Config, scene: *Distinct_Scene, name: string, title: string,
                  assignment: [] mrknlib.Mesh, expected: (x: s64, y: s64) -> [3] u8,
                  retired: mrknlib.Mesh = .{}, background: mrknlib.Color = BACKGROUND) -> mrknlib.Mesh {
    compare_case(name, scene.fingerprint, 1);
    start := ticks();
    sample, replacement := distinct_frame(scene, assignment, true, retired, background);
    finish := ticks();
    image := tprint("%/%.bmp", config.output, name);
    write_distinct_case(start, .{finish = finish}, Distinct_Sample.[sample]);
    detail := mrknlib.bench_mesh_detail();
    write_mesh_ids("MESHES", array_view(detail.meshes, 0, detail.mesh_count));
    if retired.id print("RETIRED\t%\t%\n", retired.id, replacement.id);
    check(capture.check_image(title, image, WIDTH, HEIGHT, expected), image);
    return replacement;
}

contrasting_pixel :: (_x: s64, _y: s64) -> [3] u8 {
    return .[CHECK_CLEAR.r, CHECK_CLEAR.g, CHECK_CLEAR.b];
}

inspect_distinct :: (config: Compare_Config, scene: *Distinct_Scene, name: string, title: string,
                     assignment: [] mrknlib.Mesh, expected: (x: s64, y: s64) -> [3] u8,
                     retired: mrknlib.Mesh = .{}) -> mrknlib.Mesh {
    clear := sprint("%-clear", name);
    defer free(clear);
    inspect_frame(config, scene, clear, title, .{}, contrasting_pixel, background = CHECK_CLEAR);
    return inspect_frame(config, scene, name, title, assignment, expected, retired);
}

distinct_case :: (config: Compare_Config, scene: *Distinct_Scene, count: s64, reverse: bool, title: string) {
    name := sprint("distinct-%-%", count, ifx reverse then "reverse" else "forward");
    defer free(name);
    assignment: [DISTINCT_DRAWS] mrknlib.Mesh;
    for *mesh, index: assignment mesh.* = scene.meshes[assigned_slot(index, count, reverse)];
    if config.mode == "check" {
        inspect_distinct(config, scene, name, title, assignment, expected_pixel);
        return;
    }

    compare_case(name, scene.fingerprint, 0);
    serialized := config.mode == "serialized";
    for 1..config.warmup distinct_frame(scene, assignment, serialized);
    if !serialized compare_drain();
    samples := NewArray(config.count, Distinct_Sample);
    defer free(samples.data);
    start := ticks();
    for *sample: samples {
        sample.* = distinct_frame(scene, assignment, serialized);
    }
    write_distinct_case(start, end_comparison(config.mode), samples);
}

replacement_pixel :: (x: s64, y: s64) -> [3] u8 {
    if x >= 7 && x < 13 && y >= 9 && y < 15 return expected_pixel(x, y);
    return .[17, 24, 39];
}

main :: () {
    config := compare_config();
    check(config.selection == "distinct", "expected distinct");
    scene: Distinct_Scene;
    before_scene := ticks();
    objects: [DISTINCT_DRAWS] mrknlib.Mesh_Instance;
    scene.camera = set_scene(objects, false);
    scene.objects = copies_of(objects);
    defer free_copies(scene.objects);
    numbers := camera_numbers(scene.camera, CLIP_NEAR, CLIP_FAR);
    scene.fingerprint = sprint("%:%:%:%:%:%", SEED,
        Benchmark_Hash.fnv1a_hash(numbers.data, size_of(type_of(numbers))),
        Benchmark_Hash.fnv1a_hash(objects.data, size_of(type_of(objects))),
        Benchmark_Hash.fnv1a_hash(VERTICES.data, size_of(type_of(VERTICES))),
        Benchmark_Hash.fnv1a_hash(INDICES.data, size_of(type_of(INDICES))),
        Benchmark_Hash.fnv1a_hash(PIXELS.data, size_of(type_of(PIXELS))));
    defer free(scene.fingerprint);

    before_open := ticks();
    title := compare_open(config);
    defer free(title);
    before_texture := ticks();
    texture, texture_error := clamped_texture(2, 2, PIXELS);
    check(texture.id && !texture_error, texture_error);
    scene.texture = texture;
    quad := arrays_from(VERTICES, INDICES);
    defer free_vertices(*quad);
    before_mesh := ticks();
    for *mesh: scene.meshes {
        mesh.* = quad;
        uploaded, error := mrknlib.upload_mesh(mesh, false);
        check(uploaded && mesh.id && !error, error);
    }
    mesh_done := ticks();
    compare_device();
    write_setup(before_open - before_scene, before_texture - before_open, before_mesh - before_texture, mesh_done - before_mesh);

    if config.mode == "check" {
        ids: [DISTINCT_DRAWS] u64;
        for mesh, index: scene.meshes ids[index] = mesh.id;
        write_mesh_ids("ALLOCATED", ids);
    }
    directions := bool.[config.reverse, !config.reverse];
    counts := s64.[1, 100, 1000];
    for reverse: directions {
        for unused_count, index: counts {
            distinct_case(config, *scene, counts[ifx config.reverse then counts.count - 1 - index else index], reverse, title);
        }
    }
    if config.mode == "check" {
        replacement := inspect_distinct(config, *scene, "distinct-pending", title, scene.meshes, expected_pixel, scene.meshes[0]);
        inspect_distinct(config, *scene, "distinct-replacement", title, mrknlib.Mesh.[replacement], replacement_pixel);
        scene.meshes[0] = replacement;
    }
    write_memory();
    for mesh: scene.meshes check(mrknlib.unload_mesh(mesh), "release a live mesh");
    check(mrknlib.unload_texture(scene.texture), "release shared texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS\n");
}
