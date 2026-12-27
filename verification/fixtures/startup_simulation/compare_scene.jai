#import "Basic";
mrknlib :: #import,file "simulated_renderer.jai";

TICKS_PER_MS :: 10_000;
CREATION_TICKS :: 3_000;
DRAW_TICKS :: 1_000;
WIDTH :: 1280;
HEIGHT :: 720;
SMALL :: Grid.{24_519, 145_164};
LARGE :: Grid.{1_550_841, 9_289_740};
CAMERA :: mrknlib.Camera3D.{};
CLIP_NEAR :: 1;
CLIP_FAR :: 1000;
PRIMER :: Mesh_Vertex.[.{}, .{}, .{}, .{}];
PRIMER_INDICES :: u32.[0, 1, 2, 0, 2, 3];

clock: s64;

Mesh_Vertex :: struct {
    position: mrknlib.Vector3;
    u, v: float32;
}

Grid :: struct {
    vertices, indices: s64;
}

Mesh_Source :: struct {
    vertices: [] Mesh_Vertex;
    indices: [] u32;
    pixels: [24] u8;
}

Mesh_Input :: struct {
    vertex_bytes, indices: s64;
}

Scene_Mesh :: struct {
    allocation: s64;
    using input: Mesh_Input;
}

Scene :: struct {
    meshes: [] Scene_Mesh;
    poses: [] mrknlib.Transform3;
    texture: mrknlib.Texture2D;
}

Compare_Config :: struct {
    mode, output, selection: string;
    warmup, count: s64;
}

Block_End :: struct {
    finish: s64;
}

Compare_Frame :: struct {
    start: s64;
    wait: Block_End;
}

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    exit(1);
}

ticks :: () -> s64 {
    return clock;
}

compare_config :: () -> Compare_Config {
    return .{mode = "check", selection = get_command_line_arguments()[1], warmup = 1, count = 16};
}

compare_open :: (config: Compare_Config) -> string {
    return "simulated";
}

make_grid :: (grid: Grid) -> Mesh_Source {
    source: Mesh_Source;
    source.vertices.count = grid.vertices;
    source.indices.count = grid.indices;
    return source;
}

fnv1a_hash :: (data: *void, count: s64) -> u64 {
    return 0;
}

clamped_texture :: (width: s64, height: s64, pixels: [] u8) -> mrknlib.Texture2D, string {
    texture, error := mrknlib.load_texture_from_image(.{pixels, width, height});
    return texture, error;
}

camera_numbers :: (_camera: mrknlib.Camera3D, _near: float32, _far: float32) -> [12] float32 {
    numbers: [12] float32;
    return numbers;
}

mesh_input :: (vertices: [] Mesh_Vertex, indices: [] u32, lit: bool) -> Mesh_Input {
    return .{vertices.count * (ifx lit then 32 else 20), indices.count};
}

create_scene_mesh :: (input: Mesh_Input) -> Scene_Mesh {
    clock += CREATION_TICKS;
    index := native_work().allocations;
    mrknlib.native_allocated(xx (index + 1), input.vertex_bytes + input.indices * 4, 1);
    mrknlib.native_mapped(index);
    mrknlib.native_unmapped(index);
    return .{index, input};
}

release_scene_mesh :: (mesh: Scene_Mesh) {
    mrknlib.native_freed(mesh.allocation);
}

draw :: (scene: Scene) {
    native := mrknlib.bench_native();
    for scene.meshes {
        clock += DRAW_TICKS;
        native.vertices = it.allocation;
        native.indices = it.allocation;
        native.index_offset = it.vertex_bytes;
        native.work.vertex_bindings += 1;
        native.work.index_bindings += 1;
        mrknlib.native_drawn(it.indices, 1);
    }
}

frame_background :: (marker: u8) -> u8 {
    return marker;
}

scene_frame :: (scene: $Drawn_Scene, background: u8, serialized: bool) -> Compare_Frame {
    start := ticks();
    draw(scene);
    return .{start, .{ticks()}};
}

native_work :: () -> mrknlib.Native_Work {
    return mrknlib.bench_native().work;
}

save_scene :: (title: string, path: string, width: s32, height: s32, marker: u8) {
}

compare_device :: () {
}

compare_case :: (name: string, fingerprint: string, image_count: s64) {
}

write_case :: (_start: s64, _end: Block_End,samples: [] Compare_Frame) {
    for samples print("FRAME\t%\t%\n", it.start, it.wait.finish);
}

write_native :: (stage: string, work: mrknlib.Native_Work) {
    values := cast(*s64) *work;
    print("NATIVE\t%", stage);
    for 0..size_of(mrknlib.Native_Work) / size_of(s64) - 1 print("\t%", values[it]);
    print("\n");
}

write_native_draws :: () {
    native := mrknlib.bench_native();
    for 0..native.draw_count - 1 {
        draw := native.draws[it];
        bytes := native.allocations[draw.vertices].bytes;
        print("DRAW\t%\t%\t%\t%\t%\t%\t%\t1\tfalse\t%\n", draw.frame, draw.vertices, draw.indices, draw.index_offset,
              draw.index_count, draw.instances, draw.mapped, bytes);
    }
}

write_memory :: () {
}
