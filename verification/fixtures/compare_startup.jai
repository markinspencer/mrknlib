#load "compare_scene.jai";
#load "compare_settle.jai";

FRAMES :: 16;
BURST :: 8;
PRIMER_MARKER :: 11;
FRAME_MARKER :: 12;
LAST_FRAME_MARKER :: 13;

Startup_Workload :: struct {
    name: string;
    grid: Grid;
    meshes: s64;
    lit: bool;
}

WORKLOADS :: Startup_Workload.[
    .{"burst-unlit", SMALL, BURST, false}, .{"burst-lit", SMALL, BURST, true},
    .{"small-unlit", SMALL, 1, false},     .{"small-lit", SMALL, 1, true},
    .{"large-unlit", LARGE, 1, false},     .{"large-lit", LARGE, 1, true}
];

burst_pose :: (index: s64) -> mrknlib.Transform3 {
    SCALE :: 2.0 / 9.0;
    x := cast(float32) (320 * (index % 4) - 480);
    y := cast(float32) (180 - 360 * (index / 4));
    return .{.{SCALE, 0, 0}, .{0, SCALE, 0}, .{0, 0, SCALE}, .{x, y, -280}};
}

main :: () {
    config := compare_config();
    check(config.warmup == 1 && config.count == FRAMES, "startup needs one primer frame and 16 samples");
    check(config.mode == "check" || config.mode == "serialized", "startup needs the check or the serialized mode");
    mrknlib.bench_state().unpaced = true;
    workload: Startup_Workload;
    for WORKLOADS if it.name == config.selection workload = it;
    check(workload.meshes > 0, "unknown startup workload");
    inspect := config.mode == "check";

    source := make_grid(workload.grid);
    numbers := camera_numbers(CAMERA, CLIP_NEAR, CLIP_FAR);
    fingerprint := sprint("%:%:%:%", fnv1a_hash(source.vertices.data, source.vertices.count * size_of(Mesh_Vertex)),
                          fnv1a_hash(source.indices.data, source.indices.count * size_of(u32)),
                          fnv1a_hash(source.pixels.data, source.pixels.count),
                          fnv1a_hash(numbers.data, size_of(type_of(numbers))));
    input := mesh_input(source.vertices, source.indices, workload.lit);
    primer_input := mesh_input(PRIMER, PRIMER_INDICES, workload.lit);

    title := compare_open(config);
    texture, error := clamped_texture(3, 2, source.pixels);
    check(texture.id && !error, error);

    poses: [BURST] mrknlib.Transform3;
    if workload.meshes == BURST for *pose, i: poses pose.* = burst_pose(i);
    primer := create_scene_mesh(primer_input);
    meshes: [BURST] Scene_Mesh;
    for *mesh: meshes mesh.* = primer;
    scene := Scene.{meshes = .{workload.meshes, meshes.data}, poses = .{workload.meshes, poses.data}, texture = texture};
    scene_frame(scene, frame_background(PRIMER_MARKER), serialized = true);

    samples: [FRAMES] Compare_Frame;
    created_work: mrknlib.Native_Work;
    works: [FRAMES] mrknlib.Native_Work;
    settled := settle(title, scene, frame_background(PRIMER_MARKER));
    primed_work := native_work();
    start := ticks();
    for *mesh: scene.meshes mesh.* = create_scene_mesh(input);
    created := ticks();
    created_work = native_work();
    for *sample, i: samples {
        number := i + 1;
        if inspect mrknlib.bench_native().traced_frame = number;
        marker: u8 = ifx number == FRAMES then LAST_FRAME_MARKER else FRAME_MARKER;
        sample.* = scene_frame(scene, frame_background(marker), serialized = true);
        works[i] = native_work();
        if inspect && (number == 1 || number == FRAMES) {
            save_scene(title, tprint("%/%-%.bmp", config.output, workload.name, number), WIDTH, HEIGHT, marker);
        }
    }
    check(uncovered(settled.window), "keep the whole comparison window uncovered through frame 16");

    compare_device();
    write_settled(settled);
    print("START\t%\t%\n", start, created);
    compare_case(workload.name, fingerprint, ifx inspect then 2 else 0);
    write_case(start, .{finish = samples[FRAMES - 1].wait.finish}, samples);
    write_native("primed", primed_work);
    write_native("created", created_work);
    for work, i: works write_native(tprint("%", i + 1), work);
    write_native_draws();
    write_memory();
    for scene.meshes release_scene_mesh(it);
    release_scene_mesh(primer);
    check(mrknlib.unload_texture(texture), "release scene texture");
    mrknlib.close_window();
    check(!mrknlib.renderer_info().active && mrknlib.window_should_close(), "window and renderer close");
    print("PASS\n");
}
