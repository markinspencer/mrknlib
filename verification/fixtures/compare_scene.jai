#import "Basic";
#import "Hash";
Win :: #import "Windows";
mrknlib :: #import "mrknlib";
capture :: #import,dir "lighting";
#load "renderer_check.jai";
#load "large_mesh_scene.jai";
#load "mesh_shared.jai";
#load "compare_driver.jai";

SURFACE_NORMAL :: mrknlib.Vector3.{0.6, 0, 0.8};
SURFACE_LIGHT :: mrknlib.Directional_Light.{direction = .{0, 0, 1}, intensity = 0.7, ambient = 0.25};
PRIMER :: Mesh_Vertex.[
    .{.{-32, 32, -360}, .{0, 0}}, .{.{-32, -32, -360}, .{0, 1}}, .{.{32, -32, -360}, .{1, 1}}, .{.{32, 32, -360}, .{1, 0}}
];
PRIMER_INDICES :: u32.[0, 1, 2, 0, 2, 3];

Mesh_Input :: struct {
    lit: bool;
    vertices: [] Mesh_Vertex;
    mesh: mrknlib.Mesh;
    lit_vertices: [] mrknlib.Lit_Mesh_Vertex;
    indices: [] u32;
}

Scene_Mesh :: struct {
    lit: bool;
    unlit_mesh: mrknlib.Mesh;
    lit_mesh: mrknlib.Lit_Mesh;
}

Scene :: struct {
    meshes: [] Scene_Mesh;
    poses: [] mrknlib.Transform3;
    texture: mrknlib.Texture2D;
    material: mrknlib.Material;
    transforms: [] mrknlib.Matrix;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    mrknlib.close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

ticks :: () -> s64 {
    now: s64;
    check(Win.QueryPerformanceCounter(*now) != 0, "read performance counter");
    return now;
}

frame_background :: (marker: u8) -> mrknlib.Color {
    return .{marker, 93, 221, 255};
}

save_scene :: (title: string, path: string, width: s32, height: s32, marker: u8) {
    check(capture.save_frame(title, path, width, height, marker), tprint("capture %", path));
}

mesh_input :: (vertices: [] Mesh_Vertex, indices: [] u32, lit: bool) -> Mesh_Input {
    input := Mesh_Input.{lit = lit, vertices = vertices, indices = indices};
    if lit {
        input.lit_vertices = NewArray(vertices.count, mrknlib.Lit_Mesh_Vertex);
        for vertex, i: vertices input.lit_vertices[i] = .{vertex.position, vertex.uv, SURFACE_NORMAL};
    } else input.mesh = arrays_from(vertices, indices);
    return input;
}

create_scene_mesh :: (input: Mesh_Input) -> Scene_Mesh {
    mesh := Scene_Mesh.{lit = input.lit};
    mesh.unlit_mesh = input.mesh;
    error: string;
    if input.lit mesh.lit_mesh, error = mrknlib.create_lit_mesh(input.lit_vertices, input.indices);
    else _, error = mrknlib.upload_mesh(*mesh.unlit_mesh, false);
    check(!error, error);
    return mesh;
}

release_scene_mesh :: (mesh: Scene_Mesh) {
    released := ifx mesh.lit then mrknlib.release_lit_mesh(mesh.lit_mesh) else mrknlib.unload_mesh(mesh.unlit_mesh);
    check(released, "release scene mesh");
}

prepared :: (scene: Scene) -> Scene {
    result := scene;
    result.material = showing(scene.texture);
    result.transforms = NewArray(scene.poses.count, mrknlib.Matrix, allocator = temp);
    for scene.poses result.transforms[it_index] = matrix_of(it);
    return result;
}

draw :: (scene: Scene) {
    accept(#code mrknlib.begin_mode_3d(CAMERA));
    for mesh, i: scene.meshes {
        if mesh.lit accept(#code mrknlib.draw_lit_mesh(mesh.lit_mesh, scene.texture, SURFACE_LIGHT, scene.poses[i]));
        else accept(#code mrknlib.draw_mesh(mesh.unlit_mesh, scene.material, scene.transforms[i]));
    }
    accept(#code mrknlib.end_mode_3d());
}

scene_frame :: (scene: $Drawn_Scene, background: mrknlib.Color, serialized: bool) -> Compare_Frame {
    reset_temporary_storage();
    mrknlib.poll_input_events();
    check(!mrknlib.window_should_close(), "window closed during run");
    probe := mrknlib.bench_state();
    probe.frame = .{};
    before := native_work();
    drawn_scene := prepared(scene);

    start := ticks();
    frame, error := mrknlib.begin_frame(background);
    check(frame.status == .READY && !error, error);
    cpu_start := ticks();
    draw(drawn_scene);
    cpu_end := ticks();
    ok: bool;
    _, error, ok = mrknlib.end_frame(frame);
    finish := ticks();
    check(ok && !error, error);

    sample := Compare_Frame.{frame = finish - start, cpu = cpu_end - cpu_start, foreground = foreground(),
                             native = probe.frame, clock = .{start, cpu_start, cpu_end, finish}};
    if serialized {
        sample.wait = compare_drain();
        sample.drain = sample.wait.finish - sample.wait.start;
    }
    after := native_work();
    drawn := after.indexed_draws - before.indexed_draws + after.plain_draws - before.plain_draws;
    check(drawn == mrknlib.frame_stats().native_draws, "native draws disagree with frame counters");
    sample.submitted = probe.submitted;
    sample.completed = probe.completed;
    sample.drains = probe.drains;
    return sample;
}

native_work :: () -> mrknlib.Native_Work {
    return mrknlib.bench_native().work;
}

write_native :: (stage: string, work: mrknlib.Native_Work) {
    print("NATIVE\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\n", stage,
          work.allocations, work.allocated_bytes, work.frees, work.live_bytes, work.peak_bytes,
          work.maps, work.unmaps, work.copies, work.copied_buffer_bytes, work.copied_image_bytes, work.pipelines,
          work.vertex_bindings, work.index_bindings, work.indexed_draws, work.plain_draws);
}

write_native_draws :: () {
    native := mrknlib.bench_native();
    for i: 0..native.draw_count - 1 {
        draw := native.draws[i];
        kind, bytes := -1;
        device_local: bool;
        if draw.vertices >= 0 {
            kind = native.allocations[draw.vertices].kind;
            bytes = native.allocations[draw.vertices].bytes;
            device_local = mrknlib.bench_device_local(kind);
        }
        print("DRAW\t%\t%\t%\t%\t%\t%\t%\t%\t%\t%\n", draw.frame, draw.vertices, draw.indices, draw.index_offset,
              draw.index_count, draw.instances, draw.mapped, kind, device_local, bytes);
    }
}
