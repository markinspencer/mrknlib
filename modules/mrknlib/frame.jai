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
    #if CUSTOM_FRAME_CONTROL {
        if frame.active && frame.stage == .DRAWING error = keep_for_swap();
    } else {
        presented: bool;
        if frame.active && frame.stage == .DRAWING {
            error, presented = present_frame();
            report_frame(error, presented);
        }
        timing.record_drawing(*window.clock, presented);
        if window.reader == .LIBRARY read_events(rest_while_minimized = true);
    }
    return !error, error;
}

swap_screen_buffer :: () -> bool, string {
    if window.handle == null return false, NO_WINDOW;
    if frame.active && frame.stage == .OWNED return false, "End this frame with end_frame(owner).";
    if frame.output_id return false, "Call end_texture_mode() before swap_screen_buffer().";
    if !frame.active || (frame.stage == .PREPARING && !frame.waits_for_swap) return true, "";
    show_to_both_eyes();
    drawing, stage := frame.drawing, frame.stage;
    error, presented := show_frame();
    report_frame(error, presented);
    if stage == .DRAWING {
        open_frame();
        frame.drawing, frame.stage = drawing, stage;
        frame.already_shown = presented;
        start_recording();
    }
    return !error, error;
}

clear_background :: (color: Color) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before clear_background().";
    if frame.view.active return false, "Call end_mode_3d() before clear_background().";
    show_to_both_eyes();
    defer start_recording();
    if frame.output_id {
        append_clear(color_bytes(color));
    } else if window_is_untouched() && !frame.clip.active {
        frame.background = color;
        frame.already_shown = false;
    } else {
        blend, effect, modes := frame.blend, frame.effect, frame.modes;
        frame.blend = .{};
        frame.effect = .{};
        frame.modes = 0;
        rgba := color_bytes(color);
        if rgba[3] != 255 frame.blend = ifx window.flags & .WINDOW_TRANSPARENT then REPLACE_PREMULTIPLIED else REPLACE;
        append_box(0, 0, frame.width, frame.height, .{color = rgba});
        frame.blend = blend;
        frame.effect = effect;
        frame.modes = modes;
        clear_window_depth();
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
    if frame.view.active return false, "Call end_mode_3d() before begin_texture_mode().";
    if frame.output_id return false, "Call end_texture_mode() before starting another render texture.";
    if !backend.is_render_target(target.id) return false, "Provide a live render texture to begin_texture_mode().";
    shapes_id := frame.shapes.texture.id;
    if shapes_id && (shapes_id == target.id || shapes_id == renderer_types.depth_id(target.id)) return false, "Choose another texture with set_shapes_texture() before drawing into this one.";

    if !frame.active open_frame();
    show_to_both_eyes();
    width, height, has_contents := backend.texture_size(target.id);
    frame.window_drawing = frame.drawing;
    frame.drawing = .{output_id = target.id, width = xx width, height = xx height};
    backend.queue_texture(target.id);
    if !has_contents append_clear(color_bytes(BLANK));
    return true, "";
}

end_texture_mode :: () -> bool, string {
    if !frame.output_id return false, "Call begin_texture_mode() before end_texture_mode().";
    if frame.view.active return false, "Call end_mode_3d() before end_texture_mode().";
    if frame.camera.active return false, "Call end_mode_2d() before end_texture_mode().";
    if frame.clip.active return false, "Call end_scissor_mode() before end_texture_mode().";
    if frame.blending return false, "Call end_blend_mode() before end_texture_mode().";
    if frame.effect.active return false, "Call end_effect() before end_texture_mode().";
    if shader_is_active() return false, "Call end_shader_mode() before end_texture_mode().";
    if stereo_is_active() return false, "Call end_vr_stereo_mode() before end_texture_mode().";
    frame.drawing = frame.window_drawing;
    start_recording();
    return true, "";
}

begin_mode_2d :: (camera: Camera2D) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_mode_2d().";
    if frame.view.active return false, "Call end_mode_3d() before begin_mode_2d().";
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
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_scissor_mode().";
    if frame.clip.active return false, "Call end_scissor_mode() before starting another clip.";
    if width < 0 || height < 0 return false, "The width and height of a clip cannot be negative.";
    frame.clip_edges = .{xx x, xx y, xx (cast(float64) x + width), xx (cast(float64) y + height)};
    frame.clip = clip_inside(frame.drawing);
    return true, "";
}

end_scissor_mode :: () -> bool, string {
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
    if !frame.output_id show_to_both_eyes();
    width, height := window_size();
    drawing := ifx frame.output_id then *frame.window_drawing else *frame.drawing;
    drawing.width = xx max(width, 1);
    drawing.height = xx max(height, 1);
    drawing.four_samples = xx (window.flags & .MSAA_4X_HINT);
    if drawing.clip.active drawing.clip = clip_inside(drawing.*);
    drawing.shader.pixel_width, drawing.shader.pixel_height = pixels_of_window();
    if drawing.view.active {
        using drawing.view;
        width, height = pixels_of_window();
        if !(drawing.modes & .BOTH_EYES) scale_x = -scale_y * height / width;
    }
}

pixels_of_output :: () -> width: float64, height: float64 {
    if frame.output_id return frame.width, frame.height;
    width, height := pixels_of_window();
    return width, height;
}

pixels_of_window :: () -> width: float64, height: float64 {
    width, height := drawable_size();
    if width <= 0 || height <= 0 width, height = window_size();
    return max(width, 1), max(height, 1);
}

finish_drawings_into :: (texture_id: u64) -> error: string {
    return finish_drawings(texture_id, readers = false);
}

finish_drawings_with :: (texture_id: u64) -> error: string {
    return finish_drawings(texture_id, readers = true);
}

window_shows :: (texture_id: u64) -> bool {
    if !frame.active return false;
    for frame.batches if !it.output_id && reads_texture(it, texture_id) return true;
    return false;
}

count_of :: (batch: *backend.Batch, $Item: Type) -> s64 {
    #if Item == backend.Mesh_Draw       return ifx batch.mesh then 1 else 0;
    #if Item == backend.Shader_Vertex   return ifx batch.shader_setup && !batch.mesh then batch.count else 0;
    #if Item == backend.Shader_Instance return ifx batch.shader_setup && batch.instanced then batch.count else 0;
    if batch.shader_setup return 0;
    #if Item == backend.Rectangle    return ifx !batch.depth then batch.count else 0;
    #if Item == backend.Triangle     return ifx batch.depth && !batch.mesh then batch.count else 0;
    #if Item == backend.Mesh_Data    return ifx batch.instanced then batch.count else 0;
    #if Item == backend.Square       return ifx batch.square then 1 else 0;
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
timing :: #import "mrknlib/timing";
renderer_types :: #import "mrknlib/renderer_types";
#import "mrknlib/angles";

reads_texture :: (batch: backend.Batch, texture_id: u64) -> bool {
    if batch.texture_id == texture_id return true;
    for backend.textures_of_setup(frame.shaders, batch.shader_setup) if it.picture_id == texture_id return true;
    return false;
}

finish_drawings :: (texture_id: u64, readers: bool) -> error: string {
    if !frame.active return "";
    waiting := false;
    for frame.batches if it.output_id waiting |= it.output_id == texture_id || (readers && reads_texture(it, texture_id));
    if !waiting return "";
    if window_shows_an_earlier_picture() {
        return "The window shows an earlier picture of a render texture that was drawn again in this frame. Call end_drawing() first.";
    }
    show_to_both_eyes();
    error := submit_target_drawings();
    start_recording();
    return error;
}

REPLACE :: backend.Blend.{color = .{.ONE, .ZERO, .ADD}, alpha = .{.ONE, .ZERO, .ADD}};
REPLACE_PREMULTIPLIED :: backend.Blend.{color = .{.SRC_ALPHA, .ZERO, .ADD}, alpha = .{.ONE, .ZERO, .ADD}};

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
    frame.window_has_depth = false;
    frame.waits_for_swap, frame.already_shown = false, false;
    frame.prepared = .{};
    restart(*frame.rectangles);
    restart(*frame.triangles);
    restart(*frame.meshes);
    restart(*frame.instances);
    restart(*frame.squares);
    restart(*frame.shaders.vertices);
    restart(*frame.shaders.instances);
    restart(*frame.shaders.setups);
    restart(*frame.shaders.values);
    restart(*frame.shaders.textures);
    restart(*frame.batches);

    restart :: (items: *[..] $T) {
        items.count = 0;
        if !items.data items.allocator = context.default_allocator;
    }
}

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
        if batch.output_id continue;
        for drawings {
            shown := reads_texture(batch, it.output_id) || reads_texture(batch, renderer_types.depth_id(it.output_id));
            if shown && it.batch > index return true;
        }
    }
    return false;
}

submit_target_drawings :: () -> error: string {
    batches: [..] backend.Batch;
    defer array_free(batches);
    for frame.batches if it.output_id array_add(*batches, it);
    rectangles, triangles := drawn_into_targets(frame.rectangles), drawn_into_targets(frame.triangles);
    meshes, instances := drawn_into_targets(frame.meshes), drawn_into_targets(frame.instances);
    squares := drawn_into_targets(frame.squares);
    defer array_free(rectangles);
    defer array_free(triangles);
    defer array_free(meshes);
    defer array_free(instances);
    defer array_free(squares);
    shaders := frame.shaders;
    shaders.vertices = drawn_into_targets(frame.shaders.vertices);
    defer array_free(shaders.vertices);
    shaders.instances = drawn_into_targets(frame.shaders.instances);
    defer array_free(shaders.instances);
    error, draws := backend.draw_targets(rectangles, batches, triangles, meshes, instances, shaders, squares);
    frame.early_draws += draws;
    if error return error;
    keep_window_drawings();
    backend.release_finished_textures(frame.batches, frame.shaders, frame.output_id);
    return "";
}

drawn_into_targets :: (items: [] $Item) -> [..] Item {
    drawn: [..] Item;
    first: s64;
    for * frame.batches {
        count := count_of(it, Item);
        if it.output_id array_add(*drawn, ..array_view(items, first, count));
        first += count;
    }
    return drawn;
}

keep_window_drawings :: () {
    keep(*frame.rectangles);
    keep(*frame.triangles);
    keep(*frame.meshes);
    keep(*frame.instances);
    keep(*frame.squares);
    keep(*frame.shaders.vertices);
    keep(*frame.shaders.instances);
    kept: s64;
    for batch: frame.batches {
        if batch.output_id continue;
        frame.batches[kept] = batch;
        kept += 1;
    }
    frame.batches.count = kept;
    close_batch();

    keep :: (items: *[..] $Item) {
        first, kept: s64;
        for * frame.batches {
            count := count_of(it, Item);
            if !it.output_id {
                for first..first + count - 1 { items.data[kept] = items.data[it]; kept += 1; }
            }
            first += count;
        }
        items.count = kept;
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
    for frame.batches if it.output_id return submit_target_drawings();
    return "";
}

present_frame :: () -> error: string, presented: bool {
    open_mode := discarding_error();
    if open_mode {
        finish_frame(0);
        return open_mode, false;
    }
    error, presented := show_frame();
    return error, presented;
}

keep_for_swap :: () -> error: string {
    error := discarding_error();
    if error {
        finish_frame(0);
        report_frame(error, false);
        return error;
    }
    frame.stage = .PREPARING;
    frame.waits_for_swap = true;
    return "";
}

discarding_error :: () -> string {
    if frame.view.active return "Frame discarded. Call end_mode_3d() before the frame ends.";
    if frame.output_id return "Frame discarded. Call end_texture_mode() before the frame ends.";
    if frame.camera.active return "Frame discarded. Call end_mode_2d() before the frame ends.";
    if frame.clip.active return "Frame discarded. Call end_scissor_mode() before the frame ends.";
    if frame.blending return "Frame discarded. Call end_blend_mode() before the frame ends.";
    if frame.effect.active return "Frame discarded. Call end_effect() before the frame ends.";
    if shader_is_active() return "Frame discarded. Call end_shader_mode() before the frame ends.";
    if stereo_is_active() return "Frame discarded. Call end_vr_stereo_mode() before the frame ends.";
    return "";
}

show_frame :: () -> error: string, presented: bool {
    draws: s64;
    defer finish_frame(draws);
    if frame.already_shown && window_is_untouched() {
        error := draw_only_into_targets();
        draws = frame.early_draws;
        return error, !error;
    }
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
                                              frame.instances, frame.shaders, frame.squares);
    draws += frame.early_draws;
    return error, presented && !error;
}
