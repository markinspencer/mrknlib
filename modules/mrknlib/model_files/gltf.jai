#scope_module

load_gltf :: (file_name: string) -> Model, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    file: Gltf_File;
    defer close_gltf(*file);
    model: Model;
    error := open_gltf(*file, bytes, file_name);
    if !error model, error = gltf_model(*file);
    if !error error = adopt_model(*model);
    if error return .{}, tprint("Could not load %. %", file_name, error);

    for file.pictures {
        texture, missing := load_picture(*file, it);
        if missing logging.warn("%: images[%] is left out. %", file_name, it.image, missing);
        else model.materials[it.material].maps[it.map].texture = texture;
    }
    return model, "";
}

Gltf_File :: struct {
    name: string;
    document: Gltf_Document;
    quantized: bool;
    buffers: [] [] u8;
    parents: [] s64;
    worlds: [] Placement;
    order: [] s64;
    bones: Gltf_Bones;
    pictures: [..] Gltf_Picture;
    failed_pictures: Table(string, string);
    allocator: Allocator;
    pool: Pools.Pool;
    buffer_files: Table(string, [] u8);
    warnings: [..] string;
    allowance: Allowance;
}

Gltf_Picture :: struct {
    material: s64;
    map: MaterialMapIndex;
    image: s64;
    channel: s64;
}

GLTF_ALL_CHANNELS :: -1;

open_gltf :: (file: *Gltf_File, bytes: [] u8, file_name: string) -> error: string {
    file.name = file_name;
    file.allocator = context.allocator;
    Pools.set_allocators(*file.pool, file.allocator);
    push_allocator(.{Pools.pool_allocator_proc, *file.pool});
    file.pictures.allocator = context.allocator;
    file.failed_pictures.allocator = context.allocator;
    file.warnings.allocator = context.allocator;

    text, binary, broken := split_glb(bytes);
    if broken return broken;
    error: string;
    file.document, error = read_gltf_document(text, *file.allowance);
    if error return error;
    version := file.document.asset.version;
    if !String.begins_with(version, "2.") return tprint("It has glTF version \"%\". Only version 2 can be read.", version);
    QUANTIZATION :: "KHR_mesh_quantization";
    file.quantized = array_find(file.document.extensions_used, QUANTIZATION) || array_find(file.document.extensions_required, QUANTIZATION);

    error = open_buffers(file, binary);
    if !error error = place_nodes(file);
    if !error error = find_bones(file);
    if !error error = find_pictures(file);
    return error;
}

close_gltf :: (file: *Gltf_File) {
    for file.buffer_files array_free(it,, allocator = file.allocator);
    if file.pool.block_allocator.proc Pools.release(*file.pool);
    file.* = .{};
}

gltf_model :: (file: *Gltf_File) -> Model, error: string {
    push_allocator(file.allocator);
    meshes: [..] Mesh;
    mesh_material: [..] s64;
    model: Model;
    error := make_skeleton(file, *model);
    if !error error = add_meshes(file, *meshes, *mesh_material);
    if !error && !meshes.count error = "It has no mesh made of triangles.";
    if !error error = spend(*file.allowance, file.document.materials.count * MATERIAL_BYTES);
    model.meshes, model.mesh_material = meshes, mesh_material;
    if error {
        free_parts(*model);
        return .{}, error;
    }
    if file.bones.too_many warn(file, #run tprint("% The model stands still.", TOO_MANY_BONES));
    model.materials = make_materials(file.document);
    return model, "";
}

gltf_image :: (file: *Gltf_File, picture: Gltf_Picture) -> Image, error: string {
    stored := file.document.images[picture.image];
    source := source_of(file, stored);
    failed, reason := table_find(*file.failed_pictures, source);
    if failed return .{}, reason;
    image: Image;
    error := spend_on_pictures(*file.allowance, TEXTURE_BYTES);
    if !error image, error = stored_image(file, stored);
    if error table_add(*file.failed_pictures, source, error);
    if error || picture.channel == GLTF_ALL_CHANNELS return image, error;
    defer unload_image(image);
    channel := ifx image.format == .UNCOMPRESSED_GRAY_ALPHA then 0 else picture.channel;
    selected, refused := image_from_channel(image, channel);
    return selected, refused;
}

read_accessor :: (file: *Gltf_File, index: s64, $T: Type, count: s64, bytes_are_fractions := false) -> [] T, error: string {
    accessor, missing := accessor_at(file, index);
    if missing return .[], missing;
    if count > accessor.count return .[], tprint("accessors[%] has % elements where % are needed.", index, accessor.count, count);
    components := component_count(accessor.type);
    stored, error := stored_elements(file, accessor, components);
    if error return .[], tprint("accessors[%]: %", index, error);

    values:, error = allocate_values(*file.allowance, count * components, T);
    if error return .[], error;
    fractions := accessor.normalized || (bytes_are_fractions && is_unsigned(accessor.component_type));
    if !stored.all.data memset(values.data, 0, values.count * size_of(T));
    else for 0..count - 1 copy_element(stored.all, it, values, it, fractions);
    last := GLTF_NONE;
    for 0..stored.replaced.count - 1 {
        element := cast(s64) component_value(element_at(stored.replaced, it), stored.replaced.type, false);
        if element >= accessor.count error = tprint("accessors[%]: A sparse index points past its last element.", index);
        else if element <= last error = tprint("accessors[%]: Its sparse indices do not rise.", index);
        if error || element >= count break;
        copy_element(stored.replacements, it, values, element, fractions);
        last = element;
    }
    #if T == float32 {
        if !error for values if !Math.is_finite(it) {
            error = tprint("accessors[%]: Element % is not a finite number.", index, it_index / components);
            break;
        }
    }
    if !error return values, "";
    array_free(values);
    return .[], error;
}

accessor_at :: (file: *Gltf_File, index: s64) -> Gltf_Accessor, error: string {
    accessors := file.document.accessors;
    if index < 0 || index >= accessors.count return .{}, tprint("It uses the accessor %, but there are only %.", index, accessors.count);
    return accessors[index], "";
}

read_attribute :: (file: *Gltf_File, index: s64, count: s64, types: ..string, bytes_are_fractions := true) -> [] float32, error: string {
    if index == GLTF_NONE return .[], "";
    accessor, missing := accessor_at(file, index);
    if missing return .[], missing;
    if !array_find(types, accessor.type) {
        warn(file, "Normals, tangents, texture coordinates, colors and weights of an unusual type are left out.");
        return .[], "";
    }
    values, error := read_accessor(file, index, float32, count, bytes_are_fractions = bytes_are_fractions);
    return values, error;
}

local_transform :: (node: Gltf_Node) -> Transform {
    if node.matrix {
        translation, rotation, scale := matrix_decompose(stored_matrix(node));
        return .{translation, rotation, scale};
    }
    t, r, s := node.translation, unit_rotation(node.rotation), node.scale;
    return .{.{t[0], t[1], t[2]}, r, .{s[0], s[1], s[2]}};
}

local_placement :: (node: Gltf_Node) -> Placement {
    placed := placement_of(local_transform(node));
    if node.matrix placed.world = stored_matrix(node);
    return placed;
}

stored_matrix :: (node: Gltf_Node) -> Matrix {
    return transpose((cast(*Matrix) node.matrix).*);
}

warn :: (file: *Gltf_File, $text: string) {
    for file.warnings if it == text return;
    array_add(*file.warnings, text);
    logging.warn("%: %", file.name, text);
}

is_unsigned :: (type: u32) -> bool {
    return type == UNSIGNED_BYTE || type == UNSIGNED_SHORT || type == UNSIGNED_INT;
}

#scope_file

#import "Basic";
#import "Hash_Table";
Base64 :: #import "Base64";
Math :: #import "Math";
Pools :: #import "Pool";
String :: #import "String";

MOST_ELEMENTS :: 1 << 28;
MAPS_WITH_PICTURES :: 6;
NODE_BYTES :: size_of(Placement) + size_of(Matrix) + 8 * size_of(s64);

GLB_HEADER_BYTES :: 12;
CHUNK_HEADER_BYTES :: 8;
JSON_CHUNK :: 0x4E4F534A;
BINARY_CHUNK :: 0x004E4942;

number_at :: (bytes: [] u8, offset: s64) -> s64 {
    number: u32;
    memcpy(*number, *bytes[offset], size_of(u32));
    return number;
}

split_glb :: (bytes: [] u8) -> text: string, binary: [] u8, error: string {
    if !String.begins_with(cast(string) bytes, "glTF") return cast(string) bytes, .[], "";
    if bytes.count < GLB_HEADER_BYTES return "", .[], "It is cut off inside the GLB header.";
    version := number_at(bytes, 4);
    if version != 2 return "", .[], tprint("It has GLB version %. Only version 2 can be read.", version);
    length := number_at(bytes, 8);
    if length < GLB_HEADER_BYTES || length > bytes.count {
        return "", .[], tprint("Its GLB header promises % bytes, but it has %.", length, bytes.count);
    }

    text: string;
    binary: [] u8;
    rest := array_view(bytes, GLB_HEADER_BYTES, length - GLB_HEADER_BYTES);
    while rest {
        if rest.count < CHUNK_HEADER_BYTES || number_at(rest, 0) > rest.count - CHUNK_HEADER_BYTES {
            return "", .[], tprint("The GLB chunk at byte % reaches past the end.", length - rest.count);
        }
        chunk := array_view(rest, CHUNK_HEADER_BYTES, number_at(rest, 0));
        kind := number_at(rest, 4);
        if kind == JSON_CHUNK && !text text = String.trim_right(cast(string) chunk, "\0");
        if kind == BINARY_CHUNK && !binary binary = chunk;
        rest = array_view(rest, CHUNK_HEADER_BYTES + chunk.count);
    }
    if !text return "", .[], "It has no GLB chunk with glTF text.";
    return text, binary, "";
}

open_buffers :: (file: *Gltf_File, binary: [] u8) -> error: string {
    buffers := file.document.buffers;
    file.buffers = NewArray(buffers.count, [] u8);
    for buffer, i: buffers {
        data := ifx i == 0 then binary else .[];
        error: string;
        if is_data_uri(buffer.uri) {
            data, error = decode_data_uri(buffer.uri);
            if !error error = spend(*file.allowance, data.count);
        } else if buffer.uri data, error = buffer_file(file, percent_decoded(buffer.uri));
        if error return tprint("buffers[%]: %", i, error);
        file.buffers[i] = array_view(data, 0, min(data.count, cast(s64) buffer.byte_length));
    }
    return "";
}

buffer_file :: (file: *Gltf_File, name: string) -> [] u8, error: string {
    path, error := path_beside(file.name, name);
    if error return .[], error;
    loaded, data := table_find(*file.buffer_files, path);
    if loaded return data, "";
    data, error = read_file_data(path,, allocator = file.allocator);
    if error return .[], error;
    table_add(*file.buffer_files, path, data);
    return data, spend(*file.allowance, data.count);
}

is_data_uri :: (uri: string) -> bool {
    return String.begins_with(uri, "data:");
}

decode_data_uri :: (uri: string) -> [] u8, error: string {
    found, header, text := String.split_from_left(uri, #char ",");
    if !found || !String.ends_with(header, ";base64") return .[], "Its data: text is not Base64.";
    decoded, ok := Base64.base64_decode(text);
    if !ok return .[], "Its data: text has a character outside the Base64 alphabet or is cut off.";
    return cast([] u8) decoded, "";
}

percent_decoded :: (uri: string) -> string {
    name := talloc_string(uri.count);
    name.count = 0;
    i := 0;
    while i < uri.count {
        byte := uri[i];
        if byte == #char "%" && i + 2 < uri.count {
            value, ok, rest := string_to_int(String.slice(uri, i + 1, 2), base = 16, T = u8);
            if ok && !rest {
                byte = value;
                i += 2;
            }
        }
        name.data[name.count] = byte;
        name.count += 1;
        i += 1;
    }
    return name;
}

place_nodes :: (file: *Gltf_File) -> error: string {
    nodes := file.document.nodes;
    error := spend(*file.allowance, nodes.count * NODE_BYTES);
    if error return error;
    file.worlds = NewArray(nodes.count, Placement);
    file.parents = NewArray(nodes.count, s64);
    for * file.parents it.* = GLTF_NONE;
    for node, i: nodes for child: node.children {
        if child >= nodes.count return tprint("nodes[%] has the child %, but there are only % nodes.", i, child, nodes.count);
        if file.parents[child] != GLTF_NONE return tprint("nodes[%] is a child more than once.", child);
        file.parents[child] = i;
    }

    placed: [..] s64;
    array_reserve(*placed, nodes.count);
    for file.parents if it == GLTF_NONE array_add(*placed, it_index);
    next := 0;
    while next < placed.count {
        index := placed[next];
        next += 1;
        parent := file.parents[index];
        local := local_placement(nodes[index]);
        file.worlds[index] = ifx parent == GLTF_NONE then local else placed_below(file.worlds[parent], local);
        for nodes[index].children array_add(*placed, it);
    }
    file.order = placed;
    if placed.count < nodes.count return "Some of its nodes are children of themselves.";
    return "";
}

find_pictures :: (file: *Gltf_File) -> error: string {
    Use :: struct {
        map: MaterialMapIndex;
        texture: *Gltf_Texture_Use;
        channel: s64 = GLTF_ALL_CHANNELS;
    }
    GREEN :: 1;
    BLUE :: 2;
    textures, images, materials := file.document.textures, file.document.images, file.document.materials;
    error := spend(*file.allowance, MAPS_WITH_PICTURES * materials.count * size_of(Gltf_Picture));
    if error return error;
    array_reserve(*file.pictures, MAPS_WITH_PICTURES * materials.count);
    for material, i: materials {
        surface := material.pbr_metallic_roughness;
        if !surface continue;
        uses: [MAPS_WITH_PICTURES] Use = .[
            .{.ALBEDO, surface.base_color_texture, GLTF_ALL_CHANNELS},
            .{.ROUGHNESS, surface.metallic_roughness_texture, GREEN},
            .{.METALNESS, surface.metallic_roughness_texture, BLUE},
            .{.NORMAL, material.normal_texture, GLTF_ALL_CHANNELS},
            .{.OCCLUSION, material.occlusion_texture, GLTF_ALL_CHANNELS},
            .{.EMISSION, material.emissive_texture, GLTF_ALL_CHANNELS},
        ];
        for uses {
            if !it.texture continue;
            index := it.texture.index;
            if index < 0 || index >= textures.count return tprint("materials[%] uses the texture %, but there are only %.", i, index, textures.count);
            source := textures[index].source;
            if source == GLTF_NONE {
                warn(file, "Textures without a PNG or JPEG picture are left out.");
                continue;
            }
            if source < 0 || source >= images.count return tprint("textures[%] uses the image %, but there are only %.", index, source, images.count);
            if it.texture.extensions.KHR_texture_transform warn(file, "KHR_texture_transform is ignored. Textures that need it look wrong.");
            if it.texture.tex_coord != 0 warn(file, "All textures use the first set of texture coordinates. Textures that need another one look wrong.");
            array_add(*file.pictures, .{i + 1, it.map, source, it.channel});
        }
    }
    return "";
}

source_of :: (file: *Gltf_File, stored: Gltf_Image) -> string {
    if stored.uri && !is_data_uri(stored.uri) return stored.uri;
    bytes, broken := cast([] u8) stored.uri, "";
    if !bytes bytes, broken = view_bytes(file, stored.buffer_view);
    return ifx broken then broken else tprint("% %", bytes.data, bytes.count);
}

stored_image :: (file: *Gltf_File, stored: Gltf_Image) -> Image, error: string {
    if is_data_uri(stored.uri) {
        bytes, undecoded := decode_data_uri(stored.uri);
        if undecoded return .{}, undecoded;
        defer array_free(bytes);
        return decode_picture(*file.allowance, bytes);
    }
    if stored.uri return picture_beside(*file.allowance, file.name, percent_decoded(stored.uri));
    if stored.buffer_view == GLTF_NONE return .{}, "It has neither a file name nor bytes in the file.";
    bytes, broken := view_bytes(file, stored.buffer_view);
    if broken return .{}, broken;
    return decode_picture(*file.allowance, bytes);
}

load_picture :: (file: *Gltf_File, picture: Gltf_Picture) -> Texture2D, error: string {
    image, error := gltf_image(file, picture);
    if error return .{}, error;
    defer unload_image(image);
    texture, refused := upload_image(image);
    return texture, refused;
}

make_materials :: (document: Gltf_Document) -> [] Material {
    materials := NewArray(document.materials.count + 1, Material);
    for * materials it.* = load_material_default();
    for source, i: document.materials {
        surface := source.pbr_metallic_roughness;
        if !surface continue;
        maps := materials[i + 1].maps;
        color := surface.base_color_factor;
        maps[MaterialMapIndex.ALBEDO].color = color_from_normalized(.{color[0], color[1], color[2], color[3]});
        if surface.metallic_roughness_texture {
            maps[MaterialMapIndex.ROUGHNESS].value = surface.roughness_factor;
            maps[MaterialMapIndex.METALNESS].value = surface.metallic_factor;
        }
        if source.emissive_texture {
            glow := source.emissive_factor;
            maps[MaterialMapIndex.EMISSION].color = color_from_normalized(.{glow[0], glow[1], glow[2], 1});
        }
    }
    return materials;
}

add_meshes :: (file: *Gltf_File, meshes: *[..] Mesh, mesh_material: *[..] s64) -> error: string {
    parts := 0;
    for node, n: file.document.nodes {
        if node.mesh == GLTF_NONE continue;
        if node.mesh < 0 || node.mesh >= file.document.meshes.count {
            return tprint("nodes[%] uses the mesh %, but there are only %.", n, node.mesh, file.document.meshes.count);
        }
        if node.skin < GLTF_NONE || node.skin >= file.document.skins.count {
            return tprint("nodes[%] uses the skin %, but there are only %.", n, node.skin, file.document.skins.count);
        }
        parts += file.document.meshes[node.mesh].primitives.count;
    }
    refused := spend(*file.allowance, parts * (size_of(Mesh) + size_of(s64)));
    if refused return refused;
    array_reserve(meshes, parts);
    array_reserve(mesh_material, parts);

    for node, n: file.document.nodes {
        if node.mesh == GLTF_NONE continue;
        for primitive, p: file.document.meshes[node.mesh].primitives {
            mesh: Mesh;
            error := read_primitive(file, primitive, *mesh);
            if !error && mesh.triangle_count {
                place: Matrix;
                place, error = hang_on_bones(file, n, primitive.attributes, *mesh);
                if !error error = place_mesh(file, *mesh, place);
            }
            if error {
                free_mesh_arrays(*mesh);
                return tprint("meshes[%].primitives[%]: %", node.mesh, p, error);
            }
            if !mesh.triangle_count continue;
            array_add(meshes, mesh);
            array_add(mesh_material, primitive.material + 1);
        }
    }
    return "";
}

read_primitive :: (file: *Gltf_File, primitive: Gltf_Primitive, mesh: *Mesh) -> error: string {
    if primitive.extensions.KHR_draco_mesh_compression return "Draco compression is not supported.";
    if primitive.material < GLTF_NONE || primitive.material >= file.document.materials.count {
        return tprint("It uses the material %, but there are only %.", primitive.material, file.document.materials.count);
    }
    using primitive.attributes;
    if primitive.mode != GLTF_TRIANGLES || POSITION == GLTF_NONE {
        warn(file, "Parts that are not lists of triangles are left out.");
        return "";
    }

    positions, error := accessor_at(file, POSITION);
    if error return error;
    if positions.type != "VEC3" return "Its positions are not VEC3.";
    vertex_count: s64 = positions.count;
    corners := vertex_count;
    if primitive.indices != GLTF_NONE {
        indices:, error = accessor_at(file, primitive.indices);
        if error return error;
        if indices.type != "SCALAR" || !is_unsigned(indices.component_type) return "Its indices are not whole numbers without a sign.";
        corners = indices.count;
    }
    triangle_count := corners / 3;
    if !triangle_count || !vertex_count {
        warn(file, "Parts without a whole triangle are left out.");
        return "";
    }
    if primitive.indices == GLTF_NONE vertex_count = 3 * triangle_count;

    mesh.vertex_count = vertex_count;
    mesh.vertices, error = read_accessor(file, POSITION, float32, vertex_count);
    if !error mesh.normals, error = read_attribute(file, NORMAL, vertex_count, "VEC3");
    if !error mesh.tangents, error = read_attribute(file, TANGENT, vertex_count, "VEC4");
    if !error mesh.texcoords, error = read_attribute(file, TEXCOORD_0, vertex_count, "VEC2", bytes_are_fractions = !file.quantized);
    if !error mesh.texcoords2, error = read_attribute(file, TEXCOORD_1, vertex_count, "VEC2", bytes_are_fractions = !file.quantized);
    if !error mesh.colors, error = read_colors(file, COLOR_0, vertex_count);
    if error return error;
    if primitive.indices != GLTF_NONE {
        mesh.indices, error = read_accessor(file, primitive.indices, u32, 3 * triangle_count);
        if error return error;
        for mesh.indices if it >= vertex_count return tprint("Index % points to the vertex %, but there are only %.", it_index, it, vertex_count);
    }
    mesh.triangle_count = triangle_count;
    return "";
}

read_colors :: (file: *Gltf_File, index: s64, count: s64) -> [] u8, error: string {
    channels, error := read_attribute(file, index, count, "VEC3", "VEC4");
    if error || !channels return .[], error;
    defer array_free(channels);
    colors:, error = allocate_values(*file.allowance, 4 * count, u8);
    if error return .[], error;
    width := channels.count / count;
    for 0..count - 1 {
        color := array_view(channels, it * width, width);
        (cast(*Color) *colors[4 * it]).* = color_from_normalized(.{color[0], color[1], color[2], ifx width == 4 then color[3] else 1});
    }
    return colors, "";
}

place_mesh :: (file: *Gltf_File, mesh: *Mesh, world: Matrix) -> error: string {
    x := Vector3.{world._11, world._21, world._31};
    y := Vector3.{world._12, world._22, world._32};
    z := Vector3.{world._13, world._23, world._33};
    side: float32 = ifx dot(x, cross(y, z)) < 0 then -1 else 1;
    normal_x, normal_y, normal_z := side * cross(y, z), side * cross(z, x), side * cross(x, y);

    for * as_vectors(mesh.vertices, Vector3) it.* = vector3_transform(it.*, world);
    for * as_vectors(mesh.normals, Vector3) it.* = normalize(it.x * normal_x + it.y * normal_y + it.z * normal_z);
    for * as_vectors(mesh.tangents, Vector4) {
        direction := normalize(it.x * x + it.y * y + it.z * z);
        it.* = .{direction.x, direction.y, direction.z, side * it.w};
    }
    if side > 0 return "";
    if !mesh.indices {
        error: string;
        mesh.indices, error = allocate_values(*file.allowance, mesh.vertex_count, u32);
        if error return error;
        for * mesh.indices it.* = xx it_index;
    }
    for 0..mesh.triangle_count - 1 swap(*mesh.indices[3 * it + 1], *mesh.indices[3 * it + 2]);
    return "";
}

as_vectors :: (values: [] float32, $T: Type) -> [] T {
    return .{values.count * size_of(float32) / size_of(T), xx values.data};
}

Elements :: struct {
    data: *u8;
    count: s64;
    stride: s64;
    type: u32;
    components: s64;
}

Stored_Elements :: struct {
    all: Elements;
    replaced: Elements;
    replacements: Elements;
}

stored_elements :: (file: *Gltf_File, accessor: Gltf_Accessor, components: s64) -> Stored_Elements, error: string {
    stored: Stored_Elements;
    error: string;
    if !components return stored, tprint("Its type \"%\" is not supported.", accessor.type);
    if accessor.buffer_view != GLTF_NONE {
        stored.all, error = elements_in(file, accessor.buffer_view, accessor.byte_offset, accessor.count, accessor.component_type, components);
        if error return stored, error;
    }
    if !accessor.sparse return stored, "";
    count, indices, values := accessor.sparse.count, accessor.sparse.indices, accessor.sparse.values;
    if !is_unsigned(indices.component_type) return stored, "Its sparse indices are not whole numbers without a sign.";
    stored.replaced, error = elements_in(file, indices.buffer_view, indices.byte_offset, count, indices.component_type, 1);
    if error return stored, error;
    stored.replacements, error = elements_in(file, values.buffer_view, values.byte_offset, count, accessor.component_type, components);
    return stored, error;
}

elements_in :: (file: *Gltf_File, view: s64, offset: s64, count: s64, type: u32, components: s64) -> Elements, error: string {
    size := components * component_size(type);
    if !size return .{}, tprint("Its component type % is not supported.", type);
    if count > MOST_ELEMENTS return .{}, "It has too many elements.";
    bytes, error := view_bytes(file, view);
    if error return .{}, error;
    stride: s64 = file.document.buffer_views[view].byte_stride;
    if !stride stride = size;
    if count && offset + stride * (count - 1) + size > bytes.count return .{}, tprint("It reaches past the end of bufferViews[%].", view);
    return .{bytes.data + offset, count, stride, type, components}, "";
}

view_bytes :: (file: *Gltf_File, index: s64) -> [] u8, error: string {
    views := file.document.buffer_views;
    if index < 0 || index >= views.count return .[], tprint("It uses the buffer view %, but there are only %.", index, views.count);
    view := views[index];
    if view.buffer < 0 || view.buffer >= file.buffers.count {
        return .[], tprint("bufferViews[%] uses the buffer %, but there are only %.", index, view.buffer, file.buffers.count);
    }
    buffer := file.buffers[view.buffer];
    if cast(s64) view.byte_offset + view.byte_length > buffer.count {
        if view.extensions.EXT_meshopt_compression || view.extensions.KHR_meshopt_compression return .[], "Meshopt compression is not supported.";
        return .[], tprint("bufferViews[%] reaches past the end of buffers[%], which has % bytes.", index, view.buffer, buffer.count);
    }
    return array_view(buffer, view.byte_offset, view.byte_length), "";
}

element_at :: (elements: Elements, index: s64) -> *u8 {
    return elements.data + index * elements.stride;
}

copy_element :: (from: Elements, index: s64, to: [] $T, target: s64, fractions: bool) {
    at := element_at(from, index);
    size := component_size(from.type);
    for 0..from.components - 1 {
        to[target * from.components + it] = cast(T) component_value(at + it * size, from.type, fractions);
    }
}

BYTE           :: 5120;
UNSIGNED_BYTE  :: 5121;
SHORT          :: 5122;
UNSIGNED_SHORT :: 5123;
UNSIGNED_INT   :: 5125;
FLOAT          :: 5126;

component_value :: (at: *u8, type: u32, fractions: bool) -> float64 {
    value, largest: float64;
    if type == {
        case BYTE;           value, largest = (cast(*s8) at).*, 0x7f;
        case UNSIGNED_BYTE;  value, largest = at.*, 0xff;
        case SHORT;          value, largest = (cast(*s16) at).*, 0x7fff;
        case UNSIGNED_SHORT; value, largest = (cast(*u16) at).*, 0xffff;
        case UNSIGNED_INT;   return cast(float64) (cast(*u32) at).*;
        case FLOAT;          return (cast(*float32) at).*;
    }
    return ifx fractions then max(value / largest, -1.0) else value;
}

component_size :: (type: u32) -> s64 {
    if type == {
        case BYTE; #through;
        case UNSIGNED_BYTE;  return 1;
        case SHORT; #through;
        case UNSIGNED_SHORT; return 2;
        case UNSIGNED_INT; #through;
        case FLOAT;          return 4;
    }
    return 0;
}

component_count :: (type: string) -> s64 {
    if type == {
        case "SCALAR"; return 1;
        case "VEC2";   return 2;
        case "VEC3";   return 3;
        case "VEC4";   return 4;
        case "MAT4";   return 16;
    }
    return 0;
}
