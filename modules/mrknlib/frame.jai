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
    fit_drawing_to_window();
    frame.stage = .DRAWING;
    return true, "";
}

end_drawing :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.active && frame.stage == .OWNED return false, "End this frame with end_frame(owner).";
    error := "Call begin_drawing() before end_drawing().";
    presented: bool;
    if frame.active && frame.stage == .DRAWING {
        error, presented = present_frame();
        report_frame(error, presented);
    }
    timing.record_drawing(*window.clock, presented);
    if window.reader == .LIBRARY read_events(rest_while_minimized = true);
    return !error, error;
}

clear_background :: (color: Color) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before clear_background().";
    if frame.view.active return false, "Call end_3d() before clear_background().";
    if frame.output_id {
        frame.uncleared = false;
        append_clear(color_bytes(color));
    } else if window_is_untouched() && !frame.clip.active {
        frame.background = color;
    } else {
        blend, effect := frame.blend, frame.effect;
        frame.blend = .{};
        frame.effect = .{};
        rgba := color_bytes(color);
        if D3D12 rgba[3] = 255;
        if rgba[3] != 255 frame.blend = REPLACE;
        append_box(0, 0, frame.width, frame.height, .{color = rgba});
        frame.blend = blend;
        frame.effect = effect;
    }
    return true, "";
}

begin_frame :: (background: Color, rectangle_batch_limit: int = 0) -> FrameOwner, string {
    if window.handle == null return .{}, NO_WINDOW;
    if frame.active && frame.stage != .PREPARING return .{}, "End or cancel the current frame before starting another frame.";
    if frame.output_id return .{}, "Call end_texture_mode() before begin_frame().";
    if rectangle_batch_limit < 0 return .{}, "Rectangle batch limit must be zero or positive.";
    width, height := drawable_size();
    if width <= 0 || height <= 0 {
        if !frame.active return .{status = .SKIPPED}, "";
        error := draw_only_into_targets();
        finish_frame(frame.early_draws);
        return .{status = ifx error then .FAILED else .SKIPPED}, error;
    }

    if !frame.active open_frame();
    fit_drawing_to_window();
    frame.stage = .OWNED;
    frame.background = background;
    if rectangle_batch_limit frame.batch_limit = xx min(rectangle_batch_limit, 0xffff_ffff);
    timing.record_ready(*window.clock);
    return .{status = .READY, generation = frame.active}, "";
}

begin_texture_mode :: (target: RenderTexture2D) -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.view.active return false, "Call end_3d() before begin_texture_mode().";
    if frame.output_id return false, "Call end_texture_mode() before starting another render texture.";
    if !backend.is_render_target(target.id) return false, "Provide a live render texture to begin_texture_mode().";
    if target.id == frame.shapes.texture.id return false, "Choose another texture with set_shapes_texture() before drawing into this one.";

    if !frame.active open_frame();
    width, height, has_contents := backend.texture_size(target.id);
    frame.window_drawing = frame.drawing;
    frame.drawing = .{output_id = target.id, width = xx width, height = xx height, uncleared = D3D12};
    if D3D12 return true, "";
    backend.queue_texture(target.id);
    if !has_contents append_clear(color_bytes(BLANK));
    return true, "";
}

end_texture_mode :: () -> bool, string {
    if !frame.output_id return false, "Call begin_texture_mode() before end_texture_mode().";
    if frame.camera.active return false, "Call end_mode_2d() before end_texture_mode().";
    if frame.clip.active return false, "Call end_scissor_mode() before end_texture_mode().";
    if frame.blending return false, "Call end_blend_mode() before end_texture_mode().";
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

begin_scissor_mode :: (x: int, y: int, width: int, height: int) -> bool, string {
    if D3D12 return false, refused_without_vulkan("begin_scissor_mode");
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_scissor_mode().";
    if frame.view.active return false, "Call end_3d() before begin_scissor_mode().";
    if frame.clip.active return false, "Call end_scissor_mode() before starting another clip.";
    if width < 0 || height < 0 return false, "The width and height of a clip cannot be negative.";
    frame.clip_edges = .{xx x, xx y, xx (cast(float64) x + width), xx (cast(float64) y + height)};
    frame.clip = clip_inside(frame.drawing);
    return true, "";
}

end_scissor_mode :: () -> bool, string {
    if D3D12 return false, needs_vulkan("end_scissor_mode");
    if !frame.clip.active return false, "Call begin_scissor_mode() before end_scissor_mode().";
    frame.clip = .{};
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

#scope_module

fit_drawing_to_window :: () {
    width, height := window_size();
    drawing := ifx frame.output_id then *frame.window_drawing else *frame.drawing;
    drawing.width = xx max(width, 1);
    drawing.height = xx max(height, 1);
    if drawing.clip.active drawing.clip = clip_inside(drawing.*);
    if drawing.view.active drawing.view.scale_x = -drawing.view.scale_y * drawing.height / drawing.width;
}

finish_drawings_into :: (texture_id: u64) -> error: string {
    return finish_drawings(texture_id, readers = false);
}

finish_drawings_with :: (texture_id: u64) -> error: string {
    return finish_drawings(texture_id, readers = true);
}

window_shows :: (texture_id: u64) -> bool {
    if !frame.active return false;
    for frame.batches if !it.output_id && it.texture_id == texture_id return true;
    return false;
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

finish_drawings :: (texture_id: u64, readers: bool) -> error: string {
    if !frame.active return "";
    waiting := false;
    for frame.batches if it.output_id waiting |= it.output_id == texture_id || (readers && it.texture_id == texture_id);
    if !waiting return "";
    #if D3D12 {
        return "This render texture was drawn in the current frame. Read it after end_drawing(). Reading it at once needs the Vulkan renderer.";
    } else {
        if frame.view.active return "Call end_3d() before reading or changing a render texture.";
        if window_shows_an_earlier_picture() {
            return "The window shows an earlier picture of a render texture that was drawn again in this frame. Call end_drawing() first.";
        }
        return submit_target_drawings();
    }
}

REPLACE :: backend.Blend.{color = .{.ONE, .ZERO, .ADD}, alpha = .{.ONE, .ZERO, .ADD}};

last_frame_generation: u64;

frame_ownership_error :: (owner: FrameOwner) -> string {
    if owner.status != .READY return "Only a ready frame owner can end or cancel a frame.";
    if !frame.active return "There is no active frame to end or cancel.";
    if owner.generation != frame.active return "This owner belongs to a different frame.";
    return "";
}

open_frame :: () {
    last_frame_generation += 1;
    frame.active = last_frame_generation;
    frame.stage = .PREPARING;
    frame.background = BLACK;
    frame.drawing = .{};
    frame.batch_limit = 0xffffffff;
    frame.rectangle_calls = 0;
    frame.early_draws = 0;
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

#if !D3D12 {
    window_shows_an_earlier_picture :: () -> bool {
        Last_Drawing :: struct { output_id: u64; batch: s64; }
        drawings: [..] Last_Drawing;
        defer array_free(drawings);
        for batch, index: frame.batches {
            if !batch.output_id continue;
            known := false;
            for *drawings if it.output_id == batch.output_id {
                it.batch = index;
                known = true;
            }
            if !known array_add(*drawings, .{batch.output_id, index});
        }
        for batch, index: frame.batches {
            if batch.output_id || !batch.texture_id continue;
            for drawings if it.output_id == batch.texture_id && it.batch > index return true;
        }
        return false;
    }

    submit_target_drawings :: () -> error: string {
        batches: [..] backend.Batch;
        rectangles: [..] backend.Rectangle;
        defer array_free(batches);
        defer array_free(rectangles);
        first: s64;
        for batch: frame.batches {
            count := rectangle_count(batch);
            if batch.output_id {
                array_add(*batches, batch);
                array_add(*rectangles, ..array_view(frame.rectangles, first, count));
            }
            first += count;
        }
        error, draws := backend.draw_targets(rectangles, batches);
        frame.early_draws += draws;
        if error return error;
        keep_window_drawings();
        backend.release_finished_textures(frame.batches, frame.output_id);
        return "";
    }

    keep_window_drawings :: () {
        first, kept_rectangles, kept_batches: s64;
        for batch: frame.batches {
            count := rectangle_count(batch);
            if !batch.output_id {
                for 0..count - 1 frame.rectangles[kept_rectangles + it] = frame.rectangles[first + it];
                kept_rectangles += count;
                frame.batches[kept_batches] = batch;
                kept_batches += 1;
            }
            first += count;
        }
        frame.rectangles.count = kept_rectangles;
        frame.batches.count = kept_batches;
        close_batch();
    }

    rectangle_count :: (batch: backend.Batch) -> s64 {
        return ifx batch.depth then 0 else cast(s64) batch.count;
    }
}

clip_inside :: (drawing: Drawing_State) -> backend.Clip {
    using drawing;
    return .{
        active = true,
        left = clamp(clip_edges.left / width, 0.0, 1.0),
        top = clamp(clip_edges.top / height, 0.0, 1.0),
        right = clamp(clip_edges.right / width, 0.0, 1.0),
        bottom = clamp(clip_edges.bottom / height, 0.0, 1.0)
    };
}

window_is_untouched :: () -> bool {
    for frame.batches if !it.output_id return false;
    return true;
}

draw_only_into_targets :: () -> error: string {
    #if !D3D12 {
        for frame.batches if it.output_id return submit_target_drawings();
    }
    return "";
}

present_frame :: () -> error: string, presented: bool {
    draws: s64;
    defer finish_frame(draws);
    if frame.view.active return "Frame discarded. Call end_3d() before the frame ends.", false;
    if frame.output_id return "Frame discarded. Call end_texture_mode() before the frame ends.", false;
    if frame.camera.active return "Frame discarded. Call end_mode_2d() before the frame ends.", false;
    if frame.clip.active return "Frame discarded. Call end_scissor_mode() before the frame ends.", false;
    if frame.blending return "Frame discarded. Call end_blend_mode() before the frame ends.", false;
    if frame.effect.active return "Frame discarded. Call end_effect() before the frame ends.", false;
    width, height := drawable_size();
    if width <= 0 || height <= 0 {
        error := draw_only_into_targets();
        draws = frame.early_draws;
        return error, false;
    }

    window.stop_renderer = backend.shutdown;
    presented: bool;
    error: string;
    presented, error, draws = backend.present(window.handle, width, height, color_bytes(frame.background),
                                              frame.rectangles, frame.batches, frame.triangles, frame.meshes,
                                              frame.instances, frame.lit_instances);
    draws += frame.early_draws;
    return error, presented && !error;
}
