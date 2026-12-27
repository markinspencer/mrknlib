#scope_module

GLTF_NONE :: -1;

Gltf_Document :: struct @json(rename_all=camelCase) {
    asset: Gltf_Asset;
    extensions_used: [] string; @json(with=list)
    extensions_required: [] string; @json(with=list)
    buffers: [] Gltf_Buffer; @json(with=list)
    buffer_views: [] Gltf_Buffer_View; @json(with=list)
    accessors: [] Gltf_Accessor; @json(with=list)
    nodes: [] Gltf_Node; @json(with=list)
    meshes: [] Gltf_Mesh; @json(with=list)
    materials: [] Gltf_Material; @json(with=list)
    textures: [] Gltf_Texture; @json(with=list)
    images: [] Gltf_Image; @json(with=list)
    skins: [] Gltf_Skin; @json(with=list)
    animations: [] Gltf_Animation; @json(with=list)

    list_decode :: read_list;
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
    sparse: *Gltf_Sparse; @json(with=part)

    part_decode :: read_part;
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
    children: [] u32; @json(with=list)
    matrix: *[16] float32; @json(with=part)
    translation: [3] float32;
    rotation: [4] float32 = .[0, 0, 0, 1];
    scale: [3] float32 = .[1, 1, 1];

    list_decode :: read_list;
    part_decode :: read_part;
}

Gltf_Mesh :: struct {
    primitives: [] Gltf_Primitive; @json(with=list)

    list_decode :: read_list;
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
    pbr_metallic_roughness: *Gltf_Surface; @json(with=part)
    normal_texture: *Gltf_Texture_Use; @json(with=part)
    occlusion_texture: *Gltf_Texture_Use; @json(with=part)
    emissive_texture: *Gltf_Texture_Use; @json(with=part)
    emissive_factor: [3] float32;

    part_decode :: read_part;
}

Gltf_Surface :: struct @json(rename_all=camelCase) {
    base_color_factor: [4] float32 = .[1, 1, 1, 1];
    base_color_texture: *Gltf_Texture_Use; @json(with=part)
    metallic_factor: float32 = 1;
    roughness_factor: float32 = 1;
    metallic_roughness_texture: *Gltf_Texture_Use; @json(with=part)

    part_decode :: read_part;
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
    joints: [] u32; @json(with=list)

    list_decode :: read_list;
}

Gltf_Animation :: struct {
    name: string;
    channels: [] Gltf_Channel; @json(with=list)
    samplers: [] Gltf_Sampler; @json(with=list)

    list_decode :: read_list;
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

read_gltf_document :: (text: string, allowance: *Allowance) -> Gltf_Document, error: string {
    if text.count > MOST_MODEL_BYTES return .{}, "Its glTF text is larger than 1 GiB.";
    reader := Gltf_Reader.{allowance = allowance};
    json := *reader.json;
    Json.json_reader_init(json, text, .{
        borrow = true,
        missing_fields_default = true,
        duplicate_keys = .LAST
    });
    defer Json.json_reader_free(json);

    document: Gltf_Document;
    read := Json.json_decode(json, *document);
    if read {
        Json.json_peek(json);
        if json.pos == text.count return document, "";
        Json.json_fail(json, .SYNTAX, "unexpected data after the value");
    }
    if reader.refusal return .{}, reader.refusal;
    return .{}, tprint("Its glTF text is not valid, %.", Json.error_text(Json.json_reader_error(json)));
}

#scope_file

MOST_NODES :: 1 << 18;
FIRST_ITEMS :: 8;

Gltf_Reader :: struct {
    json: Json.Json_Reader;
    allowance: *Allowance;
    refusal: string;
}

read_list :: (json: *Json.Json_Reader, list: *[] $T) -> bool {
    items: [..] T;
    first := true;
    if !Json.json_begin_array(json) return false;
    while true {
        status := Json.json_array_next(json, *first);
        if status == .ERROR return false;
        if status == .END break;
        if !make_room(cast(*Gltf_Reader) json, *items) return false;
        item: T;
        if !Json.json_decode(json, *item) {
            Json.json_path_index(json, items.count);
            return false;
        }
        array_add(*items, item);
    }
    list.* = items;
    return true;
}

read_part :: (json: *Json.Json_Reader, part: **$T) -> bool {
    part.* = null;
    if Json.json_next_is_null(json) return Json.json_read_null(json);
    if !charge(cast(*Gltf_Reader) json, size_of(T)) return false;
    part.* = New(T);
    return Json.json_decode(json, part.*);
}

make_room :: (reader: *Gltf_Reader, items: *[..] $T) -> bool {
    #if T == Gltf_Node || T == u32 if items.count == MOST_NODES return refuse(reader, "It has more than 262,144 nodes, or as many joints or children in one list.");
    if items.count < items.allocated return true;
    capacity := max(FIRST_ITEMS, 2 * items.allocated);
    if !charge(reader, capacity * size_of(T)) return false;
    array_reserve(items, capacity);
    return true;
}

charge :: (reader: *Gltf_Reader, bytes: s64) -> bool {
    refused := spend(reader.allowance, bytes);
    return !refused || refuse(reader, refused);
}

refuse :: (reader: *Gltf_Reader, refusal: string) -> bool {
    reader.refusal = refusal;
    return Json.json_fail(*reader.json, .LIMIT, refusal);
}

#import "Basic";
Json :: #import "Extensions/Json";
