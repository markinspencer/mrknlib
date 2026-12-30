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

slot_in_upload_order :: inline (meshes: [] $Mesh, first: s64, id: u64) -> s64 {
    if !id || first >= meshes.count return -1;
    base := meshes[first].id;
    if id == base return first;
    if id < base || id - base >= cast(u64) (meshes.count - first) return -1;
    slot := first + cast(s64) (id - base);
    return ifx meshes[slot].id == id then slot else -1;
}

Mesh_Draw :: struct {
    mesh_id: u64;
    slot: s64;
    index_count: u32;
    data: Mesh_Data;
}

Mesh_Arrays :: [draw_renderer_types.MESH_BUFFERS] [] u8;

Mesh_Facts :: struct {
    vertex_count, index_count: s64;
    array_bytes: [draw_renderer_types.MESH_BUFFERS] s64;
    bounds: [3] float32;
    indexed, colored, transparent, repeats, dynamic: bool;
}

MESH_VERTEX_BYTES :: size_of([5] float32);

Square :: [4] [5] float32;
#assert size_of(Square) == 4 * MESH_VERTEX_BYTES;

Shader_Vertex :: struct {
    position: [3] float32;
    texcoord: [2] float32;
    normal: [3] float32;
    color: [4] u8;
}

Shader_Instance :: struct {
    transform: [4] [4] float32;
    tint: [4] u8;
}

SHADER_STAGES :: 2;
SHADER_INPUTS :: 10;
SHADER_TEXTURES :: 16;

Shader_Stage :: struct {
    words: [] u32;
    name: string;
}

Constant_Inputs :: struct {
    zero := float32.[0, 0, 0, 0];
    nothing := float32.[0, 0, 0, 1];
    forward := float32.[0, 0, 1, 0];
    along_x := float32.[1, 0, 0, 1];
    white := float32.[1, 1, 1, 1];
    identity := ([4] float32).[.[1, 0, 0, 0], .[0, 1, 0, 0], .[0, 0, 1, 0], .[0, 0, 0, 1]];
}

Shader_Facts :: struct {
    value_bytes: [SHADER_STAGES] s64;
    texture_count: s64;
    cubes: [SHADER_TEXTURES] bool;
    input_places: [SHADER_INPUTS] s64;
    vertex_reads_textures: bool;
}

Shader_Texture :: struct {
    picture_id: u64;
    sampling: Sampling;
}

Shader_Setup :: struct {
    shader_id: u64;
    first_value_byte, first_texture: s64;
}

Shader_Draws :: struct {
    vertices: [..] Shader_Vertex;
    instances: [..] Shader_Instance;
    setups: [..] Shader_Setup;
    values: [..] u8;
    textures: [..] Shader_Texture;
}

textures_of_setup :: (draws: Shader_Draws, setup: u32) -> [] Shader_Texture {
    if !setup return .[];
    first := draws.setups[setup - 1].first_texture;
    last := ifx cast(s64) setup < draws.setups.count then draws.setups[setup].first_texture else draws.textures.count;
    return array_view(draws.textures, first, last - first);
}

same_mesh_bindings :: (entry: *Batch, draws: Shader_Draws) -> bool {
    if !entry.mesh || !entry.shader_setup || entry.instanced || entry.count != 1 || entry.clear_depth return false;
    earlier := (entry - 1).*;
    prior := earlier.shader_setup;
    if !prior return false;
    earlier.shader_setup = entry.shader_setup;
    if memcmp(*earlier, entry, size_of(Batch)) return false;
    if draws.setups[prior - 1].shader_id != draws.setups[entry.shader_setup - 1].shader_id return false;
    before := textures_of_setup(draws, prior);
    after := textures_of_setup(draws, entry.shader_setup);
    return before.count == after.count && (!before.count || !memcmp(before.data, after.data, before.count * size_of(Shader_Texture)));
}

Effect :: struct {
    active: bool;
    parameters: [4] float32;
}

Clip :: struct {
    active: bool;
    left, top, right, bottom: float32;
}

same_clip :: inline (a: Clip, b: Clip) -> bool {
    return a.active == b.active && a.left == b.left && a.top == b.top && a.right == b.right && a.bottom == b.bottom;
}

Blend_Rule :: struct {
    source, destination: draw_renderer_types.BlendFactor;
    equation: draw_renderer_types.BlendEquation;
}

Window_Options :: struct {
    unsynchronized, four_samples, transparent: bool;
}

Blend :: struct {
    color := Blend_Rule.{.SRC_ALPHA, .ONE_MINUS_SRC_ALPHA, .ADD};
    alpha := Blend_Rule.{.ONE, .ONE_MINUS_SRC_ALPHA, .ADD};
}

same_blend :: inline (a: Blend, b: Blend) -> bool {
    same_rule :: inline (a: Blend_Rule, b: Blend_Rule) -> bool {
        return a.source == b.source && a.destination == b.destination && a.equation == b.equation;
    }
    return same_rule(a.color, b.color) && same_rule(a.alpha, b.alpha);
}

Sampling :: struct {
    filter: TextureFilter;
    wrap: TextureWrap;
    smaller_levels: bool;
    outside: bool;
}

Eye :: enum u8 {
    BOTH;
    LEFT;
    RIGHT;
}

part_of_eye :: (eye: Eye, width: u32) -> left: u32, width: u32 {
    if eye == .BOTH return 0, width;
    half := max(width / 2, 1);
    return ifx eye == .RIGHT then half else 0, half;
}

Batch :: struct {
    texture_id: u64;
    count: u32;
    effect: Effect;
    blend: Blend;
    clip: Clip;
    output_id: u64;
    clear: [4] u8;
    depth, clear_depth, mesh, square, instanced: bool;
    smooth, opaque, colored, edges: bool;
    sampling: Sampling;
    closed: bool;
    lines: bool;
    eye: Eye;
    mesh_arrays: u16;
    shader_setup: u32;
}

array_bit :: (buffer: draw_renderer_types.MeshBuffer) -> u16 {
    return cast(u16) (1 << cast(u16) buffer);
}

TextureFilter :: draw_renderer_types.TextureFilter;
TextureWrap :: draw_renderer_types.TextureWrap;

interleave_vertices :: (mapped: *void, arrays: Mesh_Arrays, vertex_count: s64, first: s64 = 0) {
    using draw_renderer_types.MeshBuffer;
    positions := cast(*[3] float32) arrays[POSITION].data;
    texcoords := cast(*[2] float32) arrays[TEXCOORD].data;
    vertices: [] [5] float32 = .{vertex_count, xx mapped};
    for * vertex, i: vertices {
        point := positions[first + i];
        uv := ifx arrays[TEXCOORD].count then texcoords[first + i] else .[0, 0];
        vertex.* = .[point[0], point[1], point[2], uv[0], uv[1]];
    }
}

write_values :: (first_vertex: *void, stride: s64, values_per_vertex: s64, first_value: s64, data: [] u8) {
    values: [] float32 = .{data.count / size_of(float32), xx data.data};
    vertex := cast(*float32) (cast(*u8) first_vertex + first_value / values_per_vertex * stride);
    place := first_value % values_per_vertex;
    for values {
        vertex[place] = it;
        place += 1;
        if place < values_per_vertex continue;
        place = 0;
        vertex = cast(*float32) (cast(*u8) vertex + stride);
    }
}

all_opaque :: (pixels: [] u8, format: draw_renderer_types.PixelFormat) -> bool {
    if format == {
        case .UNCOMPRESSED_R8G8B8A8;
            colors: [] [4] u8 = .{pixels.count / 4, xx pixels.data};
            for colors if it[3] != 255 return false;
            return true;
        case .COMPRESSED_DXT1_RGB; #through;
        case .COMPRESSED_ETC1_RGB; #through;
        case .COMPRESSED_ETC2_RGB; return true;
    }
    return false;
}

#scope_file

draw_renderer_types :: #import "mrknlib/renderer_types";
