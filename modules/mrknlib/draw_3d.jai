Mesh :: struct {
    id: u64;
}

Mesh_Vertex :: struct {
    position: Vector3;
    uv: Vector2;
}

Mesh_Instance :: struct {
    transform: Transform3;
    tint: Color = .{255, 255, 255, 255};
}

Lit_Mesh :: struct {
    id: u64;
}

Lit_Mesh_Vertex :: struct {
    position: Vector3;
    uv: Vector2;
    normal: Vector3;
}

Directional_Light :: struct {
    direction: Vector3 = .{0, 0, 1};
    intensity: float32 = 0.8;
    ambient: float32 = 0.2;
}

create_mesh :: (vertices: [] Mesh_Vertex, indices: [] u32) -> Mesh, string {
    bounds, error := validate_mesh(vertices, indices);
    if error return .{}, error;

    #assert size_of(Mesh_Vertex) == size_of([5] float32);
    #assert offset_of(Mesh_Vertex, "uv") == size_of([3] float32);
    packed: [] [5] float32 = .{vertices.count, xx vertices.data};
    width, height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, upload_error := backend.create_mesh(window.handle, width, height, packed, indices, bounds);
    return .{id}, upload_error;
}

create_lit_mesh :: (vertices: [] Lit_Mesh_Vertex, indices: [] u32) -> Lit_Mesh, string {
    bounds, error := validate_mesh(vertices, indices);
    if error return .{}, error;

    #assert size_of(Lit_Mesh_Vertex) == size_of([8] float32);
    #assert offset_of(Lit_Mesh_Vertex, "uv") == size_of([3] float32);
    #assert offset_of(Lit_Mesh_Vertex, "normal") == size_of([5] float32);
    packed: [] [8] float32 = .{vertices.count, xx vertices.data};
    width, height := drawable_size();
    window.stop_renderer = backend.shutdown;
    id, upload_error := backend.create_lit_mesh(window.handle, width, height, packed, indices, bounds);
    return .{id}, upload_error;
}

release_mesh :: (mesh: Mesh) -> bool {
    return window.handle != null && backend.release_mesh(mesh.id);
}

release_lit_mesh :: (mesh: Lit_Mesh) -> bool {
    return window.handle != null && backend.release_mesh(mesh.id, lit = true);
}

begin_mode_3d :: (camera: Camera3D) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_mode_3d().";
    if frame.view.active return false, "Call end_mode_3d() before starting another 3D view.";
    if frame.camera.active return false, "Call end_mode_2d() before begin_mode_3d().";
    if frame.effect.active return false, "Call end_effect() before begin_mode_3d().";
    if D3D12 && frame.output_id return false, refused_without_vulkan("begin_mode_3d", " in a render texture");
    width, height: float64 = frame.width, frame.height;
    if !frame.output_id width, height = pixels_of_window();
    view, error := view_through(camera, width, height);
    if !error && frame.output_id error = prepare_depth(renderer_types.depth_id(frame.output_id));
    if error return false, error;
    frame.view = view;
    return true, "";
}

draw_line_3d :: (start: Vector3, end: Vector3, color: Color) -> bool, string {
    error := draw_3d_error("draw_line_3d", color);
    if !error error = append_lines_3d(Vector3.[start, end], color);
    return !error, error;
}

draw_triangle_3d :: (v1: Vector3, v2: Vector3, v3: Vector3, color: Color) -> bool, string {
    error := draw_3d_error("draw_triangle_3d", color);
    if !error error = append_triangles_3d(Vector3.[v1, v2, v3], color);
    return !error, error;
}

draw_mesh :: (mesh: Mesh, texture: Texture2D, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, *texture, transform, tint);
}

draw_mesh :: (mesh: Mesh, texture: Texture2D, filter: TextureFilter, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, *texture, transform, tint, filter);
}

draw_mesh :: (mesh: $Mesh_Type/Mesh, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, null, transform, tint);
}

draw_mesh_instances :: (mesh: Mesh, texture: Texture2D, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = false);
}

draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture2D, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = true);
}

draw_mesh_instances :: (mesh: Mesh, texture: Texture2D, instances: [] Mesh_Instance, filter: TextureFilter) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = false, filter = filter);
}

draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture2D, instances: [] Mesh_Instance, filter: TextureFilter) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = true, filter = filter);
}

draw_mesh_instances :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, null, instances, cull = false);
}

draw_mesh_instances_in_view :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, null, instances, cull = true);
}

draw_lit_mesh :: (mesh: Lit_Mesh, texture: Texture2D, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh");
}

draw_lit_mesh :: (mesh: Lit_Mesh, texture: Texture2D, filter: TextureFilter, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh", filter = filter);
}

draw_lit_mesh :: (mesh: $Mesh_Type/Lit_Mesh, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, null, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh");
}

draw_lit_mesh_instances :: (mesh: Lit_Mesh, texture: Texture2D, instances: [] Mesh_Instance,
                            lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = false, call = "draw_lit_mesh_instances");
}

draw_lit_mesh_instances_in_view :: (mesh: Lit_Mesh, texture: Texture2D, instances: [] Mesh_Instance,
                                    lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = true, call = "draw_lit_mesh_instances_in_view");
}

draw_lit_mesh_instances :: (mesh: Lit_Mesh, texture: Texture2D, instances: [] Mesh_Instance,
                            filter: TextureFilter, lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = false, call = "draw_lit_mesh_instances",
                                 filter = filter);
}

draw_lit_mesh_instances_in_view :: (mesh: Lit_Mesh, texture: Texture2D, instances: [] Mesh_Instance,
                                    filter: TextureFilter, lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = true, call = "draw_lit_mesh_instances_in_view",
                                 filter = filter);
}

draw_lit_mesh_instances :: (mesh: Lit_Mesh, instances: [] Mesh_Instance,
                            lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, null, lighting, instances, cull = false, call = "draw_lit_mesh_instances");
}

draw_lit_mesh_instances_in_view :: (mesh: Lit_Mesh, instances: [] Mesh_Instance,
                                    lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, null, lighting, instances, cull = true, call = "draw_lit_mesh_instances_in_view");
}

end_mode_3d :: () -> bool, string {
    if !frame.view.active return false, "Call begin_mode_3d() before end_mode_3d().";
    frame.view = .{};
    return true, "";
}

#scope_module

draw_3d_error :: ($call: string, color: Color) -> string {
    NO_VIEW :: #run tprint("Call begin_mode_3d() before %().", call);
    if !frame.view.active return NO_VIEW;
    if D3D12 && color.a != 255 return refused_without_vulkan(call, " with a transparent color");
    return "";
}

append_triangles_3d :: (corners: [] Vector3, color: Color) -> error: string {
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

append_lines_3d :: (points: [] Vector3, color: Color) -> error: string {
    first := frame.triangles.count;
    for 0..points.count / 2 - 1 {
        start := project(*frame.view, points[2 * it]);
        end := project(*frame.view, points[2 * it + 1]);
        if !is_finite(start) || !is_finite(end) {
            frame.triangles.count = first;
            return OUT_OF_RANGE;
        }
        append_line(start, end, color);
    }
    queue_triangles(frame.triangles.count - first);
    return "";
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
renderer_types :: #import "mrknlib/renderer_types";
platform :: #import "mrknlib/platform";
using platform;

OUT_OF_RANGE :: "A 3D position must be finite and not too far away to calculate with.";

validate_mesh :: (vertices: [] $Vertex, indices: [] u32) -> [3] float32, string {
    if window.handle == null return .{}, "Open a window before creating a mesh.";
    if !vertices.data || vertices.count <= 0 || vertices.count > 0x1000000 {
        return .{}, "Provide between 1 and 16,777,216 mesh vertices.";
    }
    if !indices.data || indices.count <= 0 || indices.count % 3 {
        return .{}, "Provide mesh indices in groups of three.";
    }
    vertex_bytes := vertices.count * size_of(Vertex);
    if indices.count > (0x40000000 - vertex_bytes) / size_of(u32) {
        return .{}, "Mesh vertices and indices cannot exceed 1 GiB.";
    }
    for index: indices {
        if index >= vertices.count return .{}, "Mesh index outside the vertex array.";
    }

    bounds: [3] float32;
    for *vertex: vertices {
        if !finite_vector(vertex.position) || !finite_point(vertex.uv) {
            return .{}, "Mesh positions and texture coordinates must be finite.";
        }
        #if Vertex == Lit_Mesh_Vertex {
            if !finite_vector(vertex.normal) || (vertex.normal.x == 0 && vertex.normal.y == 0 && vertex.normal.z == 0) {
                return .{}, "Mesh normals must be finite and nonzero.";
            }
        }
        bounds[0] = max(bounds[0], Math.abs(vertex.position.x));
        bounds[1] = max(bounds[1], Math.abs(vertex.position.y));
        bounds[2] = max(bounds[2], Math.abs(vertex.position.z));
    }
    return bounds, "";
}

finite_vector :: (v: Vector3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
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
    corner :: (end: int, side: float64) -> [4] float32 #expand {
        point := ends[end];
        point[minor] += side + left_or_down;
        return .[xx (point[0] * 2 / frame.view.width - 1), xx (point[1] * 2 / frame.view.height - 1), xx point[2], 1];
    }
    corners := .[corner(0, -0.5), corner(0, 0.5), corner(1, 0.5), corner(1, -0.5)];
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

difference :: (a: Vector3, b: Vector3) -> Direction {
    return .{cast(float64) a.x - b.x, cast(float64) a.y - b.y, cast(float64) a.z - b.z};
}

dot :: (a: Direction, b: Direction) -> float64 {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

cross_product :: (a: Direction, b: Direction) -> Direction {
    return .{a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

unit :: (v: Direction) -> Direction {
    length := Math.sqrt(dot(v, v));
    return .{v.x / length, v.y / length, v.z / length};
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

project :: (view: *View_3D, point: Vector3, direction := false) -> [4] float32 {
    offset: Direction = .{point.x, point.y, point.z};
    near: float64;
    if !direction {
        offset = difference(point, view.position);
        near = view.near;
    }
    distance := dot(offset, view.forward);
    w := ifx !view.orthographic then distance else ifx direction then 0.0 else 1.0;
    return .[cast(float32) (dot(offset, view.right) * view.scale_x),
             cast(float32) (dot(offset, view.up) * view.scale_y),
             cast(float32) ((distance - near) * view.scale_z),
             cast(float32) w];
}

capture_mesh :: (mesh: Mesh, texture: *Texture2D, transform: Transform3, tint: Color,
                 filter: TextureFilter = .POINT) -> bool, string {
    bounds, error := mesh_draw_bounds(mesh.id, texture, "draw_mesh", filter);
    if error return false, error;
    draw := backend.Mesh_Draw.{mesh_id = mesh.id};
    _, error = project_mesh(*draw.data, bounds, transform, tint);
    if error return false, error;
    append_mesh(draw, texture, filter = filter);
    return true, "";
}

capture_mesh_instances :: (mesh: Mesh, texture: *Texture2D, instances: [] Mesh_Instance, cull: bool,
                           filter: TextureFilter = .POINT) -> bool, string {
    call := ifx cull then "draw_mesh_instances_in_view" else "draw_mesh_instances";
    bounds, error := mesh_draw_bounds(mesh.id, texture, call, filter);
    if error return false, error;
    if !instances.count return true, "";
    if instances.count < 0 || !instances.data return false, "Provide a valid mesh instance array.";

    LIMIT :: 0x40000000 / size_of(backend.Mesh_Data);
    if instances.count > LIMIT - frame.instances.count return false, "Mesh instance data cannot exceed 1 GiB per frame.";
    total := frame.instances.count + instances.count;
    if total > frame.instances.allocated {
        array_reserve(*frame.instances, min(LIMIT, max(total, 2 * frame.instances.allocated)));
    }
    next := frame.instances.data + frame.instances.count;
    count: s64;
    for *instance: instances {
        draw := next + count;
        maximum, projection_error := project_mesh(draw, bounds, instance.transform, instance.tint);
        if projection_error return false, projection_error;
        if cull && outside_view(draw.clip[3], maximum) continue;
        count += 1;
    }
    if !count return true, "";
    frame.instances.count += count;
    append_mesh(.{mesh_id = mesh.id}, texture, cast(u32) count, filter = filter);
    return true, "";
}

capture_lit_instances :: (mesh: Lit_Mesh, texture: *Texture2D, lighting: Directional_Light,
                          instances: [] Mesh_Instance, cull: bool, call: string,
                          filter: TextureFilter = .POINT) -> bool, string {
    bounds, error := mesh_draw_bounds(mesh.id, texture, call, filter, lit = true);
    if error return false, error;
    light, light_error := light_data(lighting);
    if light_error return false, light_error;
    if !instances.count return true, "";
    if instances.count < 0 || !instances.data return false, "Provide a valid mesh instance array.";

    LIMIT :: 0x40000000 / size_of(backend.Lit_Mesh_Data);
    if instances.count > LIMIT - frame.lit_instances.count return false, "Lit mesh instance data cannot exceed 1 GiB per frame.";
    total := frame.lit_instances.count + instances.count;
    if total > frame.lit_instances.allocated {
        array_reserve(*frame.lit_instances, min(LIMIT, max(total, 2 * frame.lit_instances.allocated)));
    }
    next := frame.lit_instances.data + frame.lit_instances.count;
    count: s64;
    for *instance: instances {
        draw := next + count;
        maximum, projection_error := project_mesh(*draw.mesh, bounds, instance.transform, instance.tint);
        if projection_error return false, projection_error;
        normal_error := project_normals(*draw.normal, instance.transform);
        if normal_error return false, normal_error;
        if cull && outside_view(draw.mesh.clip[3], maximum) continue;
        draw.light = light;
        count += 1;
    }
    if !count return true, "";
    frame.lit_instances.count += count;
    append_mesh(.{mesh_id = mesh.id}, texture, cast(u32) count, lit = true, filter = filter);
    return true, "";
}

light_data :: (lighting: Directional_Light) -> [4] float32, string {
    direction := difference(lighting.direction, .{});
    if !finite_vector(lighting.direction) || dot(direction, direction) == 0 {
        return .{}, "Light direction must be finite and nonzero.";
    }
    if !Math.is_finite(lighting.ambient) || lighting.ambient < 0 || lighting.ambient > 1 ||
       !Math.is_finite(lighting.intensity) || lighting.intensity < 0 || lighting.intensity > 1 {
        return .{}, "Light intensity and ambient must be finite and between zero and one.";
    }
    toward_light := unit(direction);
    return .[xx (toward_light.x * lighting.intensity), xx (toward_light.y * lighting.intensity),
             xx (toward_light.z * lighting.intensity), lighting.ambient], "";
}

largest_component :: (columns: [3] Direction) -> float64 {
    largest: float64;
    for column: columns largest = max(largest, Math.abs(column.x), Math.abs(column.y), Math.abs(column.z));
    return largest;
}

project_normals :: (normal: *[3] [3] float32, transform: Transform3) -> string {
    axes := Direction.[difference(transform.x_axis, .{}), difference(transform.y_axis, .{}),
                        difference(transform.z_axis, .{})];
    cofactors := Direction.[cross_product(axes[1], axes[2]), cross_product(axes[2], axes[0]),
                             cross_product(axes[0], axes[1])];
    determinant := dot(axes[0], cofactors[0]);
    scale := largest_component(cofactors);
    if Math.abs(determinant) <= 1.0e-8 * largest_component(axes) * scale {
        return "A lit mesh needs a nondegenerate world transform.";
    }
    signed_scale := ifx determinant < 0 then -scale else scale;
    for column, i: cofactors normal.*[i] = .[xx (column.x / signed_scale), xx (column.y / signed_scale), xx (column.z / signed_scale)];
    return "";
}

mesh_draw_bounds :: (id: u64, texture: *Texture2D, call: string, filter: TextureFilter, lit := false) -> [3] float32, string {
    if !frame.view.active return .{}, "Call begin_mode_3d() before drawing a mesh.";
    bounds, live := backend.mesh_bounds(id, lit);
    if !live return .{}, tprint("Provide a live mesh to %().", call);
    if !texture return bounds, "";
    if is_drawn_into(texture.id) return .{}, DRAWN_INTO_ITSELF;
    error := prepare_depth(texture.id);
    if error return .{}, warned_about_texture(error);
    width, _, ready := backend.texture_size(texture.id);
    if width == 0 return .{}, tprint("Provide a live texture to %().", call);
    if !ready return .{}, "This render texture has no contents. Draw into it after begin_texture_mode() first.";
    if filter != .POINT {
        if filter != .BILINEAR && filter != .TRILINEAR return .{}, "Choose POINT, BILINEAR, or TRILINEAR mesh filtering.";
        error = backend.check_mesh_filter(texture.id, filter);
        if error return .{}, error;
    }
    return bounds, "";
}

project_mesh :: (draw: *backend.Mesh_Data, bounds: [3] float32, transform: Transform3, tint: Color) -> [4] float64, string {
    if tint.a != 255 return .{}, "A mesh needs an opaque tint.";
    draw.tint = .[tint.r / 255.0, tint.g / 255.0, tint.b / 255.0, 1];
    for axis, i: Vector3.[transform.x_axis, transform.y_axis, transform.z_axis] {
        draw.clip[i] = project(*frame.view, axis, direction = true);
    }
    draw.clip[3] = project(*frame.view, transform.offset);
    maximum: [4] float64;
    for *value, row: maximum {
        value.* = Math.abs(draw.clip[3][row]);
        for bound, i: bounds value.* += cast(float64) bound * Math.abs(draw.clip[i][row]);
        if !Math.is_finite(value.*) || value.* > 3.4e38 {
            return .{}, "Mesh transform exceeds the finite clip coordinate range.";
        }
    }
    return maximum, "";
}

outside_view :: (center: [4] float32, maximum: [4] float64) -> bool {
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

append_mesh :: inline (draw: backend.Mesh_Draw, texture: *Texture2D, instances: u32 = 0, lit := false,
                       filter: TextureFilter = .POINT) {
    backend.queue_mesh(draw.mesh_id);
    picture_id: u64;
    if texture picture_id = backend.queue_texture(texture.id);
    append_inline(*frame.meshes, draw);
    append_3d(max(instances, 1), picture_id, mesh = true, instanced = instances > 0, lit = lit, filter = filter);
}

queue_triangles :: (count: s64) {
    if !count return;
    if frame.batches.count && (frame.output_id || frame.window_has_depth) {
        last := *frame.batches[frame.batches.count - 1];
        if last.count && last.depth && !last.mesh && !last.closed && last.output_id == frame.output_id &&
           backend.same_clip(last.clip, frame.clip) && backend.same_blend(last.blend, frame.blend) {
            last.count += xx count;
            return;
        }
    }
    append_3d(xx count);
}

append_3d :: inline (count: u32, texture_id: u64 = 0, mesh := false, instanced := false, lit := false,
                     filter: TextureFilter = .POINT) {
    first_in_window := !frame.output_id && !frame.window_has_depth;
    if first_in_window frame.window_has_depth = true;
    append_inline(*frame.batches, backend.Batch.{output_id = frame.output_id, depth = true, clear_depth = first_in_window,
                                                 clip = frame.clip, blend = frame.blend, count = count, mesh = mesh,
                                                 texture_id = texture_id, instanced = instanced, lit = lit, filter = filter});
}

append_inline :: inline (items: *[..] $T, item: T) {
    if items.count == items.allocated array_reserve(items, max(8, 2 * items.count));
    items.data[items.count] = item;
    items.count += 1;
}
