#scope_module

load_m3d :: (file_name: string) -> Model, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    file: M3d_File;
    defer close_m3d(*file);
    model: Model;
    error := open_m3d(*file, bytes, file_name);
    if !error model, error = m3d_model(*file);
    if !error error = adopt_model(*model);
    if error return .{}, tprint("Could not load %. %", file_name, error);

    show_pictures(*file, model.materials);
    return model, "";
}

M3d_File :: struct {
    name: string;
    names: [] u8;
    scale: float32;
    sizes: M3d_Sizes;
    parts: [..] M3d_Part;
    colors: [] Color;
    texcoords: [] Vector2;
    vertices: [..] M3d_Vertex;
    bones: [] M3d_Bone;
    skins: [] M3d_Skin;
    too_many_bones: bool;
    materials: [..] M3d_Reader;
    material_numbers: Table(string, s32);
    pictures: [..] M3d_Picture;
    picture_numbers: Table(string, s64);
    stored_pictures: Table(string, [] u8);
    unpacked: [] u8;
    allocator: Allocator;
    pool: Pools.Pool;
    allowance: Allowance;
}

M3d_Sizes :: struct {
    coordinate: s64;
    vertex: s64;
    name: s64;
    color: s64;
    texcoord: s64;
    bone: s64;
    weights: s64;
    skin: s64;
    changes: s64;
    block: s64;
    voxel: s64;
}

M3d_Part :: struct {
    name: string;
    content: [] u8;
}

M3d_Vertex :: struct {
    place: Vector4;
    color: Color;
    skin: s32 = M3D_NONE;
}

M3d_Face :: struct {
    material: s32;
    corners: [3] M3d_Corner;
}

M3d_Corner :: struct {
    vertex: s32 = M3D_NONE;
    texcoord: s32 = M3D_NONE;
    normal: s32 = M3D_NONE;
}

M3d_Picture :: struct {
    name: string;
    uses: [..] M3d_Picture_Use;
}

M3d_Picture_Use :: struct {
    material: s64;
    map: MaterialMapIndex;
}

M3d_Reader :: struct {
    rest: [] u8;
    cut: bool;
}

M3D_NONE :: -1;

open_m3d :: (file: *M3d_File, bytes: [] u8, file_name: string) -> error: string {
    file.name = file_name;
    file.allocator = context.allocator;
    Pools.set_allocators(*file.pool, file.allocator);
    push_allocator(m3d_pool(file));
    file.parts.allocator = context.allocator;
    file.vertices.allocator = context.allocator;
    file.materials.allocator = context.allocator;
    file.material_numbers.allocator = context.allocator;
    file.pictures.allocator = context.allocator;
    file.picture_numbers.allocator = context.allocator;
    file.stored_pictures.allocator = context.allocator;

    content, error := unpack(file, bytes);
    if !error error = read_header(file, *content);
    if !error error = find_parts(file, content);
    if !error error = read_colors(file);
    if !error error = read_vertices(file);
    if !error error = read_m3d_skeleton(file);
    return error;
}

close_m3d :: (file: *M3d_File) {
    array_free(file.unpacked,, allocator = file.allocator);
    if file.pool.block_allocator.proc Pools.release(*file.pool);
    file.* = .{};
}

m3d_model :: (file: *M3d_File) -> Model, error: string {
    faces, error := read_faces(file);
    push_allocator(file.allocator);
    model: Model;
    if !error error = make_m3d_skeleton(file, *model);
    if !error error = add_meshes(file, faces, *model);
    if !error error = add_materials(file, *model);
    if error {
        for model.materials unload_material(it);
        array_free(model.materials);
        free_parts(*model);
        return .{}, error;
    }
    if file.too_many_bones logging.warn("%: % The model stands still.", file.name, TOO_MANY_M3D_BONES);
    for M3d_Left_Out.[.{"SHPE", "mathematical shapes"}, .{"PROC", "calculated surfaces"}] if first_m3d_part(file, it.part) {
        logging.warn("%: Its % are left out.", file.name, it.meaning);
    }
    return model, "";
}

m3d_image :: (file: *M3d_File, name: string) -> Image, error: string {
    image: Image;
    error := spend_on_pictures(*file.allowance, TEXTURE_BYTES);
    if error return image, error;
    stored, bytes := table_find(*file.stored_pictures, name);
    if stored image, error = decode_picture(*file.allowance, bytes);
    else image, error = picture_beside(*file.allowance, file.name, file_name_of_picture(file, name));
    return image, error;
}

m3d_pool :: (file: *M3d_File) -> Allocator {
    return .{Pools.pool_allocator_proc, *file.pool};
}

first_m3d_part :: (file: *M3d_File, name: string) -> found: bool, M3d_Reader {
    for file.parts if it.name == name return true, .{rest = it.content};
    return false, .{};
}

read_m3d :: (reader: *M3d_Reader, $T: Type) -> T {
    value: T;
    if reader.rest.count < size_of(T) {
        reader.* = .{cut = true};
        return value;
    }
    memcpy(*value, reader.rest.data, size_of(T));
    reader.rest = array_view(reader.rest, size_of(T));
    return value;
}

read_m3d_count :: (reader: *M3d_Reader, size: s64) -> s64 {
    if size == {
        case 1; return read_m3d(reader, u8);
        case 2; return read_m3d(reader, u16);
        case 4; return read_m3d(reader, u32);
    }
    return 0;
}

read_m3d_index :: (reader: *M3d_Reader, size: s64) -> s32 {
    if !size return M3D_NONE;
    number := read_m3d_count(reader, size);
    values := 1 << (8 * size);
    is_negative := number >= ifx size == size_of(u32) then values / 2 else values - 2;
    return xx ifx is_negative then number - values else number;
}

read_m3d_name :: (file: *M3d_File, reader: *M3d_Reader) -> string, error: string {
    offset := read_m3d_count(reader, file.sizes.name);
    if !offset return "", "";
    if offset >= file.names.count return "", tprint("One of its names starts at byte % of the names, but they have only %.", offset, file.names.count);
    name := cast(string) array_view(file.names, offset);
    name.count = String.find_index_from_left(name, 0);
    if name.count < 0 return "", "One of its names has no end.";
    error := spend(*file.allowance, name.count);
    if !error error = spend_steps(*file.allowance, name.count * STEPS_PER_LETTER);
    return name, error;
}

read_m3d_color :: (file: *M3d_File, reader: *M3d_Reader) -> Color, error: string {
    if file.sizes.color == size_of(Color) return read_m3d(reader, Color), "";
    number := read_m3d_count(reader, file.sizes.color);
    if !file.colors return BLANK, "";
    if number >= file.colors.count return BLANK, not_there("color", number, file.colors.count);
    return file.colors[number], "";
}

not_there :: (thing: string, number: s64, count: s64) -> string {
    return tprint("It uses the % %, but there are only %.", thing, number, count);
}

cut_off :: (part: string) -> string {
    return tprint("Its part \"%\" is cut off.", part);
}

#scope_file

#import "Basic";
#import "Hash_Table";
Deflate :: #import "Extensions/Deflate";
Math :: #import "Math";
Pools :: #import "Pool";
String :: #import "String";

PART_HEADER_BYTES :: 8;
MAPS_OF_A_MATERIAL :: 12;
BONES_OF_A_VERTEX :: 4;
STEPS_PER_LETTER :: 2;

M3d_Left_Out :: struct {
    part: string;
    meaning: string;
}

DIFFUSE_COLOR      :: 0;
AMBIENT_COLOR      :: 1;
SPECULAR_COLOR     :: 2;
SPECULAR_POWER     :: 3;
EMISSION_COLOR     :: 4;
TRANSMISSION_COLOR :: 5;
BUMP_STRENGTH      :: 6;
OPACITY            :: 7;
LIGHT_MODEL        :: 8;
ROUGHNESS          :: 64;
METALNESS          :: 65;
SHEEN              :: 66;
REFRACTION         :: 67;
THICKNESS          :: 68;
PICTURE_OF         :: 128;

unpack :: (file: *M3d_File, bytes: [] u8) -> content: [] u8, error: string {
    if String.begins_with(cast(string) bytes, "3dmo") return .[], "It is the text form of M3D. Only the binary form can be read.";
    if !String.begins_with(cast(string) bytes, "3DMO") return .[], "It is not an M3D file.";
    if bytes.count < PART_HEADER_BYTES return .[], "It is cut off inside the header.";
    length := number_at(bytes, 4);
    if length < PART_HEADER_BYTES || length > bytes.count return .[], tprint("Its header promises % bytes, but it has %.", length, bytes.count);
    content := array_view(bytes, PART_HEADER_BYTES, length - PART_HEADER_BYTES);
    if String.begins_with(cast(string) content, "PRVW") {
        _, error := take_part(*content);
        if error return .[], error;
    }
    if String.begins_with(cast(string) content, "HEAD") return content, "";

    failure: Deflate.Deflate_Error;
    file.unpacked, failure = Deflate.inflate(content, .ZLIB, .{max_output = file.allowance.bytes, ignore_trailing = true},, allocator = file.allocator);
    if failure.kind != .NONE return .[], tprint("Its compressed content is damaged: %.", failure.message);
    return file.unpacked, spend(*file.allowance, file.unpacked.count);
}

take_part :: (rest: *[] u8) -> M3d_Part, error: string {
    if rest.count < PART_HEADER_BYTES return .{}, "It is cut off before its end.";
    name, length := cast(string) array_view(rest.*, 0, 4), number_at(rest.*, 4);
    if length < PART_HEADER_BYTES || length > rest.count return .{}, tprint("Its part \"%\" promises % bytes, but only % are left.", name, length, rest.count);
    content := array_view(rest.*, PART_HEADER_BYTES, length - PART_HEADER_BYTES);
    rest.* = array_view(rest.*, length);
    return .{name, content}, "";
}

read_header :: (file: *M3d_File, content: *[] u8) -> error: string {
    header, error := take_part(content);
    if error return error;
    if header.name != "HEAD" return "Its header is missing.";
    reader := M3d_Reader.{rest = header.content};
    file.scale = read_m3d(*reader, float32);
    types := read_m3d(*reader, u32);
    if reader.cut return cut_off("HEAD");
    if !Math.is_finite(file.scale) return "Its scale is not a finite number.";
    if file.scale <= 0 file.scale = 1;
    file.names = reader.rest;

    size_at :: (types: u32, place: u32) -> s64 { return 1 << ((types >> (2 * place)) & 3); }
    size_or_none_at :: (types: u32, place: u32) -> s64 {
        size := size_at(types, place);
        return ifx size == 8 then 0 else size;
    }
    file.sizes = .{
        coordinate = size_at(types, 0),
        vertex = size_or_none_at(types, 1),
        name = size_or_none_at(types, 2),
        color = size_or_none_at(types, 3),
        texcoord = size_or_none_at(types, 4),
        bone = size_or_none_at(types, 5),
        weights = size_at(types, 6),
        skin = size_or_none_at(types, 7),
        changes = size_or_none_at(types, 8),
        block = size_or_none_at(types, 11),
        voxel = size_or_none_at(types, 12),
    };
    if !file.sizes.vertex || !file.sizes.name || file.sizes.voxel == 4 return "Its header names a size that M3D does not have.";
    return "";
}

find_parts :: (file: *M3d_File, content: [] u8) -> error: string {
    rest := content;
    while !String.begins_with(cast(string) rest, "OMD3") {
        part, error := take_part(*rest);
        if !error error = spend(*file.allowance, size_of(M3d_Part));
        if error return error;
        array_add(*file.parts, part);
        if part.name != "ASET" continue;
        reader := M3d_Reader.{rest = part.content};
        name:, error = read_m3d_name(file, *reader);
        if error return error;
        if !table_contains(*file.stored_pictures, name) table_add(*file.stored_pictures, name, reader.rest);
    }
    return "";
}

read_colors :: (file: *M3d_File) -> error: string {
    _, reader := first_m3d_part(file, "CMAP");
    error: string;
    file.colors, error = allocate_values(*file.allowance, reader.rest.count / size_of(Color), Color);
    for * file.colors it.* = read_m3d(*reader, Color);
    return error;
}

read_vertices :: (file: *M3d_File) -> error: string {
    _, reader := first_m3d_part(file, "VRTS");
    sizes := file.sizes;
    count := reader.rest.count / (4 * sizes.coordinate + sizes.color + sizes.skin);
    error := spend(*file.allowance, count * size_of(M3d_Vertex));
    if error return error;
    array_reserve(*file.vertices, count);
    for 0..count - 1 {
        vertex: M3d_Vertex;
        for * vertex.place.component it.* = read_coordinate(*reader, sizes.coordinate);
        vertex.color, error = read_m3d_color(file, *reader);
        vertex.skin = read_m3d_index(*reader, sizes.skin);
        for vertex.place.component if !Math.is_finite(it * file.scale) error = "Its place is not a finite number.";
        if error return tprint("vertices[%]: %", it, error);
        array_add(*file.vertices, vertex);
    }
    return "";
}

read_coordinate :: (reader: *M3d_Reader, size: s64) -> float32 {
    if size == {
        case 1; return read_m3d(reader, s8) / 127.0;
        case 2; return read_m3d(reader, s16) / 32767.0;
        case 4; return read_m3d(reader, float32);
    }
    return cast(float32) read_m3d(reader, float64);
}

read_texcoords :: (file: *M3d_File) -> error: string {
    _, reader := first_m3d_part(file, "TMAP");
    size, error := file.sizes.coordinate, "";
    file.texcoords, error = allocate_values(*file.allowance, reader.rest.count / (2 * size), Vector2);
    for * file.texcoords {
        it.x = read_texcoord(*reader, size);
        it.y = 1 - read_texcoord(*reader, size);
        if !Math.is_finite(it.x) || !Math.is_finite(it.y) return tprint("Its texture coordinates % are not finite numbers.", it_index);
    }
    return error;
}

read_texcoord :: (reader: *M3d_Reader, size: s64) -> float32 {
    if size == {
        case 1; return read_m3d(reader, u8) / 255.0;
        case 2; return read_m3d(reader, u16) / 65535.0;
    }
    return read_coordinate(reader, size);
}

read_faces :: (file: *M3d_File) -> [] M3d_Face, error: string {
    push_allocator(m3d_pool(file));
    faces: [..] M3d_Face;
    error := read_texcoords(file);
    if !error error = find_materials(file);
    if error return .[], error;
    missing_materials := 0;
    for file.parts if it.name == "MESH" {
        error = read_triangles(file, it.content, *faces, *missing_materials);
        if error return .[], error;
    }
    error = add_m3d_voxels(file, *faces);
    if error return .[], error;
    if !faces.count return .[], "It has no mesh made of triangles.";
    if missing_materials logging.warn("%: Its faces name % materials that it does not have. They get the usual material.", file.name, missing_materials);
    return faces, add_normals(file, faces);
}

find_materials :: (file: *M3d_File) -> error: string {
    repeated: s64;
    first_repeated: string;
    for file.parts if it.name == "MTRL" {
        reader := M3d_Reader.{rest = it.content};
        name, error := read_m3d_name(file, *reader);
        if !error && reader.cut error = cut_off("MTRL");
        if !error error = spend(*file.allowance, MATERIAL_BYTES);
        if error return error;
        if table_contains(*file.material_numbers, name) {
            if !repeated first_repeated = name;
            repeated += 1;
            continue;
        }
        array_add(*file.materials, reader);
        table_add(*file.material_numbers, name, xx file.materials.count);
    }
    if repeated logging.warn("%: % materials have the name of an earlier one and are left out. The first is \"%\".", file.name, repeated, shortened(first_repeated));
    return "";
}

read_triangles :: (file: *M3d_File, content: [] u8, faces: *[..] M3d_Face, missing_materials: *s64) -> error: string {
    WITH_TEXCOORD :: 1;
    WITH_NORMAL   :: 2;
    WITH_LIMIT    :: 4;
    reader := M3d_Reader.{rest = content};
    material: s32;
    while reader.rest {
        record := read_m3d(*reader, u8);
        corners, extras := record >> 4, record & 15;
        if !corners {
            name, error := read_m3d_name(file, *reader);
            if error return error;
            if extras continue;
            known:, material = table_find(*file.material_numbers, name);
            if !known && name missing_materials.* += 1;
            continue;
        }
        if corners != 3 return tprint("It has a face with % corners. Only triangles can be read.", corners);

        face := M3d_Face.{material = material};
        for * face.corners {
            it.vertex = read_m3d_index(*reader, file.sizes.vertex);
            if extras & WITH_TEXCOORD it.texcoord = read_m3d_index(*reader, file.sizes.texcoord);
            if extras & WITH_NORMAL it.normal = read_m3d_index(*reader, file.sizes.vertex);
            if extras & WITH_LIMIT read_m3d_index(*reader, file.sizes.vertex);
        }
        if reader.cut return cut_off("MESH");
        error := check_face(file, *face);
        if error return tprint("faces[%]: %", faces.count, error);
        error = spend(*file.allowance, size_of(M3d_Face));
        if error return error;
        array_add(faces, face);
    }
    return ifx reader.cut then cut_off("MESH") else "";
}

check_face :: (file: *M3d_File, face: *M3d_Face) -> error: string {
    has_texcoords, has_normals := face.corners[0].texcoord >= 0, face.corners[0].normal >= 0;
    vertices, texcoords := file.vertices.count, file.texcoords.count;
    for * face.corners {
        if !has_texcoords it.texcoord = M3D_NONE;
        if !has_normals it.normal = M3D_NONE;
        if it.vertex < 0 || it.vertex >= vertices return not_there("vertex", it.vertex, vertices);
        if has_texcoords && (it.texcoord < 0 || it.texcoord >= texcoords) return not_there("texture coordinates", it.texcoord, texcoords);
        if has_normals && (it.normal < 0 || it.normal >= vertices) return not_there("normal", it.normal, vertices);
    }
    return "";
}

add_normals :: (file: *M3d_File, faces: [] M3d_Face) -> error: string {
    missing := false;
    for faces if it.corners[0].normal < 0 missing = true;
    if !missing return "";
    first := file.vertices.count;
    error := spend(*file.allowance, first * size_of(M3d_Vertex));
    if error return error;
    array_resize(*file.vertices, 2 * first);
    for * face: faces if face.corners[0].normal < 0 {
        places: [3] Vector3;
        for face.corners places[it_index] = file.vertices[it.vertex].place.xyz;
        normal := direction_of(cross(places[1] - places[0], places[2] - places[0]));
        for * face.corners {
            it.normal = xx (first + it.vertex);
            sum := *file.vertices[it.normal].place;
            sum.xyz = sum.xyz + normal;
        }
    }
    for first..2 * first - 1 {
        normal := *file.vertices[it].place;
        normal.xyz = direction_of(normal.xyz);
    }
    return "";
}

direction_of :: (v: Vector3) -> Vector3 {
    size := length(v);
    return ifx size > 0 && Math.is_finite(size) then v / size else Vector3.{};
}

add_meshes :: (file: *M3d_File, faces: [] M3d_Face, model: *Model) -> error: string {
    count := 0;
    for faces if !it_index || it.material != faces[it_index - 1].material count += 1;
    error := spend(*file.allowance, count * MESH_BYTES);
    if error return error;
    model.meshes, error = allocate_values(*file.allowance, count, Mesh);
    for * model.meshes it.* = .{};
    if !error model.mesh_material, error = allocate_values(*file.allowance, count, s64);
    if error return error;

    rest := faces;
    for * mesh, i: model.meshes {
        material := rest[0].material;
        same := 1;
        while same < rest.count && rest[same].material == material same += 1;
        error = fill_mesh(file, array_view(rest, 0, same), mesh);
        if error return error;
        model.mesh_material[i] = material;
        rest = array_view(rest, same);
    }
    return "";
}

fill_mesh :: (file: *M3d_File, faces: [] M3d_Face, mesh: *Mesh) -> error: string {
    has_texcoords, has_colors, lacks_colors: bool;
    for faces for corner: it.corners {
        colored := file.vertices[corner.vertex].color.a != 0;
        has_colors = has_colors || colored;
        lacks_colors = lacks_colors || !colored;
        has_texcoords = has_texcoords || corner.texcoord >= 0;
    }
    uses_colors := has_colors && (lacks_colors || !faces[0].material);
    hangs_on_bones := file.bones && file.skins;

    allowance := *file.allowance;
    count := 3 * faces.count;
    mesh.triangle_count, mesh.vertex_count = faces.count, count;
    error: string;
    mesh.vertices, error = allocate_values(allowance, 3 * count, float32);
    if !error mesh.normals, error = allocate_values(allowance, 3 * count, float32);
    if !error && has_texcoords mesh.texcoords, error = allocate_values(allowance, 2 * count, float32);
    if !error && uses_colors mesh.colors, error = allocate_values(allowance, 4 * count, u8);
    if !error && hangs_on_bones mesh.bone_indices, error = allocate_values(allowance, BONES_OF_A_VERTEX * count, u8);
    if !error && hangs_on_bones mesh.bone_weights, error = allocate_values(allowance, BONES_OF_A_VERTEX * count, float32);
    if error return error;
    if hangs_on_bones mesh.bone_count = file.bones.count + 1;

    for face, f: faces for corner, c: face.corners {
        number, vertex := 3 * f + c, file.vertices[corner.vertex];
        (cast(*Vector3) *mesh.vertices[3 * number]).* = vertex.place.xyz * file.scale;
        (cast(*Vector3) *mesh.normals[3 * number]).* = file.vertices[corner.normal].place.xyz;
        if has_texcoords {
            texcoord := cast(*Vector2) *mesh.texcoords[2 * number];
            texcoord.* = ifx corner.texcoord < 0 then Vector2.{} else file.texcoords[corner.texcoord];
        }
        if uses_colors {
            color := cast(*Color) *mesh.colors[4 * number];
            color.* = ifx vertex.color.a then vertex.color else WHITE;
        }
        if !hangs_on_bones continue;
        skin := m3d_skin_of(file, vertex);
        memcpy(*mesh.bone_indices[BONES_OF_A_VERTEX * number], *skin.bones, size_of(type_of(skin.bones)));
        memcpy(*mesh.bone_weights[BONES_OF_A_VERTEX * number], *skin.weights, size_of(type_of(skin.weights)));
    }
    return "";
}

add_materials :: (file: *M3d_File, model: *Model) -> error: string {
    error := spend(*file.allowance, MATERIAL_BYTES);
    if error return error;
    model.materials = NewArray(file.materials.count + 1, Material);
    for * model.materials it.* = load_material_default();
    unfinished: s64;
    first_unknown: u8;
    for * file.materials {
        number := it_index + 1;
        names: [MAPS_OF_A_MATERIAL] string;
        unknown_property:, error = read_material(file, it, model.materials[number].maps, names);
        if error return tprint("materials[%]: %", number, error);
        if unknown_property {
            if !unfinished first_unknown = unknown_property;
            unfinished += 1;
        }
        for names if it use_picture(file, it, .{number, xx it_index});
    }
    if unfinished logging.warn("%: % materials have an unknown property. The first is the property %. The rest of these materials is left out.", file.name, unfinished, first_unknown);
    return "";
}

use_picture :: (file: *M3d_File, name: string, use: M3d_Picture_Use) {
    number, is_new := find_or_add(*file.picture_numbers, name);
    if is_new {
        number.* = file.pictures.count;
        array_add(*file.pictures, .{name = name, uses = [..] M3d_Picture_Use.{allocator = m3d_pool(file)}});
    }
    array_add(*file.pictures[number.*].uses, use);
}

read_material :: (file: *M3d_File, reader: *M3d_Reader, maps: [] MaterialMap, names: [] string) -> unknown_property: u8, error: string {
    while reader.rest {
        property := read_m3d(reader, u8);
        error: string;
        if property == {
            case DIFFUSE_COLOR;  maps[MaterialMapIndex.DIFFUSE].color, error = read_m3d_color(file, reader);
            case SPECULAR_COLOR; maps[MaterialMapIndex.SPECULAR].color, error = read_m3d_color(file, reader);
            case EMISSION_COLOR; maps[MaterialMapIndex.EMISSION].color, error = read_m3d_color(file, reader);
            case AMBIENT_COLOR; #through;
            case TRANSMISSION_COLOR; _, error = read_m3d_color(file, reader);

            case SPECULAR_POWER; maps[MaterialMapIndex.SPECULAR].value, error = read_number(reader);
            case METALNESS;      maps[MaterialMapIndex.METALNESS].value, error = read_number(reader);
            case ROUGHNESS;      maps[MaterialMapIndex.ROUGHNESS].value, error = read_number(reader);
            case SHEEN;
                maps[MaterialMapIndex.NORMAL].color = WHITE;
                maps[MaterialMapIndex.NORMAL].value, error = read_number(reader);
            case BUMP_STRENGTH; #through;
            case OPACITY; #through;
            case REFRACTION; #through;
            case THICKNESS; _, error = read_number(reader);
            case LIGHT_MODEL; read_m3d(reader, u8);

            case PICTURE_OF + DIFFUSE_COLOR;  names[MaterialMapIndex.DIFFUSE], error = read_m3d_name(file, reader);
            case PICTURE_OF + AMBIENT_COLOR;  names[MaterialMapIndex.OCCLUSION], error = read_m3d_name(file, reader);
            case PICTURE_OF + SPECULAR_COLOR; names[MaterialMapIndex.SPECULAR], error = read_m3d_name(file, reader);
            case PICTURE_OF + EMISSION_COLOR; names[MaterialMapIndex.EMISSION], error = read_m3d_name(file, reader);
            case PICTURE_OF + BUMP_STRENGTH;  names[MaterialMapIndex.NORMAL], error = read_m3d_name(file, reader);
            case PICTURE_OF + METALNESS;      names[MaterialMapIndex.ROUGHNESS], error = read_m3d_name(file, reader);
            case;
                if property < PICTURE_OF return property, "";
                _, error = read_m3d_name(file, reader);
        }
        if reader.cut return 0, cut_off("MTRL");
        if error return 0, error;
    }
    return 0, "";
}

read_number :: (reader: *M3d_Reader) -> float32, error: string {
    number := read_m3d(reader, float32);
    return number, ifx Math.is_finite(number) then "" else "It has a value that is not a finite number.";
}

file_name_of_picture :: (file: *M3d_File, name: string) -> string {
    SHORTEST_WITH_ENDING :: 5;
    has_ending := name.count >= SHORTEST_WITH_ENDING && name[name.count - 4] == #char ".";
    if has_ending return name;
    with_ending := tprint("%.png", name);
    return ifx is_file_beside(file.name, with_ending) then with_ending else name;
}

show_pictures :: (file: *M3d_File, materials: [] Material) {
    for picture: file.pictures {
        missing := show_picture(file, picture, materials);
        if missing logging.warn("%: The picture \"%\" is left out. %", file.name, shortened(picture.name), missing);
        if file.allowance.picture_bytes >= 0 continue;
        rest := file.pictures.count - it_index - 1;
        if rest logging.warn("%: % more pictures are left out too.", file.name, rest);
        return;
    }
}

show_picture :: (file: *M3d_File, picture: M3d_Picture, materials: [] Material) -> error: string {
    image, error := m3d_image(file, picture.name);
    defer unload_image(image);
    texture_bytes := cast(s64) image.width * image.height * size_of(Color) + TEXTURE_BYTES;
    for picture.uses {
        if it_index error = spend_on_pictures(*file.allowance, texture_bytes);
        if error return error;
        texture, refused := upload_image(image);
        if refused return refused;
        materials[it.material].maps[it.map].texture = texture;
    }
    return "";
}

shortened :: (name: string) -> string {
    MOST_BYTES :: 100;
    if name.count <= MOST_BYTES return name;
    end := MOST_BYTES;
    while end && (name[end] & 0xC0) == 0x80 end -= 1;
    return tprint("%...", String.slice(name, 0, end));
}
