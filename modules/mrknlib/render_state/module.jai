#module_parameters(Color: Type, Vec2: Type, Vec3: Type, Frame_Stats: Type);

D3D12 :: #run use_d3d12();
#if D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}

Drawing_State :: struct {
    output_id: u64;
    width, height: float32;
    effect: backend.Effect;
    view: Perspective;
}

Frame :: struct {
    active: u64;
    using drawing: Drawing_State;
    window_drawing: Drawing_State;
    background: Color;
    rectangles: [..] backend.Rectangle;
    triangles: [..] backend.Triangle;
    meshes: [..] backend.Mesh_Draw;
    instances: [..] backend.Mesh_Data;
    #if !D3D12 lit_instances: [..] backend.Lit_Mesh_Data;
    batches: [..] backend.Batch;
    batch_limit: u32;
    rectangle_calls: s64;
    last_stats: Frame_Stats;
}

frame: Frame;

Direction :: struct {
    x, y, z: float64;
}

Perspective :: struct {
    active: bool;
    first_batch: s64;
    position: Vec3;
    right, up, forward: Direction;
    scale_x, scale_y, near, scale_z: float64;
}

release_frame_storage :: () {
    if frame.active finish_frame(0);
    array_free(frame.rectangles);
    array_free(frame.triangles);
    array_free(frame.meshes);
    array_free(frame.instances);
    #if !D3D12 array_free(frame.lit_instances);
    array_free(frame.batches);
    frame = .{};
}

finish_frame :: (native_draws: s64) {
    frame.active = 0;
    frame.drawing = .{};
    frame.window_drawing = .{};
    frame.last_stats = .{rectangle_calls = frame.rectangle_calls, native_draws = native_draws};
    backend.discard_draws();
}

draw_2d_scope_error :: (operation: string) -> string {
    if !frame.active return tprint("Call begin_frame() before %(). Draw after it returns a .READY owner.", operation);
    if frame.view.active return tprint("Call end_3d() before %().", operation);
    return "";
}

finite_point :: (point: Vec2) -> bool {
    return Math.is_finite(point.x) && Math.is_finite(point.y);
}

append_box :: (left: float32, top: float32, right: float32, bottom: float32, vertex: backend.Vertex,
               texture_id: u64 = 0) {
    x0 := 2 * left / frame.width - 1;
    x1 := 2 * right / frame.width - 1;
    y0 := 2 * top / frame.height - 1;
    y1 := 2 * bottom / frame.height - 1;
    corners := backend.Vertex.[vertex, vertex, vertex, vertex];
    corners[0].position = .[x0, y0];
    corners[1].position = .[x1, y0];
    corners[2].position = .[x1, y1];
    corners[3].position = .[x0, y1];
    append_quad(texture_id, corners);
}

append_quad :: (texture_id: u64, corners: [4] backend.Vertex) {
    rectangle: backend.Rectangle = .[corners[0], corners[1], corners[2], corners[0], corners[2], corners[3]];
    array_add(*frame.rectangles, rectangle);
    if frame.batches.count {
        last := *frame.batches[frame.batches.count - 1];
        if !last.depth && last.count && last.count < frame.batch_limit && last.output_id == frame.output_id &&
           last.texture_id == texture_id && same_effect(*last.effect, *frame.effect) {
            last.count += 1;
            return;
        }
    }
    array_add(*frame.batches, backend.Batch.{output_id = frame.output_id, texture_id = texture_id,
                                             count = 1, effect = frame.effect});
}

color_bytes :: (color: Color) -> [4] u8 {
    return .[color.red, color.green, color.blue, color.alpha];
}

#scope_file

#import "Basic";

Math :: #import "Math";

use_d3d12 :: () -> bool {
    Compiler :: #import "Compiler";
    String :: #import "String";
    choice: string;
    for arg: Compiler.get_build_options().compile_time_command_line {
        if !String.begins_with_nocase(arg, "mrkn_") continue;
        if choice || (arg != "mrkn_backend=vulkan" && arg != "mrkn_backend=d3d12") {
            Compiler.compiler_report(tprint("Invalid or repeated option %. Specify mrkn_backend=vulkan or mrkn_backend=d3d12 once.", arg));
        }
        choice = arg;
    }
    return choice == "mrkn_backend=d3d12";
}

same_effect :: (a: *backend.Effect, b: *backend.Effect) -> bool {
    if !a.active return !b.active;
    return b.active && memcmp(*a.parameters, *b.parameters, size_of(a.parameters)) == 0;
}
