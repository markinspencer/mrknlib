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

Batch :: struct {
    texture_id: u64;
    count: u32;
    effect: Effect;
    output_id: u64;
    clear: [4] u8;
    depth, clear_depth, mesh, instanced, lit: bool;
    filter: Texture_Filter;
}

Texture_Filter :: draw_renderer_types.Texture_Filter;

#scope_file

draw_renderer_types :: #import "mrknlib/renderer_types";
