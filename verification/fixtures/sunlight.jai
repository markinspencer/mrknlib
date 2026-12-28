Lit_Vertex :: struct {
    position: Vector3;
    uv: Vector2;
    normal: Vector3;
}

Sunlight :: struct {
    direction: Vector3 = .{0, 0, 1};
    intensity: float32 = 0.8;
    ambient: float32 = 0.2;
}

load_sunlight :: () -> Shader, string {
    shader, error := load_shader("assets/shaders/sun.vs", "assets/shaders/sun.fs");
    return shader, error;
}

set_sunlight :: (shader: Shader, light: Sunlight) -> bool, string {
    ok, error := set_shader_value(shader, get_shader_location(shader, "direction"), light.direction);
    if ok ok, error = set_shader_value(shader, get_shader_location(shader, "intensity"), light.intensity);
    if ok ok, error = set_shader_value(shader, get_shader_location(shader, "ambient"), light.ambient);
    return ok, error;
}

lit_mesh_from :: (vertices: [] Lit_Vertex, indices: [] u32) -> Mesh, string {
    points: [..] Vector3;
    texels: [..] Vector2;
    normals: [..] Vector3;
    defer { array_free(points); array_free(texels); array_free(normals); }
    for vertices {
        array_add(*points, it.position);
        array_add(*texels, it.uv);
        array_add(*normals, it.normal);
    }
    mesh := Mesh.{
        vertex_count = vertices.count, triangle_count = indices.count / 3, indices = indices,
        vertices = .{3 * points.count, xx points.data}, texcoords = .{2 * texels.count, xx texels.data},
        normals = .{3 * normals.count, xx normals.data}
    };
    _, error := upload_mesh(*mesh, false);
    mesh.vertices, mesh.texcoords, mesh.normals, mesh.indices = .[], .[], .[], .[];
    return mesh, error;
}

#scope_file

#import "Basic";
#import "mrknlib";
