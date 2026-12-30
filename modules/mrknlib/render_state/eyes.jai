Eye_View :: struct {
    offset, projection: Rows;
    clip: Rows;
}

stereo_is_active :: inline () -> bool {
    return (frame.modes & .BOTH_EYES) != 0;
}

seen_by_eyes :: () -> *[2] Eye_View {
    return *frame.seen[ifx frame.output_id then 1 else 0];
}

Recording_Start :: struct {
    rectangles, triangles, meshes, instances, squares: s64;
    shader_vertices, shader_instances, batches: s64;
    window_has_depth: bool;
}

eye_view :: (offset: Matrix4, projection: Matrix4) -> Eye_View {
    eye := Eye_View.{offset = rows_of(offset), projection = rows_of(projection)};
    right, up, depth, w :: 0, 1, 2, 3;
    whole := product(eye.projection, eye.offset);
    for 0..3 {
        sign := ifx it == depth then -1.0 else 1.0;
        eye.clip[right][it] = sign * whole[right][it];
        eye.clip[up][it] = -sign * whole[up][it];
        eye.clip[depth][it] = sign * (whole[depth][it] + whole[w][it]) / 2;
        eye.clip[w][it] = sign * whole[w][it];
    }
    return eye;
}

looks_straight_ahead :: (eye: Eye_View) -> bool {
    using eye;
    return clip[2][0] == 0 && clip[2][1] == 0 && clip[3][0] == 0 && clip[3][1] == 0;
}

as_seen_by_both :: (view: View_3D) -> View_3D {
    recorded := view;
    recorded.orthographic = true;
    recorded.scale_x, recorded.scale_y, recorded.near, recorded.scale_z = 1, 1, 0, 1;
    return recorded;
}

start_recording :: () {
    if !stereo_is_active() return;
    close_batch();
    using frame;
    recorded = .{rectangles.count, triangles.count, meshes.count, instances.count, squares.count,
                 shaders.vertices.count, shaders.instances.count, batches.count, window_has_depth};
}

record_thin_line :: no_inline (from: Vector2, to: Vector2, color: Color) {
    if shader_is_active() {
        append_shader_line(from, to, color);
        return;
    }
    line: backend.Rectangle;
    for * line it.* = .{position = clip_position(ifx it_index then to else from), color = color_bytes(color)};
    array_add(*frame.rectangles, line);
    if frame.batches.count && continues_lines(*frame.batches[frame.batches.count - 1]) {
        frame.batches[frame.batches.count - 1].count += 1;
        return;
    }
    array_add(*frame.batches, .{output_id = frame.output_id, count = 1, clip = frame.clip, blend = frame.blend, effect = frame.effect, lines = true, closed = true});
}

#scope_file

#import "Basic";

continues_lines :: (last: *backend.Batch) -> bool {
    return last.lines && !last.depth && !last.shader_setup && last.output_id == frame.output_id &&
           backend.same_clip(last.clip, frame.clip) && backend.same_blend(last.blend, frame.blend) && same_effect(*last.effect, *frame.effect);
}

Math :: #import "Math";
Vector2 :: Math.Vector2;
Matrix4 :: Math.Matrix4;
