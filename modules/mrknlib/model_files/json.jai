#scope_module

GLTF_NONE :: -1;

Gltf_Document :: struct @json(rename_all=camelCase) {
    asset: Gltf_Asset;
    extensions_used: [] string;
    extensions_required: [] string;
    buffers: [] Gltf_Buffer;
    buffer_views: [] Gltf_Buffer_View;
    accessors: [] Gltf_Accessor;
    nodes: [] Gltf_Node;
    meshes: [] Gltf_Mesh;
    materials: [] Gltf_Material;
    textures: [] Gltf_Texture;
    images: [] Gltf_Image;
    skins: [] Gltf_Skin;
    animations: [] Gltf_Animation;
}

Gltf_Asset :: struct {
    version: string;
}

Gltf_Buffer :: struct @json(rename_all=camelCase) {
    uri: string;
    byte_length: u32;
}

Gltf_Buffer_View :: struct @json(rename_all=camelCase) {
    buffer: s64 = GLTF_NONE;
    byte_offset: u32;
    byte_length: u32;
    byte_stride: u32;
    extensions: Gltf_View_Extensions;
}

Gltf_View_Extensions :: struct {
    EXT_meshopt_compression: *Gltf_Extension;
    KHR_meshopt_compression: *Gltf_Extension;
}

Gltf_Extension :: struct {
}

Gltf_Accessor :: struct @json(rename_all=camelCase) {
    buffer_view: s64 = GLTF_NONE;
    byte_offset: u32;
    component_type: u32;
    normalized: bool;
    count: u32;
    type: string;
    sparse: *Gltf_Sparse;
}

Gltf_Sparse :: struct {
    count: u32;
    indices: Gltf_Sparse_Part;
    values: Gltf_Sparse_Part;
}

Gltf_Sparse_Part :: struct @json(rename_all=camelCase) {
    buffer_view: s64 = GLTF_NONE;
    byte_offset: u32;
    component_type: u32;
}

Gltf_Node :: struct {
    name: string;
    mesh: s64 = GLTF_NONE;
    skin: s64 = GLTF_NONE;
    children: [] u32;
    matrix: *[16] float32;
    translation: [3] float32;
    rotation: [4] float32 = .[0, 0, 0, 1];
    scale: [3] float32 = .[1, 1, 1];
}

Gltf_Mesh :: struct {
    primitives: [] Gltf_Primitive;
}

Gltf_Primitive :: struct {
    attributes: Gltf_Attributes;
    indices: s64 = GLTF_NONE;
    material: s64 = GLTF_NONE;
    mode: u32 = GLTF_TRIANGLES;
    extensions: Gltf_Primitive_Extensions;
}

Gltf_Primitive_Extensions :: struct {
    KHR_draco_mesh_compression: *Gltf_Extension;
}

GLTF_TRIANGLES :: 4;

Gltf_Attributes :: struct {
    POSITION: s64 = GLTF_NONE;
    NORMAL: s64 = GLTF_NONE;
    TANGENT: s64 = GLTF_NONE;
    TEXCOORD_0: s64 = GLTF_NONE;
    TEXCOORD_1: s64 = GLTF_NONE;
    COLOR_0: s64 = GLTF_NONE;
    JOINTS_0: s64 = GLTF_NONE;
    JOINTS_1: s64 = GLTF_NONE;
    WEIGHTS_0: s64 = GLTF_NONE;
    WEIGHTS_1: s64 = GLTF_NONE;
}

Gltf_Material :: struct @json(rename_all=camelCase) {
    pbr_metallic_roughness: *Gltf_Surface;
    normal_texture: *Gltf_Texture_Use;
    occlusion_texture: *Gltf_Texture_Use;
    emissive_texture: *Gltf_Texture_Use;
    emissive_factor: [3] float32;
}

Gltf_Surface :: struct @json(rename_all=camelCase) {
    base_color_factor: [4] float32 = .[1, 1, 1, 1];
    base_color_texture: *Gltf_Texture_Use;
    metallic_factor: float32 = 1;
    roughness_factor: float32 = 1;
    metallic_roughness_texture: *Gltf_Texture_Use;
}

Gltf_Texture_Use :: struct @json(rename_all=camelCase) {
    index: s64 = GLTF_NONE;
    tex_coord: u32;
    extensions: Gltf_Texture_Extensions;
}

Gltf_Texture_Extensions :: struct {
    KHR_texture_transform: *Gltf_Extension;
}

Gltf_Texture :: struct {
    source: s64 = GLTF_NONE;
}

Gltf_Image :: struct @json(rename_all=camelCase) {
    uri: string;
    buffer_view: s64 = GLTF_NONE;
}

Gltf_Skin :: struct @json(rename_all=camelCase) {
    inverse_bind_matrices: s64 = GLTF_NONE;
    joints: [] u32;
}

Gltf_Animation :: struct {
    name: string;
    channels: [] Gltf_Channel;
    samplers: [] Gltf_Sampler;
}

Gltf_Channel :: struct {
    sampler: s64 = GLTF_NONE;
    target: Gltf_Target;
}

Gltf_Target :: struct {
    node: s64 = GLTF_NONE;
    path: string;
}

Gltf_Sampler :: struct {
    input: s64 = GLTF_NONE;
    output: s64 = GLTF_NONE;
    interpolation := "LINEAR";
}

read_gltf_document :: (text: string) -> Gltf_Document, error: string {
    document, error := Json.from_json(Gltf_Document, text, .{
        borrow = true,
        missing_fields_default = true,
        duplicate_keys = .LAST
    });
    if error.kind == .NONE return document, "";
    return .{}, tprint("Its glTF text is not valid, %.", Json.error_text(error));
}

#scope_file

#import "Basic";
Json :: #import "Extensions/Json";
