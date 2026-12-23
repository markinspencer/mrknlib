Mesh :: struct {
    id: u64;
}

Mesh_Vertex :: struct {
    position: Vec3;
    uv: Vec2;
}

Mesh_Instance :: struct {
    transform: Transform3;
    tint: Color = .{255, 255, 255, 255};
}

Lit_Mesh :: struct {
    id: u64;
}

Lit_Mesh_Vertex :: struct {
    position: Vec3;
    uv: Vec2;
    normal: Vec3;
}

Directional_Light :: struct {
    direction: Vec3 = .{0, 0, 1};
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
    #if graphics.D3D12 {
        return .{}, LIGHTING_NEEDS_VULKAN;
    } else {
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
}

release_mesh :: (mesh: Mesh) -> bool {
    return window.handle != null && backend.release_mesh(mesh.id);
}

release_lit_mesh :: (mesh: Lit_Mesh) -> bool {
    #if graphics.D3D12 return false;
    else return window.handle != null && backend.release_mesh(mesh.id, lit = true);
}

begin_3d :: (camera: Camera3) -> bool, string {
    if !frame.active return false, "Call begin_frame() before begin_3d().";
    if frame.view.active return false, "Call end_3d() before starting another 3D view.";
    if frame.output_id return false, "Call end_target() before begin_3d().";
    if frame.effect.active return false, "Call end_effect() before begin_3d().";
    width, height := drawable_size();
    if width <= 0 || height <= 0 return false, "A 3D view needs a drawable window.";
    view, error := perspective(camera, cast(float64) width / height);
    if error return false, error;
    frame.view = view;
    frame.view.first_batch = frame.batches.count;
    return true, "";
}

draw_triangle_3d :: (a: Vec3, b: Vec3, c: Vec3, color: Color) -> bool, string {
    if !frame.view.active return false, "Call begin_3d() before draw_triangle_3d().";
    if color.alpha != 255 return false, "A 3D triangle needs an opaque color.";
    if !finite_vector(a) || !finite_vector(b) || !finite_vector(c) {
        return false, "Triangle vertices must be finite.";
    }
    normal := cross_product(difference(b, a), difference(c, a));
    if dot(normal, normal) == 0 return false, "A 3D triangle needs three noncollinear points.";

    triangle: backend.Triangle;
    for point, index: Vec3.[a, b, c] {
        clip := project(*frame.view, point);
        for clip if !Math.is_finite(it) return false, "Triangle exceeds the clip coordinate range.";
        triangle[index] = .{position = clip, color = color_bytes(color)};
    }
    array_add(*frame.triangles, triangle);
    append_3d(0);
    return true, "";
}

draw_mesh :: (mesh: Mesh, texture: Texture, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, *texture, transform, tint);
}

draw_mesh :: (mesh: Mesh, texture: Texture, filter: Texture_Filter, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, *texture, transform, tint, filter);
}

draw_mesh :: (mesh: $Mesh_Type/Mesh, transform: Transform3 = .{},
              tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_mesh(mesh, null, transform, tint);
}

draw_mesh_instances :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = false);
}

draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = true);
}

draw_mesh_instances :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance, filter: Texture_Filter) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = false, filter = filter);
}

draw_mesh_instances_in_view :: (mesh: Mesh, texture: Texture, instances: [] Mesh_Instance, filter: Texture_Filter) -> bool, string {
    return capture_mesh_instances(mesh, *texture, instances, cull = true, filter = filter);
}

draw_mesh_instances :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, null, instances, cull = false);
}

draw_mesh_instances_in_view :: (mesh: Mesh, instances: [] Mesh_Instance) -> bool, string {
    return capture_mesh_instances(mesh, null, instances, cull = true);
}

draw_lit_mesh :: (mesh: Lit_Mesh, texture: Texture, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh");
}

draw_lit_mesh :: (mesh: Lit_Mesh, texture: Texture, filter: Texture_Filter, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh", filter = filter);
}

draw_lit_mesh :: (mesh: $Mesh_Type/Lit_Mesh, lighting: Directional_Light = .{},
                  transform: Transform3 = .{}, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    return capture_lit_instances(mesh, null, lighting, Mesh_Instance.[.{transform, tint}], cull = false,
                                 call = "draw_lit_mesh");
}

draw_lit_mesh_instances :: (mesh: Lit_Mesh, texture: Texture, instances: [] Mesh_Instance,
                            lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = false, call = "draw_lit_mesh_instances");
}

draw_lit_mesh_instances_in_view :: (mesh: Lit_Mesh, texture: Texture, instances: [] Mesh_Instance,
                                    lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = true, call = "draw_lit_mesh_instances_in_view");
}

draw_lit_mesh_instances :: (mesh: Lit_Mesh, texture: Texture, instances: [] Mesh_Instance,
                            filter: Texture_Filter, lighting: Directional_Light = .{}) -> bool, string {
    return capture_lit_instances(mesh, *texture, lighting, instances, cull = false, call = "draw_lit_mesh_instances",
                                 filter = filter);
}

draw_lit_mesh_instances_in_view :: (mesh: Lit_Mesh, texture: Texture, instances: [] Mesh_Instance,
                                    filter: Texture_Filter, lighting: Directional_Light = .{}) -> bool, string {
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

end_3d :: () -> bool, string {
    if !frame.view.active return false, "Call begin_3d() before end_3d().";
    frame.view = .{};
    return true, "";
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;
platform :: #import "mrknlib/platform"(Button_State);
using platform;

LIGHTING_NEEDS_VULKAN :: "Directional mesh lighting needs Vulkan.";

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

finite_vector :: (v: Vec3) -> bool {
    return Math.is_finite(v.x) && Math.is_finite(v.y) && Math.is_finite(v.z);
}

difference :: (a: Vec3, b: Vec3) -> Direction {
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

perspective :: (camera: Camera3, aspect: float64) -> Perspective, string {
    if !finite_vector(camera.position) || !finite_vector(camera.target) || !finite_vector(camera.up) {
        return .{}, "Camera position, target and up must be finite.";
    }
    if !Math.is_finite(camera.fov_y) || camera.fov_y <= 0 || camera.fov_y >= Math.PI {
        return .{}, "Vertical field of view must be between zero and pi radians.";
    }
    if !Math.is_finite(camera.near) || !Math.is_finite(camera.far) || camera.near <= 0 || camera.near >= camera.far {
        return .{}, "Camera distances must satisfy 0 < near < far and be finite.";
    }
    forward := difference(camera.target, camera.position);
    if dot(forward, forward) == 0 return .{}, "Camera position and target must differ.";
    right := cross_product(forward, .{camera.up.x, camera.up.y, camera.up.z});
    if dot(right, right) == 0 return .{}, "Camera up must be nonzero and not parallel to the viewing direction.";

    forward = unit(forward);
    right = unit(right);
    scale := 1.0 / Math.tan(cast(float64) camera.fov_y * 0.5);
    far: float64 = camera.far;
    return .{active = true, position = camera.position, right = right, up = cross_product(right, forward),
             forward = forward, scale_x = scale / aspect, scale_y = -scale, near = camera.near,
             scale_z = far / (far - camera.near)}, "";
}

project :: (view: *Perspective, point: Vec3, direction := false) -> [4] float32 {
    offset: Direction = .{point.x, point.y, point.z};
    near: float64;
    if !direction {
        offset = difference(point, view.position);
        near = view.near;
    }
    distance := dot(offset, view.forward);
    return .[cast(float32) (dot(offset, view.right) * view.scale_x),
             cast(float32) (dot(offset, view.up) * view.scale_y),
             cast(float32) ((distance - near) * view.scale_z),
             cast(float32) distance];
}

capture_mesh :: (mesh: Mesh, texture: *Texture, transform: Transform3, tint: Color,
                 filter: Texture_Filter = .NEAREST) -> bool, string {
    bounds, error := mesh_draw_bounds(mesh.id, texture, "draw_mesh", filter);
    if error return false, error;
    draw := backend.Mesh_Draw.{mesh_id = mesh.id};
    _, error = project_mesh(*draw.data, bounds, transform, tint);
    if error return false, error;
    append_mesh(draw, texture, filter = filter);
    return true, "";
}

capture_mesh_instances :: (mesh: Mesh, texture: *Texture, instances: [] Mesh_Instance, cull: bool,
                           filter: Texture_Filter = .NEAREST) -> bool, string {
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

capture_lit_instances :: (mesh: Lit_Mesh, texture: *Texture, lighting: Directional_Light,
                          instances: [] Mesh_Instance, cull: bool, call: string,
                          filter: Texture_Filter = .NEAREST) -> bool, string {
    #if graphics.D3D12 {
        return false, LIGHTING_NEEDS_VULKAN;
    } else {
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

mesh_draw_bounds :: (id: u64, texture: *Texture, call: string, filter: Texture_Filter, lit := false) -> [3] float32, string {
    if !frame.view.active return .{}, tprint("Call begin_3d() before %().", call);
    bounds: [3] float32;
    live: bool;
    #if graphics.D3D12 bounds, live = backend.mesh_bounds(id);
    else bounds, live = backend.mesh_bounds(id, lit);
    if !live return .{}, tprint("Provide a live mesh to %().", call);
    if !texture {
        #if graphics.D3D12 return .{}, "Drawing a solid mesh without a texture needs Vulkan.";
        return bounds, "";
    }
    width, _, ready := backend.texture_size(texture.id);
    if width == 0 return .{}, tprint("Provide a live texture to %().", call);
    if !ready return .{}, "Uninitialized render target. Call begin_target() and end_target() first.";
    if filter != .NEAREST {
        if filter != .LINEAR && filter != .TRILINEAR return .{}, "Choose NEAREST, LINEAR, or TRILINEAR mesh filtering.";
        #if graphics.D3D12 {
            return .{}, "Linear and trilinear mesh filtering need Vulkan.";
        } else {
            error := backend.check_mesh_filter(texture.id, filter);
            if error return .{}, error;
        }
    }
    return bounds, "";
}

project_mesh :: (draw: *backend.Mesh_Data, bounds: [3] float32, transform: Transform3, tint: Color) -> [4] float64, string {
    if tint.alpha != 255 return .{}, "A mesh needs an opaque tint.";
    draw.tint = .[tint.red / 255.0, tint.green / 255.0, tint.blue / 255.0, 1];
    for axis, i: Vec3.[transform.x_axis, transform.y_axis, transform.z_axis] {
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

append_mesh :: (draw: backend.Mesh_Draw, texture: *Texture, instances: u32 = 0, lit := false,
                filter: Texture_Filter = .NEAREST) {
    backend.queue_mesh(draw.mesh_id);
    texture_id: u64;
    if texture {
        texture_id = texture.id;
        backend.queue_texture(texture_id);
    }
    array_add(*frame.meshes, draw);
    append_3d(texture_id, instances, mesh = true, lit = lit, filter = filter);
}

append_3d :: (texture_id: u64, instances: u32 = 0, mesh := false, lit := false,
              filter: Texture_Filter = .NEAREST) {
    first := frame.batches.count == frame.view.first_batch;
    if !first && !mesh {
        last := *frame.batches[frame.batches.count - 1];
        if !last.mesh {
            last.count += 1;
            return;
        }
    }
    array_add(*frame.batches, backend.Batch.{depth = true, clear_depth = first, mesh = mesh,
                                             texture_id = texture_id, count = max(instances, 1),
                                             instanced = instances > 0, lit = lit, filter = filter});
}
