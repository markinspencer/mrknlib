Frame_Stats :: struct {
    rectangle_calls: s64;
    native_draws: s64;
}

frame_stats :: () -> Frame_Stats {
    return frame.last_stats;
}

begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> bool, string {
    if window.handle == null return false, "Open a window before drawing.";
    if frame.active return false, "Call end_frame() before starting another frame.";
    if rectangle_batch_limit < 0 return false, "Rectangle batch limit must be zero or positive.";
    pixels_x, pixels_y := drawable_size();
    if pixels_x <= 0 || pixels_y <= 0 return false, "";
    width, height := window_size();
    if width <= 0 || height <= 0 return false, "";

    frame.active = true;
    frame.background = background;
    frame.drawing = .{width = xx width, height = xx height};
    frame.sprite_error = "";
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
    if !frame.batches.data frame.batches.allocator = context.default_allocator;
    return true, "";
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

end_frame :: () -> bool, string {
    if !frame.active return false, "Call begin_frame() before end_frame().";
    frame.active = false;
    defer backend.discard_draws();
    frame.last_stats = .{rectangle_calls = frame.rectangle_calls};
    defer frame.drawing = .{};
    if frame.view.active return false, "Frame discarded. Call end_3d() before end_frame().";
    if frame.output_id return false, "Frame discarded. Call end_target() before end_frame().";
    if frame.effect.active return false, "Frame discarded. Call end_effect() before end_frame().";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "";

    window.stop_renderer = backend.shutdown;
    presented, error, draws := backend.present(window.handle, width, height, color_bytes(frame.background),
                                              frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                              frame.instances);
    frame.last_stats.native_draws = draws;
    return presented, error;
}

present_clear :: (color: Color) -> bool, string {
    ok, error := begin_frame(color);
    if !ok return false, error;
    return end_frame();
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;
platform :: #import "mrknlib/platform"(Button_State);
using platform;
