#module_parameters(Color: Type, Texture2D: Type, FrameStats: Type);

D3D12 :: #run use_d3d12();
#if D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}

#load "rows.jai";
#load "eyes.jai";
#load "shader_drawing.jai";

Source_Region :: struct {
    left, top, right, bottom: float32;
}

Drawing_Modes :: enum_flags u8 {
    OWN_SHADER;
    BOTH_EYES;
    TURNED_EYES;
}

Drawing_State :: struct {
    output_id: u64;
    width, height: float32;
    four_samples: bool;
    modes: Drawing_Modes;
    camera: Camera_Placement;
    clip: backend.Clip;
    clip_edges: Source_Region;
    blending: bool;
    blend: backend.Blend;
    effect: backend.Effect;
    view: View_3D;
    shader: Active_Shader;
}

Shapes_Texture :: struct {
    texture: Texture2D;
    x, y, width, height: float32;
    plain: bool;
}

Clip_Planes :: struct {
    near: float64 = 0.05;
    far: float64 = 4000;
}

Chosen_Blend :: struct {
    chosen: bool;
    blend: backend.Blend;
}

Camera_Placement :: struct {
    active: bool;
    zoom: float64;
    x_axis, y_axis, offset: [2] float64;
}

Frame_Stage :: enum {
    PREPARING;
    DRAWING;
    OWNED;
}

Frame :: struct {
    active: u64;
    stage: Frame_Stage;
    using drawing: Drawing_State;
    window_drawing: Drawing_State;
    background: Color;
    rectangles: [..] backend.Rectangle;
    triangles: [..] backend.Triangle;
    meshes: [..] backend.Mesh_Draw;
    instances: [..] backend.Mesh_Data;
    squares: [..] backend.Square;
    shaders: backend.Shader_Draws;
    prepared: Prepared_Shader;
    batches: [..] backend.Batch;
    batch_limit: u32;
    window_has_depth: bool;
    waits_for_swap, already_shown: bool;
    draws_edges: bool;
    rectangle_calls, early_draws: s64;
    last_stats: FrameStats;
    custom_blend, separate_blend: Chosen_Blend;
    shapes: Shapes_Texture;
    clip_planes: Clip_Planes;
    reported_error: string;
    recorded: Recording_Start;
    seen: [2] [2] Eye_View;
}

frame: Frame;

fill_missing_texture: #type (texture_id: u64) -> filled: bool;

texture_size :: inline (id: u64) -> s32, s32, bool, backend.Sampling, opaque: bool {
    width, height, ready, sampling, opaque := backend.texture_size(id);
    if !width && id && fill_missing_texture return size_of_missing_texture(id);
    return width, height, ready, sampling, opaque;
}

size_of_missing_texture :: no_inline (id: u64) -> s32, s32, bool, backend.Sampling, opaque: bool {
    if !fill_missing_texture(id) return 0, 0, false, .{}, false;
    return backend.texture_size(id);
}

Direction :: struct {
    x, y, z: float64;
}

View_3D :: struct {
    active: bool;
    orthographic: bool;
    width, height: float64;
    position: Vector3;
    right, up, forward: Direction;
    scale_x, scale_y, near, scale_z: float64;
}

release_frame_storage :: () {
    if frame.active finish_frame(0);
    array_free(frame.rectangles);
    array_free(frame.triangles);
    array_free(frame.meshes);
    array_free(frame.instances);
    array_free(frame.squares);
    array_free(frame.shaders.vertices);
    array_free(frame.shaders.instances);
    array_free(frame.shaders.setups);
    array_free(frame.shaders.values);
    array_free(frame.shaders.textures);
    array_free(frame.batches);
    free(frame.reported_error.data, context.default_allocator);
    frame = .{};
}

report_frame :: (error: string, presented: bool) {
    if error == frame.reported_error || (!error && !presented) return;
    free(frame.reported_error.data, context.default_allocator);
    frame.reported_error = "";
    if !error return;
    frame.reported_error = copy_string(error,, context.default_allocator);
    logging.report_error("%", error);
}

finish_frame :: (native_draws: s64) {
    frame.active = 0;
    frame.drawing = .{};
    frame.window_drawing = .{};
    frame.last_stats = .{rectangle_calls = frame.rectangle_calls, native_draws = native_draws};
    backend.discard_draws();
    _, _, has_contents := backend.texture_size(frame.shapes.texture.id);
    if !has_contents frame.shapes = .{};
}

frame_accepts_draws :: () -> bool {
    return frame.active && (frame.stage != .PREPARING || frame.output_id);
}

Drawing_Mark :: struct {
    meshes, batches, setups, values, textures: s64;
    window_has_depth: bool;
}

mark_drawings :: () -> Drawing_Mark {
    using frame.shaders;
    return .{frame.meshes.count, frame.batches.count, setups.count, values.count, textures.count, frame.window_has_depth};
}

drop_drawings_after :: (mark: Drawing_Mark) {
    frame.meshes.count, frame.batches.count, frame.window_has_depth = mark.meshes, mark.batches, mark.window_has_depth;
    using frame.shaders;
    setups.count, values.count, textures.count = mark.setups, mark.values, mark.textures;
}

finite_point :: (point: Vector2) -> bool {
    return Math.is_finite(point.x) && Math.is_finite(point.y);
}

to_screen :: (point: Vector2) -> Vector2 {
    if !frame.camera.active return point;
    return to_screen(point.x, point.y);
}

to_screen :: inline (x: float64, y: float64) -> Vector2 {
    using frame.camera;
    if !active return .{cast(float32) x, cast(float32) y};
    return .{cast(float32) (x * x_axis[0] + y * y_axis[0] + offset[0]),
             cast(float32) (x * x_axis[1] + y * y_axis[1] + offset[1])};
}

to_screen_direction :: (x: float64, y: float64) -> x: float64, y: float64 {
    using frame.camera;
    if !active return x, y;
    return x * x_axis[0] + y * y_axis[0], x * x_axis[1] + y * y_axis[1];
}

to_screen_exactly :: (x: float64, y: float64) -> x: float64, y: float64 {
    right, down := to_screen_direction(x, y);
    if !frame.camera.active return right, down;
    return right + frame.camera.offset[0], down + frame.camera.offset[1];
}

to_screen_length :: (length: float32) -> float32 {
    if !frame.camera.active return length;
    return cast(float32) (length * Math.abs(frame.camera.zoom));
}

Placed_Rectangle :: struct {
    x, y, width, height: float32;
    origin: Vector2;
    rotation: float32;
}

finite_placement :: inline (placed: Placed_Rectangle) -> bool {
    return finite_point(.{placed.x, placed.y}) && finite_point(.{placed.width, placed.height}) &&
        finite_point(placed.origin) && Math.is_finite(placed.rotation);
}

unrotated :: inline (placed: Placed_Rectangle) -> bool {
    return !placed.rotation && !placed.origin.x && !placed.origin.y;
}

opposite_corners :: inline (placed: Placed_Rectangle) -> Vector2, Vector2 {
    left, top: float64 = placed.x, placed.y;
    return to_screen(left, top), to_screen(left + placed.width, top + placed.height);
}

outside_frame :: (corners: [4] Vector2) -> bool {
    if frame.modes return false;
    minimum := corners[0];
    maximum := corners[0];
    for corner: corners {
        minimum.x = min(minimum.x, corner.x);
        minimum.y = min(minimum.y, corner.y);
        maximum.x = max(maximum.x, corner.x);
        maximum.y = max(maximum.y, corner.y);
    }
    return maximum.x <= 0 || maximum.y <= 0 || minimum.x >= frame.width || minimum.y >= frame.height;
}

place_corners :: inline (placed: Placed_Rectangle) -> [4] Vector2 {
    cosine, sine := turn(placed.rotation);
    left, top: float64 = -placed.origin.x, -placed.origin.y;
    right, bottom := left + placed.width, top + placed.height;
    corner :: (across: float64, down: float64) -> Vector2 #expand {
        return place_point(placed, cosine, sine, across, down);
    }
    return .[corner(left, top), corner(right, top), corner(right, bottom), corner(left, bottom)];
}

place_point :: inline (placed: Placed_Rectangle, cosine: float64, sine: float64, across: float64, down: float64) -> Vector2 {
    return to_screen(placed.x + across * cosine - down * sine, placed.y + across * sine + down * cosine);
}

clip_position :: (point: Vector2) -> [2] float32 {
    return .[point.x / frame.width * 2 - 1, point.y / frame.height * 2 - 1];
}

append_rectangle :: (corners: [4] Vector2, vertex: backend.Vertex, texture_id: u64 = 0) {
    if corners[0].y != corners[1].y || corners[0].x != corners[3].x || stereo_is_active() {
        append_corners(corners, .[vertex, vertex, vertex, vertex], texture_id);
        return;
    }
    append_clipped_box(corners[0], corners[2], vertex, texture_id);
}

append_clipped_box :: inline (first: Vector2, last: Vector2, vertex: backend.Vertex, texture_id: u64 = 0) {
    left := max(min(first.x, last.x), 0.0);
    top := max(min(first.y, last.y), 0.0);
    right := min(max(first.x, last.x), frame.width);
    bottom := min(max(first.y, last.y), frame.height);
    if right > left && bottom > top append_box(left, top, right, bottom, vertex, texture_id);
}

append_corners :: (corners: [4] Vector2, vertices: [4] backend.Vertex, texture_id: u64 = 0, outside := false) {
    if !outside_frame(corners) append_placed(corners, vertices, texture_id, outside);
}

append_placed :: (corners: [4] Vector2, vertices: [4] backend.Vertex, texture_id: u64, outside: bool) {
    placed := vertices;
    for *vertex, index: placed {
        vertex.position = clip_position(corners[index]);
        if !Math.is_finite(vertex.position[0]) || !Math.is_finite(vertex.position[1]) return;
    }
    append_quad(texture_id, placed, outside);
}

TOWARDS_NEXT_PIXEL :: 1.0 / 64;

append_thin_line :: (from: Vector2, to: Vector2, color: Color) {
    if stereo_is_active() {
        record_thin_line(from, to, color);
        return;
    }
    start := float64.[from.x, from.y];
    end := float64.[to.x, to.y];
    major := ifx Math.abs(end[1] - start[1]) > Math.abs(end[0] - start[0]) then 1 else 0;
    minor := 1 - major;
    if start[major] > end[major] start, end = end, start;
    length := end[major] - start[major];
    first, last := start[major], end[major];
    if !frame.shader.moves_vertices {
        first = max(first, 0.0);
        last = min(last, cast(float64) (ifx major == 0 then frame.width else frame.height));
    }
    if !(length > 0) || !(first < last) return;

    slope := (end[minor] - start[minor]) / length;
    half := half_thin_line(slope);
    corners: [4] Vector2;
    for along, index: float64.[first, last, last, first] {
        point: [2] float64;
        point[major] = along;
        point[minor] = start[minor] + (along - start[major]) * slope + TOWARDS_NEXT_PIXEL + (ifx index < 2 then -half else half);
        corners[index] = .{cast(float32) point[0], cast(float32) point[1]};
    }
    vertex := backend.Vertex.{color = color_bytes(color)};
    append_corners(corners, .[vertex, vertex, vertex, vertex]);
}

half_thin_line :: (slope: float64) -> float64 {
    return ifx frame.four_samples then 0.5 * Math.sqrt(1 + slope * slope) else 0.5;
}

is_target_depth :: (texture_id: u64) -> bool {
    return texture_id > 1 && backend.is_render_target(texture_id - 1);
}

prepare_depth :: inline (texture_id: u64) -> error: string {
    if !is_target_depth(texture_id) return "";
    return backend.prepare_depth(texture_id - 1);
}

is_cubemap :: (texture_id: u64) -> bool {
    return backend.is_cubemap(texture_id);
}

not_a_flat_texture :: (texture_id: u64, otherwise: string) -> error: string {
    return ifx is_cubemap(texture_id) then "This texture is a cubemap. Only a samplerCube in a shader can show it. Provide a flat texture here." else otherwise;
}

is_drawn_into :: (texture_id: u64) -> bool {
    return frame.output_id && (texture_id == frame.output_id || texture_id == renderer_types.depth_id(frame.output_id));
}

DRAWN_INTO_ITSELF :: "A render texture cannot be drawn into itself. Call end_texture_mode() first.";

texel_bounds :: (texture_id: u64, source: Source_Region) -> [4] float32, outside: bool, error: string {
    if !finite_region(source) return .[0, 0, 0, 0], false, "The source rectangle of a texture must be finite.";
    error := prepare_depth(texture_id);
    if error return .[0, 0, 0, 0], false, error;
    width, height, ready := texture_size(texture_id);
    if width == 0 return .[0, 0, 0, 0], false, not_a_flat_texture(texture_id, "Load a texture before drawing it. This one is empty or already unloaded.");
    if !ready return .[0, 0, 0, 0], false, "This render texture has no contents. Draw into it after begin_texture_mode() first.";
    if !source.left && !source.top && source.right == width && source.bottom == height {
        return .[0, 0, source.right - 1, source.bottom - 1], false, "";
    }
    left, top := min(source.left, source.right), min(source.top, source.bottom);
    right, bottom := max(source.left, source.right), max(source.top, source.bottom);
    if left < 0 || top < 0 || right > width || bottom > height {
        first_x, first_y := outside_texel(Math.floor(left)), outside_texel(Math.floor(top));
        last_x, last_y := outside_texel(Math.ceil(right) - 1), outside_texel(Math.ceil(bottom) - 1);
        return .[first_x, first_y, max(last_x, first_x), max(last_y, first_y)], true, "";
    }
    return .[first_texel(left, width), first_texel(top, height), last_texel(right), last_texel(bottom)], false, "";
}

shapes_region :: (shapes: Shapes_Texture) -> Source_Region {
    return .{shapes.x, shapes.y, shapes.x + shapes.width, shapes.y + shapes.height};
}

has_shapes_texture :: () -> bool {
    id := frame.shapes.texture.id;
    return id && texture_size(id) != 0;
}

shapes_are_textured :: () -> bool {
    return has_shapes_texture() || (frame.modes && !frame.shapes.plain);
}

places_change_later :: inline () -> bool {
    return frame.shader.moves_vertices || stereo_is_active();
}

without_shapes_texture :: () #expand {
    shapes := frame.shapes;
    frame.shapes = .{plain = true};
    `defer frame.shapes = shapes;
}

WHOLE_PICTURE :: Vector2.[.{0, 0}, .{0, 1}, .{1, 1}, .{1, 0}];

append_shape :: (corners: [4] Vector2, vertices: [4] backend.Vertex, picture := WHOLE_PICTURE) {
    id := frame.shapes.texture.id;
    region := shapes_region(frame.shapes);
    bounds: [4] float32;
    outside: bool;
    error := "plain";
    if id bounds, outside, error = texel_bounds(id, region);
    if error {
        if shader_is_active() append_shader_shape(corners, vertices, picture);
        else append_corners(corners, vertices);
        return;
    }
    if outside_frame(corners) return;
    textured := vertices;
    for *vertex, index: textured {
        vertex.bounds = bounds;
        vertex.texel = .[region.left + (region.right - region.left) * picture[index].x,
                         region.top + (region.bottom - region.top) * picture[index].y];
    }
    append_placed(corners, textured, backend.queue_texture(id), outside);
}

append_shader_shape :: no_inline (corners: [4] Vector2, vertices: [4] backend.Vertex, picture: [4] Vector2) {
    pictured := vertices;
    for * pictured it.texel = .[picture[it_index].x, picture[it_index].y];
    append_corners(corners, pictured);
}

append_texture :: (texture: Texture2D, source: Source_Region, placed: Placed_Rectangle, tint: Color) -> bool, string {
    if !finite_placement(placed) return false, "The position, size, origin and rotation of a texture must be finite.";
    corners: [4] Vector2 = ---;
    if unrotated(placed) {
        first, last := opposite_corners(placed);
        if frame.camera.x_axis[1] {
            left, top: float64 = placed.x, placed.y;
            corners = .[first, to_screen(left + placed.width, top), last, to_screen(left, top + placed.height)];
        } else corners = .[first, .{last.x, first.y}, last, .{first.x, last.y}];
    } else corners = place_corners(placed);
    return append_texture(texture, source, corners, tint);
}

append_texture :: (texture: Texture2D, source: Source_Region, corners: [4] Vector2, tint: Color) -> bool, string {
    if is_drawn_into(texture.id) return false, DRAWN_INTO_ITSELF;
    bounds, outside, error := texel_bounds(texture.id, source);
    if error return false, error;
    for corners if !finite_point(it) return false, "The corners of a drawn texture must be finite.";
    append_sprite(texture.id, source, bounds, outside, corners, tint);
    return true, "";
}

append_sprite :: (texture_id: u64, source: Source_Region, bounds: [4] float32, outside: bool, corners: [4] Vector2, tint: Color) {
    if outside_frame(corners) return;
    vertex := backend.Vertex.{color = color_bytes(tint), bounds = bounds};
    vertices := backend.Vertex.[vertex, vertex, vertex, vertex];
    vertices[0].texel = .[source.left, source.top];
    vertices[1].texel = .[source.right, source.top];
    vertices[2].texel = .[source.right, source.bottom];
    vertices[3].texel = .[source.left, source.bottom];
    append_placed(corners, vertices, backend.queue_texture(texture_id), outside);
}

Patch_Axis :: struct {
    source, placed: [4] float32;
}

append_patches :: (texture: Texture2D, columns: Patch_Axis, rows: Patch_Axis, placed: Placed_Rectangle, tint: Color) -> bool, string {
    if !finite_placement(placed) return false, "The position, size, origin and rotation of a texture must be finite.";
    if is_drawn_into(texture.id) return false, DRAWN_INTO_ITSELF;
    whole := Source_Region.{columns.source[0], rows.source[0], columns.source[3], rows.source[3]};
    for columns.source whole.left, whole.right = min(whole.left, it), max(whole.right, it);
    for rows.source whole.top, whole.bottom = min(whole.top, it), max(whole.bottom, it);
    bounds, outside, error := texel_bounds(texture.id, whole);
    if error return false, error;

    points: [4] [4] Vector2;
    cosine, sine := turn(placed.rotation);
    for * line, row: points for * point, column: line.* {
        point.* = place_point(placed, cosine, sine, cast(float64) columns.placed[column] - placed.origin.x,
                              cast(float64) rows.placed[row] - placed.origin.y);
        if !finite_point(point.*) return false, "The corners of a drawn texture must be finite.";
    }
    sharp := backend.texture_sampling(texture.id).filter == .POINT;
    for row: 0..2 for column: 0..2 {
        if columns.placed[column] == columns.placed[column + 1] || rows.placed[row] == rows.placed[row + 1] continue;
        region := Source_Region.{columns.source[column], rows.source[row], columns.source[column + 1], rows.source[row + 1]};
        if sharp bounds = texel_bounds(texture.id, region);
        append_sprite(texture.id, region, bounds, outside,
                      .[points[row][column], points[row][column + 1], points[row + 1][column + 1], points[row + 1][column]], tint);
    }
    return true, "";
}

append_box :: inline (left: float32, top: float32, right: float32, bottom: float32, vertex: backend.Vertex,
               texture_id: u64 = 0) {
    corners := backend.Vertex.[vertex, vertex, vertex, vertex];
    corners[0].position = clip_position(.{left, top});
    corners[1].position = clip_position(.{right, top});
    corners[2].position = clip_position(.{right, bottom});
    corners[3].position = clip_position(.{left, bottom});
    append_quad(texture_id, corners);
}

append_quad :: (texture_id: u64, corners: [4] backend.Vertex, outside := false) {
    if shader_is_active() {
        append_shader_quad(texture_id, corners);
        return;
    }
    rectangles := *frame.rectangles;
    if rectangles.count >= rectangles.allocated array_reserve(rectangles, max(8, 2 * rectangles.count));
    rectangle := rectangles.data + rectangles.count;
    rectangle.*[0] = corners[0];
    rectangle.*[1] = corners[1];
    rectangle.*[2] = corners[2];
    rectangle.*[3] = corners[0];
    rectangle.*[4] = corners[2];
    rectangle.*[5] = corners[3];
    rectangles.count += 1;

    if frame.batches.count {
        last := *frame.batches[frame.batches.count - 1];
        if !last.depth && !last.closed && !last.shader_setup && last.count && last.count < frame.batch_limit && last.output_id == frame.output_id &&
           last.texture_id == texture_id && backend.same_clip(last.clip, frame.clip) &&
           backend.same_blend(last.blend, frame.blend) && same_effect(*last.effect, *frame.effect) {
            last.count += 1;
            last.sampling.outside |= outside;
            return;
        }
    }
    sampling := backend.texture_sampling(texture_id, queued = true);
    sampling.outside = outside;
    array_add(*frame.batches, backend.Batch.{output_id = frame.output_id, texture_id = texture_id, sampling = sampling,
                                             count = 1, clip = frame.clip, blend = frame.blend, effect = frame.effect});
}

close_batch :: () {
    if frame.batches.count frame.batches[frame.batches.count - 1].closed = true;
}

append_clear :: (color: [4] u8) {
    backend.queue_texture(frame.output_id);
    clear := backend.Batch.{output_id = frame.output_id, clear = color, clip = frame.clip};
    if frame.batches.count && !clear.clip.active {
        last := *frame.batches[frame.batches.count - 1];
        if last.output_id == clear.output_id && !last.count && !last.clip.active {
            last.* = clear;
            return;
        }
    }
    array_add(*frame.batches, clear);
}

clear_window_depth :: () {
    if !frame.window_has_depth return;
    if frame.clip.active array_add(*frame.batches, backend.Batch.{depth = true, clip = frame.clip});
    else frame.window_has_depth = false;
}

color_bytes :: (color: Color) -> [4] u8 {
    return .[color.r, color.g, color.b, color.a];
}

same_effect :: inline (a: *backend.Effect, b: *backend.Effect) -> bool {
    if !a.active return !b.active;
    return b.active && memcmp(*a.parameters, *b.parameters, size_of(a.parameters)) == 0;
}

#scope_file

#import "Basic";
#import "mrknlib/angles";
renderer_types :: #import "mrknlib/renderer_types";
logging :: #import "mrknlib/logging";

Math :: #import "Math";
Vector2 :: Math.Vector2;
Vector3 :: Math.Vector3;

FARTHEST_TEXEL :: 1073741824.0;

finite_region :: (region: Source_Region) -> bool {
    return finite_point(.{region.left, region.top}) && finite_point(.{region.right, region.bottom});
}

first_texel :: (edge: float32, size: s32) -> float32 {
    return min(Math.floor(edge), cast(float32) (size - 1));
}

outside_texel :: (texel: float32) -> float32 {
    return clamp(texel, -FARTHEST_TEXEL, FARTHEST_TEXEL);
}

last_texel :: (edge: float32) -> float32 {
    return max(Math.ceil(edge) - 1, 0.0);
}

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
