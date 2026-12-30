begin_mode_3d :: (camera: Camera3D) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_mode_3d().";
    if frame.view.active return false, "Call end_mode_3d() before starting another 3D view.";
    if frame.camera.active return false, "Call end_mode_2d() before begin_mode_3d().";
    if frame.effect.active return false, "Call end_effect() before begin_mode_3d().";
    width, height := pixels_of_output();
    view, error := view_through(camera, width, height);
    if !error && frame.output_id error = prepare_depth(renderer_types.depth_id(frame.output_id));
    if error return false, error;
    frame.view = ifx stereo_is_active() then as_seen_by_both(view) else view;
    projected_basis_count = 0;
    return true, "";
}

draw_line_3d :: (start: Vector3, end: Vector3, color: Color) -> bool, string {
    error := draw_3d_error("draw_line_3d");
    if !error error = append_lines_3d(Vector3.[start, end], color);
    return !error, error;
}

draw_triangle_3d :: (v1: Vector3, v2: Vector3, v3: Vector3, color: Color) -> bool, string {
    error := draw_3d_error("draw_triangle_3d");
    if !error error = append_triangles_3d(Vector3.[v1, v2, v3], color);
    return !error, error;
}

draw_mesh :: inline (mesh: Mesh, material: Material, transform: Matrix) -> bool, string {
    look: Mesh_Look;
    error := prepare_look(*look, mesh, material, "draw_mesh");
    if error return false, error;
    if !look.index_count return true, "";
    if material.shader.id {
        error = append_shaded_mesh(mesh.id, look, material, transform);
        return !error, error;
    }
    data: backend.Mesh_Data;
    data.tint = look.color;
    columns := columns_of(transform);
    key := Basis_Key.{bounds = look.bounds};
    for * key.axes it.* = columns[it_index];
    basis := projected_basis(*key);
    for basis.clip data.clip[it_index] = it;
    point := columns[3];
    data.clip[3] = project(*frame.view, .{point.x, point.y, point.z}, point.w);
    safe := basis.small_extent;
    for data.clip[3] safe &= Math.abs(it) < SMALL_CLIP_TERM;
    if !safe {
        _, error = clip_bounds(*data, look.bounds);
        if error return false, error;
    }
    append_mesh(mesh.id, look, data);
    return true, "";
}

draw_mesh_instanced :: (mesh: Mesh, material: Material, transforms: [] Matrix, tints: [] Color = .[], cull := false) -> bool, string {
    look: Mesh_Look;
    error := prepare_look(*look, mesh, material, "draw_mesh_instanced");
    if error return false, error;
    if tints.count && tints.count != transforms.count return false, "Provide one tint for each transform, or none.";
    if transforms.count < 0 || (transforms.count && !transforms.data) || (tints.count && !tints.data) return false, "Provide valid transforms and tints.";
    if !transforms.count || !look.index_count return true, "";
    if material.shader.id {
        error = append_shaded_copies(mesh.id, look, material, transforms, tints);
        return !error, error;
    }

    next:, error = reserve_copies(*frame.instances, transforms.count);
    if error return false, error;
    count: s64;
    for * transform: transforms {
        draw := next + count;
        tint := ifx tints.count then tints[it_index] else WHITE;
        maximum:, error = project_mesh(draw, look, columns_of(transform.*), tint);
        if error return false, error;
        if cull && !stereo_is_active() && outside_view(draw.clip[3], maximum) continue;
        if tint.a != 255 look.opaque = false;
        count += 1;
    }
    if !count return true, "";
    frame.instances.count += count;
    append_mesh(mesh.id, look, copies = xx count);
    return true, "";
}

end_mode_3d :: () -> bool, string {
    if !frame.view.active return false, "Call begin_mode_3d() before end_mode_3d().";
    frame.view = .{};
    return true, "";
}

#scope_module

draw_3d_error :: ($call: string) -> string {
    error := view_error(call);
    return ifx error then error else shader_error();
}

view_error :: ($call: string) -> string {
    NO_VIEW :: #run tprint("Call begin_mode_3d() before %().", call);
    return ifx frame.view.active then "" else NO_VIEW;
}

append_triangles_3d :: (corners: [] Vector3, color: Color) -> error: string {
    if shader_is_active() {
        if !are_in_range(corners) return OUT_OF_RANGE;
        append_shader_triangles(corners, color);
        return "";
    }
    first := frame.triangles.count;
    for 0..corners.count / 3 - 1 {
        points: [3] [4] float32;
        for * point, corner: points {
            point.* = project(*frame.view, corners[3 * it + corner]);
            if is_finite(point.*) continue;
            frame.triangles.count = first;
            return OUT_OF_RANGE;
        }
        append_triangle(points, color);
    }
    queue_triangles(frame.triangles.count - first);
    return "";
}

append_shaded_picture_3d :: (texture: Texture2D, corners: [4] Vector3, texcoords: [4] [2] float32, color: Color) -> error: string {
    look: Mesh_Look;
    error := show_texture(*look, texture.id);
    if error return error;
    if !are_in_range(corners) return OUT_OF_RANGE;
    append_shader_picture(backend.queue_texture(texture.id), corners, texcoords, color);
    return "";
}

shows_outside :: (texcoord: float32) -> bool {
    return texcoord < 0 || texcoord >= 1;
}

append_picture_3d :: (square: Mesh, texture: Texture2D, corners: [4] Vector3, texcoords: [4] [2] float32, color: Color, transform: Matrix, $call: string) -> error: string {
    outside: bool;
    for texcoords for it outside |= shows_outside(it);
    maps := MaterialMap.[.{texture = texture, color = color}];
    look: Mesh_Look;
    error := prepare_look(*look, square, .{maps = maps}, call, outside);
    if error return error;
    data: backend.Mesh_Data;
    _, error = project_mesh(*data, look, columns_of(transform));
    if error return error;
    placed: backend.Square;
    for * placed it.* = .[corners[it_index].x, corners[it_index].y, corners[it_index].z, texcoords[it_index][0], texcoords[it_index][1]];
    append_inline(*frame.squares, placed);
    append_mesh(square.id, look, data);
    frame.batches[frame.batches.count - 1].square = true;
    return "";
}

append_lines_3d :: (points: [] Vector3, color: Color) -> error: string {
    if shader_is_active() {
        if !are_in_range(points) return OUT_OF_RANGE;
        append_shader_lines(points, color);
        return "";
    }
    first := frame.triangles.count;
    for 0..points.count / 2 - 1 {
        start := project(*frame.view, points[2 * it]);
        end := project(*frame.view, points[2 * it + 1]);
        if !is_finite(start) || !is_finite(end) {
            frame.triangles.count = first;
            return OUT_OF_RANGE;
        }
        if stereo_is_active() append_triangle(.[start, end, end], color);
        else append_line(start, end, color);
    }
    queue_triangles(frame.triangles.count - first, lines = stereo_is_active());
    return "";
}

append_line :: (start: [4] float32, end: [4] float32, color: Color) {
    size := float64.[frame.view.width, frame.view.height];
    first, last := visible_part(start, end, size);
    if first >= last return;
    ends: [2] [3] float64;
    for * ends {
        at :: (axis: int) -> float64 #expand {
            return start[axis] + (cast(float64) end[axis] - start[axis]) * (ifx it_index == 0 then first else last);
        }
        it.* = .[(at(0) / at(3) + 1) * size[0] / 2, (at(1) / at(3) + 1) * size[1] / 2, clamp(at(2) / at(3), 0.0, 1.0)];
    }
    along: [3] float64;
    for * along it.* = ends[1][it_index] - ends[0][it_index];
    major := ifx Math.abs(along[1]) - Math.abs(along[0]) > SUBPIXEL / 2 then 1 else 0;
    length := along[major];
    if length == 0 return;

    line := Pixel_Line.{ends[0], along, major};
    from, to := ends[0][major], ends[1][major];
    pixel := ifx length < 0 then -1.0 else 1.0;
    before_center := -SUBPIXEL * pixel;
    first_center, starts_past_it, in_row := passed_center(line, ends[0]);
    if starts_past_it && in_row from = first_center + before_center;
    last_center, ends_past_it := passed_center(line, ends[1]);
    if ends_past_it to = last_center + before_center;
    if (to - from) * pixel <= 0 return;

    depth := point_at(line, from)[2];
    if depth < 0 || depth > 1 {
        first_pixel := line;
        first_pixel.start[2] = clamp(point_at(line, first_center)[2], 0.0, 1.0);
        first_pixel.along[2] = 0;
        append_piece(first_pixel, from, from + pixel, color);
        from += pixel;
    }
    if (to - from) * pixel > 0 append_piece(line, from, to, color);
}

queue_triangles :: (count: s64, lines := false) {
    if !count return;
    if frame.batches.count && (frame.output_id || frame.window_has_depth) {
        last := *frame.batches[frame.batches.count - 1];
        if last.count && last.depth && !last.mesh && last.lines == lines && !last.closed && !last.shader_setup && last.output_id == frame.output_id &&
           backend.same_clip(last.clip, frame.clip) && backend.same_blend(last.blend, frame.blend) {
            last.count += xx count;
            return;
        }
    }
    append_3d(.{count = xx count, lines = lines});
}

append_3d :: inline (added: backend.Batch) {
    batch := added;
    first_in_window := !frame.output_id && !frame.window_has_depth;
    if first_in_window frame.window_has_depth = true;
    batch.output_id = frame.output_id;
    batch.depth = true;
    batch.clear_depth = first_in_window;
    batch.clip = frame.clip;
    batch.blend = frame.blend;
    batch.edges = frame.draws_edges;
    append_inline(*frame.batches, batch);
}

append_inline :: inline (items: *[..] $T, item: T) {
    if items.count == items.allocated array_reserve(items, max(8, 2 * items.count));
    items.data[items.count] = item;
    items.count += 1;
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
renderer_types :: #import "mrknlib/renderer_types";
programs :: #import "mrknlib/shader_programs";
platform :: #import "mrknlib/platform";
using platform;

are_in_range :: (points: [] Vector3) -> bool {
    for points if !is_finite(project(*frame.view, it)) return false;
    return true;
}

OUT_OF_RANGE :: "A 3D position must be finite and not too far away to calculate with.";

Mesh_Look :: struct {
    slot: s64;
    arrays: u16;
    bounds: [3] float32;
    index_count: u32;
    texture_id: u64;
    color: Color_Factors = .[1, 1, 1, 1];
    sampling: backend.Sampling;
    opaque, smooth, colored: bool;
}

Color_Factors :: [4] float32;

UNKNOWN_MESH :: "Provide an uploaded mesh. This one was never uploaded or is already unloaded.";

prepare_look :: inline (look: *Mesh_Look, mesh: Mesh, material: Material, $call: string, outside := false) -> error: string {
    NO_VIEW :: #run tprint("Call begin_mode_3d() before %().", call);
    if !frame.view.active return NO_VIEW;
    facts:, look.slot = backend.mesh_facts(mesh.id);
    if !facts return UNKNOWN_MESH;
    error := material_error(material);
    if error return error;
    index_count := ifx facts.indexed then VERTICES_OF_A_TRIANGLE * mesh.triangle_count else mesh.vertex_count;
    if index_count < 0 || index_count > facts.index_count return "A mesh cannot draw more triangles than it had in upload_mesh().";

    shown := ifx material.maps.count then material.maps[MaterialMapIndex.DIFFUSE] else .{color = WHITE};
    if material.shader.id {
        for facts.array_bytes if it look.arrays |= backend.array_bit(cast(renderer_types.MeshBuffer) it_index);
    }
    look.bounds = facts.bounds;
    look.index_count = xx index_count;
    look.color = color_factors(shown.color);
    look.colored = facts.colored;
    look.opaque = shown.color.a == 255 && !facts.transparent;
    if shown.texture.id {
        error = show_texture(look, shown.texture.id);
        if error return error;
        look.sampling.outside = facts.repeats || outside;
        look.smooth = look.sampling.filter != .POINT || look.sampling.smaller_levels;
        if look.smooth error = backend.check_mesh_filter(shown.texture.id);
    }
    return error;
}

VERTICES_OF_A_TRIANGLE :: 3;

show_texture :: inline (look: *Mesh_Look, id: u64) -> error: string {
    if is_drawn_into(id) return DRAWN_INTO_ITSELF;
    error := prepare_depth(id);
    if error return error;
    width, _, ready, sampling, opaque := texture_size(id);
    if width == 0 return not_a_flat_texture(id, "Provide a live texture. This one is already unloaded.");
    if !ready return "This render texture has no contents. Draw into it after begin_texture_mode() first.";
    look.texture_id = id;
    look.sampling = sampling;
    look.opaque &= opaque;
    return "";
}

color_factors :: (color: Color) -> Color_Factors {
    return .[color.r / 255.0, color.g / 255.0, color.b / 255.0, color.a / 255.0];
}

columns_of :: inline (matrix: Matrix) -> [4] Vector4 {
    columns: [4] Vector4 = ---;
    for * columns it.* = .{matrix.coef[0][it_index], matrix.coef[1][it_index], matrix.coef[2][it_index], matrix.coef[3][it_index]};
    return columns;
}

is_finite :: (point: [4] float32) -> bool {
    for point if !Math.is_finite(it) return false;
    return true;
}

append_triangle :: (points: [3] [4] float32, color: Color) {
    triangle: backend.Triangle;
    for * triangle it.* = .{position = points[it_index], color = color_bytes(color)};
    array_add(*frame.triangles, triangle);
}

SUBPIXEL :: 1.0 / 256;

Pixel_Line :: struct {
    start, along: [3] float64;
    major: int;
}

point_at :: (line: Pixel_Line, place: float64) -> [3] float64 {
    point := line.start;
    for * point it.* += line.along[it_index] * (place - line.start[line.major]) / line.along[line.major];
    return point;
}

append_piece :: (line: Pixel_Line, from: float64, to: float64, color: Color) {
    ends := .[point_at(line, min(from, to)), point_at(line, max(from, to))];
    minor := 1 - line.major;
    exact_diagonal := Math.abs(line.along[0] - line.along[1]) < SUBPIXEL / 2;
    left_or_down := ifx minor == 0 then -SUBPIXEL else ifx exact_diagonal then 0.0 else SUBPIXEL;
    half := half_thin_line(line.along[minor] / line.along[line.major]);
    corner :: (end: int, side: float64) -> [4] float32 #expand {
        point := ends[end];
        point[minor] += side + left_or_down;
        return .[xx (point[0] * 2 / frame.view.width - 1), xx (point[1] * 2 / frame.view.height - 1), xx point[2], 1];
    }
    corners := .[corner(0, -half), corner(0, half), corner(1, half), corner(1, -half)];
    if line.major == 1 corners[1], corners[3] = corners[3], corners[1];
    append_triangle(.[corners[0], corners[1], corners[2]], color);
    append_triangle(.[corners[0], corners[2], corners[3]], color);
}

passed_center :: (line: Pixel_Line, end: [3] float64) -> center: float64, passed: bool, in_row: bool {
    LOWER_EDGES_BELONG_TO_IT :: float64.[0, -SUBPIXEL / 4];
    centers, offsets: [2] float64;
    for * centers {
        position := Math.floor(end[it_index] / SUBPIXEL + 0.5) * SUBPIXEL + LOWER_EDGES_BELONG_TO_IT[it_index];
        it.* = Math.floor(position) + 0.5;
        offsets[it_index] = position - it.*;
    }
    major, minor := line.major, 1 - line.major;
    center := centers[major];
    if Math.abs(offsets[major]) < SUBPIXEL / 2 return center, true, true;
    in_diamond := Math.abs(offsets[0]) + Math.abs(offsets[1]) < 0.5;
    behind := offsets[major] * line.along[major] > 0;
    LONGEST_WAY_ALONG_AN_EDGE :: 80 * SUBPIXEL;
    tolerance := ifx Math.abs(offsets[major]) < LONGEST_WAY_ALONG_AN_EDGE + SUBPIXEL / 2 then SUBPIXEL / 16 else -SUBPIXEL / 16;
    in_row := Math.abs(point_at(line, center)[minor] - centers[minor]) < 0.5 + tolerance;
    return center, in_diamond && behind, in_row;
}

visible_part :: (start: [4] float32, end: [4] float32, size: [2] float64) -> first: float64, last: float64 {
    first: float64 = 0;
    last: float64 = 1;
    keep_inside :: (from: float64, to: float64) #expand {
        if from < 0 && to < 0 `return 0.0, 0.0;
        if from < 0 first = max(first, from / (from - to));
        if to < 0 last = min(last, from / (from - to));
    }
    for axis: 0..1 {
        PIXELS_BEYOND_THE_EDGE :: 2;
        reach := 1 + PIXELS_BEYOND_THE_EDGE * 2 / size[axis];
        keep_inside(reach * start[3] + start[axis], reach * end[3] + end[axis]);
        keep_inside(reach * start[3] - start[axis], reach * end[3] - end[axis]);
    }
    keep_inside(start[2], end[2]);
    keep_inside(cast(float64) start[3] - start[2], cast(float64) end[3] - end[2]);
    return first, last;
}

dot :: inline (a: Direction, b: Direction) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

view_through :: (camera: Camera3D, width: float64, height: float64) -> View_3D, string {
    axes, error := camera_axes(camera);
    if error return .{}, error;

    near, far := frame.clip_planes.near, frame.clip_planes.far;
    orthographic := camera.projection == .ORTHOGRAPHIC;
    scale := half_pictures_per_unit(camera);
    return .{active = true, orthographic = orthographic, position = camera.position,
             right = axes.right, up = axes.up, forward = axes.forward,
             width = width, height = height, scale_x = scale * height / width, scale_y = -scale, near = near,
             scale_z = (ifx orthographic then 1.0 else far) / (far - near)}, "";
}

project :: inline (view: *View_3D, point: Vector3, w: float64 = 1) -> [4] float32 {
    offset := Direction.{point.x - w * view.position.x, point.y - w * view.position.y, point.z - w * view.position.z};
    distance := dot(offset, view.forward);
    return .[cast(float32) (dot(offset, view.right) * view.scale_x),
             cast(float32) (dot(offset, view.up) * view.scale_y),
             cast(float32) ((distance - w * view.near) * view.scale_z),
             cast(float32) (ifx view.orthographic then w else distance)];
}

reserve_copies :: (copies: *[..] $Copy, added: s64) -> next: *Copy, error: string {
    LIMIT :: 0x40000000 / size_of(Copy);
    if added > LIMIT - copies.count return null, "The copies of all meshes in a frame cannot exceed 1 GiB.";
    total := copies.count + added;
    if total > copies.allocated array_reserve(copies, min(LIMIT, max(total, 2 * copies.allocated)));
    return copies.data + copies.count, "";
}

project_mesh :: inline (draw: *backend.Mesh_Data, look: Mesh_Look, columns: [4] Vector4, tint := WHITE) -> [4] float64, error: string {
    factors := color_factors(tint);
    for * draw.tint it.* = look.color[it_index] * factors[it_index];
    for columns draw.clip[it_index] = project(*frame.view, .{it.x, it.y, it.z}, it.w);
    return clip_bounds(draw, look.bounds);
}

CLIP_LIMIT :: 3.4e38;
SMALL_CLIP_TERM :: CLIP_LIMIT / 8;

Basis_Key :: struct {
    axes: [3] Vector4;
    bounds: [3] float32;
}

Projected_Basis :: struct {
    key: Basis_Key;
    clip: [3] [4] float32;
    small_extent: bool;
}

projected_bases: [4] Projected_Basis;
projected_basis_count: s64;
basis_scale_x: float64;

same_basis :: inline (a: *Basis_Key, b: *Basis_Key) -> bool {
    Words :: [size_of(Basis_Key) / size_of(u32)] u32;
    left, right := cast(*Words) a, cast(*Words) b;
    equal := true;
    for left.* equal &= it == right.*[it_index];
    return equal;
}

projected_basis :: inline (key: *Basis_Key) -> *Projected_Basis {
    if basis_scale_x != frame.view.scale_x {
        projected_basis_count = 0;
        basis_scale_x = frame.view.scale_x;
    }
    for i: 0..min(projected_basis_count, projected_bases.count) - 1 {
        if same_basis(*projected_bases[i].key, key) return *projected_bases[i];
    }
    basis := *projected_bases[projected_basis_count % projected_bases.count];
    projected_basis_count += 1;
    basis.key = key.*;
    basis.small_extent = true;
    for axis, i: key.axes {
        basis.clip[i] = project(*frame.view, .{axis.x, axis.y, axis.z}, axis.w);
        for value: basis.clip[i] basis.small_extent &= cast(float64) Math.abs(value) * key.bounds[i] < SMALL_CLIP_TERM;
    }
    return basis;
}

clip_bounds :: inline (draw: *backend.Mesh_Data, bounds: [3] float32) -> [4] float64, string {
    maximum: [4] float64;
    for *value, row: maximum value.* = Math.abs(draw.clip[3][row]);
    for bound, i: bounds {
        for *value, row: maximum value.* += cast(float64) bound * Math.abs(draw.clip[i][row]);
    }
    for value: maximum {
        if !(value <= CLIP_LIMIT) return maximum, "Mesh transform exceeds the finite clip coordinate range.";
    }
    return maximum, "";
}

outside_view :: inline (center: [4] float32, maximum: [4] float64) -> bool {
    radius: [4] float64;
    for value, row: maximum {
        rounding := 2.0e-6 * value + 1.0e-36;
        radius[row] = value - Math.abs(center[row]) + rounding;
    }
    max_w := center[3] + radius[3];
    return max_w < 0 ||
           Math.abs(center[0]) > max_w + radius[0] ||
           Math.abs(center[1]) > max_w + radius[1] ||
           center[2] < -radius[2] || center[2] > max_w + radius[2];
}

append_shaded_mesh :: no_inline (id: u64, look: Mesh_Look, material: Material, transform: Matrix) -> error: string {
    surface: Surface_Shader;
    error := prepare_surface(*surface, material, look.texture_id);
    if error return error;
    if !is_finite(transform) return NOT_FINITE;
    normal: Matrix;
    if surface.automatic.normal != programs.NO_LOCATION normal = transpose(matrix_invert(transform));
    append_shaded(id, look, setup_of_mesh(*surface, transform, normal));
    return "";
}

append_shaded_copies :: no_inline (id: u64, look: Mesh_Look, material: Material, transforms: [] Matrix, tints: [] Color) -> error: string {
    surface: Surface_Shader;
    error := prepare_surface(*surface, material, look.texture_id);
    if error return error;
    if tints.count && !reads_input(material.shader, "instanceTint") {
        return "The output of this shader does not use 'instanceTint'. Leave out the tints in this pass, or use the input in the shader.";
    }
    next:, error = reserve_copies(*frame.shaders.instances, transforms.count);
    if error return error;
    for * transforms {
        if !is_finite(it.*) return NOT_FINITE;
        copy := next + it_index;
        for * columns_of(it.*) copy.transform[it_index] = it.component;
        copy.tint = color_bytes(ifx tints.count then tints[it_index] else WHITE);
    }
    frame.shaders.instances.count += transforms.count;
    append_shaded(id, look, setup_of_mesh(*surface, matrix_identity(), matrix_identity()), xx transforms.count);
    return "";
}

NOT_FINITE :: "The transform of a mesh must be finite.";

is_finite :: inline (matrix: Matrix) -> bool {
    sum: float32;
    for matrix.floats sum += 0 * it;
    return sum == 0;
}

prepare_surface :: (surface: *Surface_Shader, material: Material, diffuse_id: u64) -> error: string {
    resolve_surface(surface, material);
    for surface.program.samplers {
        id := surface.shown[it_index];
        if !id || (!it.cube && id == diffuse_id) continue;
        look: Mesh_Look;
        error := ifx it.cube then not_a_cubemap(id) else show_texture(*look, id);
        if error return error;
    }
    return "";
}

append_shaded :: (id: u64, look: Mesh_Look, setup: u32, copies: u32 = 0) {
    backend.queue_mesh(id, look.slot);
    append_inline(*frame.meshes, backend.Mesh_Draw.{id, look.slot, look.index_count, .{}});
    append_3d(.{count = max(copies, 1), texture_id = backend.queue_texture(look.texture_id), mesh = true, instanced = copies > 0,
                sampling = look.sampling, shader_setup = setup, mesh_arrays = look.arrays});
}

append_mesh :: inline (id: u64, look: Mesh_Look, data := backend.Mesh_Data.{}, copies: u32 = 0) {
    backend.queue_mesh(id, look.slot);
    append_inline(*frame.meshes, backend.Mesh_Draw.{id, look.slot, look.index_count, data});
    append_3d(.{count = max(copies, 1), texture_id = backend.queue_texture(look.texture_id), mesh = true, instanced = copies > 0,
                smooth = look.smooth, opaque = look.opaque, colored = look.colored, sampling = look.sampling});
}
