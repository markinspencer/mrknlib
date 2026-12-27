FrameStats :: struct {
    rectangle_calls: s64;
    native_draws: s64;
}

FrameStatus :: enum {
    FAILED;
    READY;
    SKIPPED;
}

FrameOwner :: struct {
    status: FrameStatus;
    generation: u64;
}

frame_stats :: () -> FrameStats {
    return frame.last_stats;
}

begin_drawing :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.active && frame.stage != .PREPARING return false, "End the current frame before begin_drawing().";
    if frame.output_id return false, "Call end_texture_mode() before begin_drawing().";
    if !frame.active open_frame();
    frame.stage = .DRAWING;
    return true, "";
}

end_drawing :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.active && frame.stage == .OWNED return false, "End this frame with end_frame(owner).";
    error := "Call begin_drawing() before end_drawing().";
    presented: bool;
    if frame.active && frame.stage == .DRAWING error, presented = present_frame();
    timing.record_drawing(*window.clock, presented);
    if window.reader == .LIBRARY read_events(rest_while_minimized = true);
    return !error, error;
}

clear_background :: (color: Color) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before clear_background().";
    if frame.view.active return false, "Call end_3d() before clear_background().";
    if frame.output_id {
        frame.uncleared = false;
        backend.queue_texture(frame.output_id);
        array_add(*frame.batches, backend.Batch.{output_id = frame.output_id, clear = color_bytes(color)});
    } else if window_is_untouched() {
        frame.background = color;
    } else {
        effect := frame.effect;
        frame.effect = .{};
        append_box(0, 0, frame.width, frame.height, .{color = .[color.r, color.g, color.b, 255]});
        frame.effect = effect;
    }
    return true, "";
}

begin_frame :: (background: Color, rectangle_batch_limit: s32 = 0) -> FrameOwner, string {
    if window.handle == null return .{}, NO_WINDOW;
    if frame.active && frame.stage != .PREPARING return .{}, "End or cancel the current frame before starting another frame.";
    if frame.output_id return .{}, "Call end_texture_mode() before begin_frame().";
    if rectangle_batch_limit < 0 return .{}, "Rectangle batch limit must be zero or positive.";
    width, height := drawable_size();
    if width <= 0 || height <= 0 {
        if frame.active finish_frame(0);
        return .{status = .SKIPPED}, "";
    }

    if !frame.active open_frame();
    frame.stage = .OWNED;
    frame.background = background;
    if rectangle_batch_limit frame.batch_limit = xx rectangle_batch_limit;
    timing.record_ready(*window.clock);
    return .{status = .READY, generation = frame.active}, "";
}

begin_texture_mode :: (target: RenderTexture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.view.active return false, "Call end_3d() before begin_texture_mode().";
    if frame.output_id return false, "Call end_texture_mode() before starting another render texture.";
    if !backend.is_render_target(target.id) return false, "Provide a live render texture to begin_texture_mode().";

    if !frame.active open_frame();
    width, height := backend.texture_size(target.id);
    frame.window_drawing = frame.drawing;
    frame.drawing = .{output_id = target.id, width = xx width, height = xx height, uncleared = true};
    return true, "";
}

end_texture_mode :: () -> bool, string {
    if !frame.output_id return false, "Call begin_texture_mode() before end_texture_mode().";
    if frame.camera.active return false, "Call end_mode_2d() before end_texture_mode().";
    if frame.effect.active return false, "Call end_effect() before end_texture_mode().";
    frame.drawing = frame.window_drawing;
    return true, "";
}

begin_mode_2d :: (camera: Camera2D) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_mode_2d().";
    if frame.view.active return false, "Call end_3d() before begin_mode_2d().";
    if frame.camera.active return false, "Call end_mode_2d() before starting another camera.";
    if !finite_point(camera.offset) || !finite_point(camera.target) ||
       !Math.is_finite(camera.rotation) || !Math.is_finite(camera.zoom) {
        return false, "The offset, target, rotation and zoom of a camera must be finite.";
    }
    cosine, sine := turn(camera.rotation);
    cosine *= camera.zoom;
    sine *= camera.zoom;
    target := camera.target;
    frame.camera = .{
        active = true,
        zoom = camera.zoom,
        x_axis = .[cosine, sine],
        y_axis = .[-sine, cosine],
        offset = .[camera.offset.x - target.x * cosine + target.y * sine,
                   camera.offset.y - target.x * sine - target.y * cosine]
    };
    return true, "";
}

end_mode_2d :: () -> bool, string {
    if !frame.camera.active return false, "Call begin_mode_2d() before end_mode_2d().";
    frame.camera = .{};
    return true, "";
}

begin_effect :: (parameters: [4] float32) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_effect().";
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

end_frame :: (owner: FrameOwner) -> bool, error: string, presented: bool {
    error := frame_ownership_error(owner);
    if error return false, error, false;
    presented: bool;
    error, presented = present_frame();
    if presented timing.record_presentation(*window.clock);
    return !error, error, presented;
}

cancel_frame :: (owner: FrameOwner) -> bool, string {
    error := frame_ownership_error(owner);
    if error return false, error;
    finish_frame(0);
    return true, "";
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
timing :: #import "mrknlib/timing";
#import "mrknlib/angles";

last_frame_generation: u64;

frame_ownership_error :: (owner: FrameOwner) -> string {
    if owner.status != .READY return "Only a ready frame owner can end or cancel a frame.";
    if !frame.active return "There is no active frame to end or cancel.";
    if owner.generation != frame.active return "This owner belongs to a different frame.";
    return "";
}

open_frame :: () {
    width, height := window_size();
    last_frame_generation += 1;
    frame.active = last_frame_generation;
    frame.stage = .PREPARING;
    frame.background = BLACK;
    frame.drawing = .{width = xx max(width, 1), height = xx max(height, 1)};
    frame.batch_limit = 0xffffffff;
    frame.rectangle_calls = 0;
    restart(*frame.rectangles);
    restart(*frame.triangles);
    restart(*frame.meshes);
    restart(*frame.instances);
    restart(*frame.lit_instances);
    restart(*frame.batches);

    restart :: (items: *[..] $T) {
        items.count = 0;
        if !items.data items.allocator = context.default_allocator;
    }
}

window_is_untouched :: () -> bool {
    for frame.batches if !it.output_id return false;
    return true;
}

present_frame :: () -> error: string, presented: bool {
    draws: s64;
    defer finish_frame(draws);
    if frame.view.active return "Frame discarded. Call end_3d() before the frame ends.", false;
    if frame.output_id return "Frame discarded. Call end_texture_mode() before the frame ends.", false;
    if frame.camera.active return "Frame discarded. Call end_mode_2d() before the frame ends.", false;
    if frame.effect.active return "Frame discarded. Call end_effect() before the frame ends.", false;
    width, height := drawable_size();
    if width <= 0 || height <= 0 return "", false;

    window.stop_renderer = backend.shutdown;
    presented: bool;
    error: string;
    presented, error, draws = backend.present(window.handle, width, height, color_bytes(frame.background),
                                              frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                              frame.instances, frame.lit_instances);
    return error, presented && !error;
}
