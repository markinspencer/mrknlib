Mesh_Vertex :: struct {
    position: Vector3;
    uv: Vector2;
}

Pose :: struct {
    x_axis: Vector3 = .{1, 0, 0};
    y_axis: Vector3 = .{0, 1, 0};
    z_axis: Vector3 = .{0, 0, 1};
    offset: Vector3;
}

Mesh_Copy :: struct {
    transform: Pose;
    tint: Color = WHITE;
}

QUAD_CORNERS :: Mesh_Vertex.[.{.{0, 0, 0}, .{0, 1}}, .{.{1, 0, 0}, .{1, 1}}, .{.{1, 1, 0}, .{1, 0}}, .{.{0, 1, 0}, .{0, 0}}];
QUAD_INDICES :: u32.[0, 1, 2, 0, 2, 3];

WIDE_QUAD :: Mesh_Vertex.[.{.{-1, -1, 0}, .{0, 1}}, .{.{1, -1, 0}, .{1, 1}}, .{.{1, 1, 0}, .{1, 0}}, .{.{-1, 1, 0}, .{0, 0}}];

arrays_from :: (vertices: [] Mesh_Vertex, indices: [] u32) -> Mesh {
    points := NewArray(vertices.count, Vector3);
    texels := NewArray(vertices.count, Vector2);
    for vertices points[it_index], texels[it_index] = it.position, it.uv;
    return .{
        vertex_count = vertices.count, triangle_count = indices.count / 3, indices = indices,
        vertices = .{3 * vertices.count, xx points.data}, texcoords = .{2 * vertices.count, xx texels.data}
    };
}

free_vertices :: (mesh: *Mesh) {
    free(mesh.vertices.data);
    free(mesh.texcoords.data);
    mesh.vertices = .[];
    mesh.texcoords = .[];
    mesh.indices = .[];
}

mesh_from :: (vertices: [] Mesh_Vertex, indices: [] u32) -> Mesh, string {
    mesh := arrays_from(vertices, indices);
    defer free_vertices(*mesh);
    _, error := upload_mesh(*mesh, false);
    return mesh, error;
}

new_quad :: () -> Mesh {
    mesh, error := mesh_from(QUAD_CORNERS, QUAD_INDICES);
    assert(!error, "%", error);
    return mesh;
}

colored :: (color: Color) -> Material {
    return .{maps = maps_of(.{}, color)};
}

showing :: (texture: Texture2D, color := WHITE) -> Material {
    return .{maps = maps_of(texture, color)};
}

clamped_texture :: (width: s32, height: s32, pixels: [] u8) -> Texture2D, string {
    texture, error := load_texture_from_image(.{data = pixels, width = width, height = height});
    if error return .{}, error;
    _, error = set_texture_wrap(texture, .CLAMP);
    return texture, error;
}

camera_numbers :: (camera: Camera3D, near: float32, far: float32) -> [12] float32 {
    using camera;
    radians := cast(float32) (cast(float64) fovy * Math.PI64 / 180);
    return .[position.x, position.y, position.z, target.x, target.y, target.z, up.x, up.y, up.z, radians, near, far];
}

draw_copies :: (mesh: Mesh, material: Material, copies: [] Mesh_Copy, cull := false) -> bool, string {
    transforms := NewArray(copies.count, Matrix, allocator = temp);
    tints := NewArray(copies.count, Color, allocator = temp);
    for copies transforms[it_index], tints[it_index] = matrix_of(it.transform), it.tint;
    ok, error := draw_mesh_instanced(mesh, material, transforms, tints, cull);
    return ok, error;
}

matrix_of :: (transform: Pose) -> Matrix {
    using transform;
    result: Matrix;
    result._11, result._21, result._31 = x_axis.x, x_axis.y, x_axis.z;
    result._12, result._22, result._32 = y_axis.x, y_axis.y, y_axis.z;
    result._13, result._23, result._33 = z_axis.x, z_axis.y, z_axis.z;
    result._14, result._24, result._34, result._44 = offset.x, offset.y, offset.z, 1;
    return result;
}

#scope_file

maps_of :: (texture: Texture2D, color: Color) -> [] MaterialMap {
    maps := NewArray(1, MaterialMap, allocator = temp);
    maps[0] = .{texture = texture, color = color};
    return maps;
}

#import "Basic";
#import "mrknlib";

Math :: #import "Math";
