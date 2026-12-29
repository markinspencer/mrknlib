#scope_module

show_to_both_eyes :: () {
    if !frame.eyes.active return;
    recorded := take_recorded_drawings();
    defer free_drawings(recorded);
    drawing := frame.drawing;
    width, height := pixels_of_output();
    frame.eyes = .{};
    frame.shader = .{};
    frame.width, frame.height = max(Math.floor(cast(float32) width / 2), 1), cast(float32) height;
    frame.view.width, frame.view.height = frame.width, frame.height;
    recorded_size := Vector2.{drawing.width, drawing.height};
    show_to_eye(recorded, recorded_size, *drawing.eyes.seen[0], .LEFT);
    show_to_eye(recorded, recorded_size, *drawing.eyes.seen[1], .RIGHT);
    frame.drawing = drawing;
    start_recording();
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

Recorded_Drawings :: struct {
    rectangles: [] backend.Rectangle;
    triangles: [] backend.Triangle;
    meshes: [] backend.Mesh_Draw;
    instances: [] backend.Mesh_Data;
    squares: [] backend.Square;
    shader_vertices: [] backend.Shader_Vertex;
    shader_instances: [] backend.Shader_Instance;
    batches: [] backend.Batch;
}

take_recorded_drawings :: () -> Recorded_Drawings {
    take :: (items: *[..] $Item, first: s64) -> [] Item {
        taken := NewArray(items.count - first, Item, initialize = false, allocator = context.default_allocator);
        if taken.count memcpy(taken.data, items.data + first, taken.count * size_of(Item));
        items.count = first;
        return taken;
    }
    using frame;
    window_has_depth = recorded.window_has_depth;
    return .{
        take(*rectangles, recorded.rectangles), take(*triangles, recorded.triangles),
        take(*meshes, recorded.meshes), take(*instances, recorded.instances), take(*squares, recorded.squares),
        take(*shaders.vertices, recorded.shader_vertices), take(*shaders.instances, recorded.shader_instances),
        take(*batches, recorded.batches)
    };
}

free_drawings :: (drawings: Recorded_Drawings) {
    lists := (*void).[drawings.rectangles.data, drawings.triangles.data, drawings.meshes.data, drawings.instances.data,
                      drawings.squares.data, drawings.shader_vertices.data, drawings.shader_instances.data, drawings.batches.data];
    for lists free(it, context.default_allocator);
}

show_to_eye :: (recorded: Recorded_Drawings, recorded_size: Vector2, seen: *Eye_View, eye: backend.Eye) {
    draws_edges := frame.draws_edges;
    defer frame.draws_edges = draws_edges;
    close_batch();
    first := frame.batches.count;
    flat := flat_view(seen, recorded_size);
    rest := recorded;
    for * batch: recorded.batches {
        frame.clip, frame.blend, frame.effect, frame.draws_edges = batch.clip, batch.blend, batch.effect, batch.edges;
        if batch.shader_setup show_shaded(batch, *rest, eye);
        else if batch.mesh    show_mesh(batch, *rest, seen);
        else if batch.depth   show_triangles(batch, *rest, seen);
        else if flat.visible  show_rectangles(batch, *rest, flat);
        else                  next(*rest.rectangles, batch);
    }
    for first..frame.batches.count - 1 frame.batches[it].eye = eye;
}

next :: (rest: *[] $Item, batch: *backend.Batch) -> [] Item {
    items := array_view(rest.*, 0, count_of(batch, Item));
    rest.data += items.count;
    rest.count -= items.count;
    return items;
}

show_shaded :: (batch: *backend.Batch, rest: *Recorded_Drawings, eye: backend.Eye) {
    array_add(*frame.shaders.vertices, ..next(*rest.shader_vertices, batch));
    array_add(*frame.shaders.instances, ..next(*rest.shader_instances, batch));
    array_add(*frame.meshes, ..next(*rest.meshes, batch));
    shown := batch.*;
    if eye == .RIGHT shown.shader_setup += 1;
    if shown.depth append_3d(shown);
    else array_add(*frame.batches, shown);
}

show_mesh :: (batch: *backend.Batch, rest: *Recorded_Drawings, seen: *Eye_View) {
    mesh := next(*rest.meshes, batch)[0];
    if !batch.instanced place_mesh(*mesh.data, seen);
    array_add(*frame.meshes, mesh);
    first_copy := frame.instances.count;
    array_add(*frame.instances, ..next(*rest.instances, batch));
    for first_copy..frame.instances.count - 1 place_mesh(*frame.instances[it], seen);
    array_add(*frame.squares, ..next(*rest.squares, batch));
    append_3d(batch.*);
}

place_mesh :: (mesh: *backend.Mesh_Data, seen: *Eye_View) {
    finite := true;
    for * column: mesh.clip {
        column.* = to_clip(seen, column.*);
        finite &= are_finite(column.*);
    }
    if !finite memset(*mesh.clip, 0, size_of(type_of(mesh.clip)));
}

show_triangles :: (batch: *backend.Batch, rest: *Recorded_Drawings, seen: *Eye_View) {
    first := frame.triangles.count;
    for recorded: next(*rest.triangles, batch) {
        triangle := recorded;
        finite := true;
        for * corner: triangle {
            corner.position = to_clip(seen, corner.position);
            finite &= are_finite(corner.position);
        }
        if !finite continue;
        if batch.lines append_line(triangle[0].position, triangle[1].position, color_of(triangle[0].color));
        else array_add(*frame.triangles, triangle);
    }
    queue_triangles(frame.triangles.count - first);
}

to_clip :: inline (seen: *Eye_View, point: [4] float32) -> [4] float32 {
    placed: [4] float32 = ---;
    for row, y: seen.clip placed[y] = xx (row[0] * point[0] + row[1] * point[1] + row[2] * point[2] + row[3] * point[3]);
    return placed;
}

show_rectangles :: (batch: *backend.Batch, rest: *Recorded_Drawings, flat: Flat_View) {
    first := frame.rectangles.count;
    for recorded: next(*rest.rectangles, batch) {
        rectangle := recorded;
        finite := true;
        for * corner: rectangle {
            corner.position = on_screen(flat, corner.position);
            finite &= are_finite(corner.position);
        }
        if !finite continue;
        if batch.lines append_flat_line(rectangle[0].position, rectangle[1].position, color_of(rectangle[0].color));
        else array_add(*frame.rectangles, rectangle);
    }
    shown := batch.*;
    shown.count = xx (frame.rectangles.count - first);
    shown.lines = false;
    if shown.count array_add(*frame.batches, shown);
}

append_flat_line :: (start: [2] float32, end: [2] float32, color: Color) {
    first := frame.triangles.count;
    append_line(.[start[0], start[1], 0, 1], .[end[0], end[1], 0, 1], color);
    halves := array_view(frame.triangles, first, frame.triangles.count - first);
    frame.triangles.count = first;
    for piece: 0..halves.count / 2 - 1 {
        rectangle: backend.Rectangle;
        for * corner, index: rectangle {
            drawn := halves[2 * piece + index / 3][index % 3];
            corner.* = .{position = .[drawn.position[0], drawn.position[1]], color = drawn.color};
        }
        array_add(*frame.rectangles, rectangle);
    }
}

Flat_View :: struct {
    visible: bool;
    across, down: [3] float64;
}

flat_view :: (seen: *Eye_View, size: Vector2) -> Flat_View {
    at_distance_one :: (row: Row, w: float64) -> [3] float64 #expand {
        x, y := row[0] * size.x / 2, row[1] * size.y / 2;
        return .[x / w, y / w, (x + y + row[2] + row[3]) / w];
    }
    using seen;
    depth, w := clip[2][2] + clip[2][3], clip[3][2] + clip[3][3];
    if !(w > 0 && depth >= 0 && depth <= w) return .{};
    return .{true, at_distance_one(clip[0], w), at_distance_one(clip[1], w)};
}

on_screen :: inline (flat: Flat_View, recorded: [2] float32) -> [2] float32 {
    place :: (by: [3] float64) -> float32 #expand { return xx (by[0] * recorded[0] + by[1] * recorded[1] + by[2]); }
    return .[place(flat.across), place(flat.down)];
}

color_of :: (bytes: [4] u8) -> Color {
    return .{bytes[0], bytes[1], bytes[2], bytes[3]};
}

are_finite :: inline (numbers: [$N] float32) -> bool {
    for numbers if !Math.is_finite(it) return false;
    return true;
}
