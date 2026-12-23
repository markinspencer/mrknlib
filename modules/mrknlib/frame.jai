Frame_Stats :: struct {
    rectangle_calls: s64;
    native_draws: s64;
}

Frame_Status :: enum {
    FAILED;
    READY;
    SKIPPED;
}

Frame_Owner :: struct {
    status: Frame_Status;
    generation: u64;
}

frame_stats :: () -> Frame_Stats {
    return frame.last_stats;
}

begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> Frame_Owner, string {
    if window.handle == null return .{}, "Open a window before drawing.";
    if frame.active return .{}, "End or cancel the current frame before starting another frame.";
    if rectangle_batch_limit < 0 return .{}, "Rectangle batch limit must be zero or positive.";
    pixels_x, pixels_y := drawable_size();
    if pixels_x <= 0 || pixels_y <= 0 return .{status = .SKIPPED}, "";
    width, height := window_size();
    if width <= 0 || height <= 0 return .{status = .SKIPPED}, "";
    if last_frame_generation == 0xffffffffffffffff return .{}, "No more frame owners are available.";

    last_frame_generation += 1;
    frame.active = last_frame_generation;
    frame.background = background;
    frame.drawing = .{width = xx width, height = xx height};
    frame.batch_limit = ifx rectangle_batch_limit then cast(u32) rectangle_batch_limit else 0xffffffff;
    frame.rectangle_calls = 0;
    frame.rectangles.count = 0;
    frame.triangles.count = 0;
    frame.meshes.count = 0;
    frame.instances.count = 0;
    frame.batches.count = 0;
    if !frame.rectangles.data frame.rectangles.allocator = context.default_allocator;
    if !frame.triangles.data frame.triangles.allocator = context.default_allocator;
    if !frame.meshes.data frame.meshes.allocator = context.default_allocator;
    if !frame.instances.data frame.instances.allocator = context.default_allocator;
    #if !graphics.D3D12 {
        frame.lit_instances.count = 0;
        if !frame.lit_instances.data frame.lit_instances.allocator = context.default_allocator;
    }
    if !frame.batches.data frame.batches.allocator = context.default_allocator;
    timing.record_ready(*window.clock);
    return .{status = .READY, generation = frame.active}, "";
}

begin_target :: (target: Texture, background: Color) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_target().";
    if frame.view.active return false, "Call end_3d() before begin_target().";
    if frame.output_id return false, "Call end_target() before starting another target.";
    if !backend.is_render_target(target.id) return false, "Provide a live render target to begin_target().";

    width, height := backend.texture_size(target.id);
    frame.window_drawing = frame.drawing;
    frame.drawing = .{output_id = target.id, width = xx width, height = xx height};
    backend.queue_texture(target.id);
    array_add(*frame.batches, backend.Batch.{output_id = target.id, clear = color_bytes(background)});
    return true, "";
}

end_target :: () -> bool, string {
    if !frame.output_id return false, "Call begin_target() before end_target().";
    if frame.effect.active return false, "Call end_effect() before end_target().";
    frame.drawing = frame.window_drawing;
    return true, "";
}

begin_effect :: (parameters: [4] float32) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_effect().";
    if frame.view.active return false, "Call end_3d() before begin_effect().";
    if frame.effect.active return false, "Call end_effect() before starting another effect.";
    for parameters if !Math.is_finite(it) return false, "Effect parameters must be finite.";
    frame.effect = .{active = true, parameters = parameters};
    return true, "";
}

end_effect :: () -> bool, string {
    if !frame.effect.active return false, "Call begin_effect() before end_effect().";
    frame.effect = .{};
    return true, "";
}

end_frame :: (owner: Frame_Owner) -> bool, string {
    ownership_error := frame_ownership_error(owner);
    if ownership_error return false, ownership_error;
    draws: s64;
    defer finish_frame(draws);
    if frame.view.active return false, "Frame discarded. Call end_3d() before end_frame(owner).";
    if frame.output_id return false, "Frame discarded. Call end_target() before end_frame(owner).";
    if frame.effect.active return false, "Frame discarded. Call end_effect() before end_frame(owner).";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "";

    window.stop_renderer = backend.shutdown;
    presented: bool;
    error: string;
    #if graphics.D3D12 {
        presented, error, draws = backend.present(window.handle, width, height, color_bytes(frame.background),
                                                  frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                                  frame.instances);
    } else {
        presented, error, draws = backend.present(window.handle, width, height, color_bytes(frame.background),
                                                  frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                                  frame.instances, frame.lit_instances);
    }
    if presented && !error timing.record_presentation(*window.clock);
    return presented, error;
}

cancel_frame :: (owner: Frame_Owner) -> bool, string {
    error := frame_ownership_error(owner);
    if error return false, error;
    finish_frame(0);
    return true, "";
}

present_clear :: (color: Color) -> bool, string {
    owner, error := begin_frame(color);
    if owner.status != .READY return false, error;
    return end_frame(owner);
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;
platform :: #import "mrknlib/platform"(Button_State);
using platform;
timing :: #import "mrknlib/timing";

last_frame_generation: u64;

frame_ownership_error :: (owner: Frame_Owner) -> string {
    if owner.status != .READY return "Only a ready frame owner can end or cancel a frame.";
    if !frame.active return "There is no active frame to end or cancel.";
    if owner.generation != frame.active return "This owner belongs to a different frame.";
    return "";
}
