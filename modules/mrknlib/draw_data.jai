Vertex :: struct {
    position: [2] float32;
    color: [4] u8;
    texel: [2] float32;
    bounds: [4] float32;
}

VERTICES_PER_RECTANGLE :: 6;
Rectangle :: [VERTICES_PER_RECTANGLE] Vertex;

Vertex_3D :: struct {
    position: [4] float32;
    color: [4] u8;
}

VERTICES_PER_TRIANGLE :: 3;
Triangle :: [VERTICES_PER_TRIANGLE] Vertex_3D;

Mesh_Data :: struct {
    clip: [4] [4] float32;
    tint: [4] float32;
}

Lit_Mesh_Data :: struct {
    mesh: Mesh_Data;
    normal: [3] [3] float32;
    light: [4] float32;
}

Mesh_Draw :: struct {
    mesh_id: u64;
    data: Mesh_Data;
}

Effect :: struct {
    active: bool;
    parameters: [4] float32;
}

Clip :: struct {
    active: bool;
    left, top, right, bottom: float32;
}

same_clip :: (a: Clip, b: Clip) -> bool {
    return a.active == b.active && a.left == b.left && a.top == b.top && a.right == b.right && a.bottom == b.bottom;
}

Blend_Rule :: struct {
    source, destination: draw_renderer_types.BlendFactor;
    equation: draw_renderer_types.BlendEquation;
}

Blend :: struct {
    color := Blend_Rule.{.SRC_ALPHA, .ONE_MINUS_SRC_ALPHA, .ADD};
    alpha := Blend_Rule.{.ONE, .ONE_MINUS_SRC_ALPHA, .ADD};
}

same_blend :: (a: Blend, b: Blend) -> bool {
    return memcmp(*a, *b, size_of(Blend)) == 0;
}

Sampling :: struct {
    filter: TextureFilter;
    wrap: TextureWrap;
    smaller_levels: bool;
    outside: bool;
}

Batch :: struct {
    texture_id: u64;
    count: u32;
    effect: Effect;
    blend: Blend;
    clip: Clip;
    output_id: u64;
    clear: [4] u8;
    depth, clear_depth, mesh, instanced, lit: bool;
    filter: TextureFilter;
    sampling: Sampling;
    closed: bool;
}

TextureFilter :: draw_renderer_types.TextureFilter;
TextureWrap :: draw_renderer_types.TextureWrap;

copy_mesh_vertices :: (mapped: *void, vertices: [] u8, lit: bool) {
    if !lit {
        memcpy(mapped, vertices.data, vertices.count);
        return;
    }
    provided: [] [8] float32 = .{vertices.count / size_of([8] float32), xx vertices.data};
    output := cast(*[8] float32) mapped;
    for vertex, index: provided {
        x: float64 = vertex[5];
        y: float64 = vertex[6];
        z: float64 = vertex[7];
        length := draw_math.sqrt(x*x + y*y + z*z);
        normalized := vertex;
        normalized[5] = xx (x / length);
        normalized[6] = xx (y / length);
        normalized[7] = xx (z / length);
        output[index] = normalized;
    }
}

#scope_file

draw_math :: #import "Math";
draw_renderer_types :: #import "mrknlib/renderer_types";
