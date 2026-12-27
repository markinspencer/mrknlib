#scope_module

load_iqm :: (file_name: string) -> Model, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := load_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    model: Model;
    file, error := open_iqm(bytes, file_name);
    if !error model, error = iqm_model(*file);
    if !error error = adopt_model(*model);
    if error return .{}, tprint("Could not load %. %", file_name, error);

    for * model.materials {
        texture, missing := load_picture(*file, it_index);
        if missing trace_log(.WARNING, "%: The picture of meshes[%] is left out. %", file_name, it_index, missing);
        else it.maps[MaterialMapIndex.ALBEDO].texture = texture;
    }
    return model, "";
}

load_iqm_animations :: (file_name: string) -> [] ModelAnimation, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := load_file_data(file_name);
    if unreadable return .[], unreadable;
    defer array_free(bytes);

    animations: [] ModelAnimation;
    file, error := open_iqm(bytes, file_name);
    if !error animations, error = iqm_animations(*file);
    if !error error = adopt_animations(animations);
    if error return .[], tprint("Could not load %. %", file_name, error);
    return animations, "";
}

Iqm_File :: struct {
    name: string;
    bytes: [] u8;
    header: Iqm_Header;
    text: [] u8;
    allowance: s64 = MOST_MODEL_BYTES;
    picture_allowance: s64 = MOST_PICTURE_BYTES;
}

open_iqm :: (bytes: [] u8, file_name: string) -> Iqm_File, error: string {
    file := Iqm_File.{name = file_name, bytes = bytes};
    if !String.begins_with(cast(string) bytes, MAGIC) return file, "It is not an IQM file.";
    if bytes.count < size_of(Iqm_Header) return file, "It is cut off inside the header.";
    memcpy(*file.header, bytes.data, size_of(Iqm_Header));
    if file.header.version != 2 return file, tprint("It has IQM version %. Only version 2 can be read.", file.header.version);
    if file.header.file_size > bytes.count return file, tprint("Its header promises % bytes, but it has %.", file.header.file_size, bytes.count);
    error: string;
    file.text, error = records_at(*file, "names", file.header.text, u8);
    return file, error;
}

iqm_model :: (file: *Iqm_File) -> Model, error: string {
    model: Model;
    meshes: [..] Mesh;
    mesh_material: [..] s64;
    stored, error := records_at(file, "meshes", file.header.meshes, Iqm_Mesh);
    if !error error = read_skeleton(file, *model);
    if !error error = add_meshes(file, stored, model.skeleton.bones.count, *meshes, *mesh_material);
    if !error && !meshes.count error = "It has no mesh made of triangles.";
    if !error error = spend(*file.allowance, stored.count * MATERIAL_BYTES);
    model.meshes, model.mesh_material = meshes, mesh_material;
    if error {
        free_parts(*model);
        return .{}, error;
    }
    model.materials = NewArray(stored.count, Material);
    for * model.materials it.* = load_material_default();
    return model, "";
}

iqm_image :: (file: *Iqm_File, mesh: s64) -> Image, error: string {
    stored, error := records_at(file, "meshes", file.header.meshes, Iqm_Mesh);
    if error return .{}, error;
    name:, error = name_at(file, stored[mesh].material);
    if error || !name return .{}, error;
    if file.picture_allowance < 0 return .{}, TOO_MANY_PICTURES;
    path:, error = path_beside(file.name, name);
    if error return .{}, error;
    image:, error = load_image(path);
    if error return .{}, error;
    image, error = spend_picture(*file.picture_allowance, image);
    return image, error;
}

iqm_animations :: (file: *Iqm_File) -> [] ModelAnimation, error: string {
    header := *file.header;
    stored, error := records_at(file, "animations", header.animations, Iqm_Animation);
    if error return .[], error;
    bones:, error = records_at(file, "bones of the animations", header.poses, Iqm_Pose);
    if error return .[], error;
    if stored && !bones return .[], "It has animations, but no bones for them.";
    numbers:, error = section(file, "frames", header.frame_offset, header.frame_count, size_of(u16) * cast(s64) header.numbers_per_frame);
    if error return .[], error;
    error = check_bones(bones, header.numbers_per_frame);
    if error return .[], error;

    worlds:, error = allocate_values(*file.allowance, bones.count, Placement);
    if error return .[], error;
    defer array_free(worlds);
    animations:, error = allocate_values(*file.allowance, stored.count, ModelAnimation);
    if error return .[], error;
    for * animations it.* = .{};
    for stored {
        error = read_animation(file, it, bones, .{numbers.count / size_of(u16), xx numbers.data}, worlds, *animations[it_index]);
        if !error continue;
        for animations {
            free(it.name);
            for pose: it.keyframe_poses array_free(pose);
            array_free(it.keyframe_poses);
        }
        array_free(animations);
        return .[], tprint("animations[%]: %", it_index, error);
    }
    return animations, "";
}

#scope_file

#import "Basic";
Math :: #import "Math";
String :: #import "String";

MAGIC :: "INTERQUAKEMODEL\0";

Iqm_Span :: struct {
    count: u32;
    offset: u32;
}

Iqm_Header :: struct {
    magic: [16] u8;
    version: u32;
    file_size: u32;
    flags: u32;
    text: Iqm_Span;
    meshes: Iqm_Span;
    vertex_array_count: u32;
    vertex_count: u32;
    vertex_array_offset: u32;
    triangles: Iqm_Span;
    adjacency_offset: u32;
    bones: Iqm_Span;
    poses: Iqm_Span;
    animations: Iqm_Span;
    frame_count: u32;
    numbers_per_frame: u32;
    frame_offset: u32;
    bounds_offset: u32;
    comment: Iqm_Span;
    extensions: Iqm_Span;
}
#assert size_of(Iqm_Header) == 124;

Iqm_Mesh :: struct {
    name: u32;
    material: u32;
    first_vertex: u32;
    vertex_count: u32;
    first_triangle: u32;
    triangle_count: u32;
}
#assert size_of(Iqm_Mesh) == 24;

Iqm_Vertex_Array :: struct {
    kind: u32;
    flags: u32;
    format: u32;
    size: u32;
    offset: u32;
}
#assert size_of(Iqm_Vertex_Array) == 20;

Iqm_Bone :: struct {
    name: u32;
    parent: s32;
    place: Iqm_Place;
}
#assert size_of(Iqm_Bone) == 48;

Iqm_Place :: [10] float32;

Iqm_Pose :: struct {
    parent: s32;
    changes: u32;
    base: Iqm_Place;
    step: Iqm_Place;
}
#assert size_of(Iqm_Pose) == 88;

Iqm_Animation :: struct {
    name: u32;
    first_frame: u32;
    frame_count: u32;
    frame_rate: float32;
    flags: u32;
}
#assert size_of(Iqm_Animation) == 20;

POSITION     :: 0;
TEXCOORD     :: 1;
NORMAL       :: 2;
BONE_INDICES :: 4;
BONE_WEIGHTS :: 5;
COLOR        :: 6;

UNSIGNED_BYTE :: 1;
FLOAT         :: 7;

Iqm_Vertices :: struct {
    positions: [] float32;
    texcoords: [] float32;
    normals: [] float32;
    colors: [] u8;
    bone_indices: [] u8;
    bone_weights: [] u8;
}

section :: (file: *Iqm_File, name: string, offset: s64, count: s64, size: s64) -> [] u8, error: string {
    if !count || !size return .[], "";
    if count > (file.bytes.count - offset) / size return .[], tprint("Its % reach past the end of the file.", name);
    return array_view(file.bytes, offset, count * size), "";
}

records_at :: (file: *Iqm_File, name: string, span: Iqm_Span, $T: Type) -> [] T, error: string {
    bytes, error := section(file, name, span.offset, span.count, size_of(T));
    return .{bytes.count / size_of(T), xx bytes.data}, error;
}

name_at :: (file: *Iqm_File, offset: s64) -> string, error: string {
    if !offset && !file.text return "", "";
    if offset >= file.text.count return "", tprint("Its name starts at byte % of the names, but they have only %.", offset, file.text.count);
    name := cast(string) array_view(file.text, offset, file.text.count - offset);
    end := String.find_index_from_left(name, 0);
    if end >= 0 name.count = end;
    return name, spend(*file.allowance, name.count);
}

stored_name :: (file: *Iqm_File, offset: s64) -> string, error: string {
    name, error := name_at(file, offset);
    if error || !name return "", error;
    return copy_string(name), "";
}

read_skeleton :: (file: *Iqm_File, model: *Model) -> error: string {
    stored, error := records_at(file, "bones", file.header.bones, Iqm_Bone);
    if error return error;
    skeleton := *model.skeleton;
    skeleton.bones, error = allocate_values(*file.allowance, stored.count, BoneInfo);
    if error return error;
    for * skeleton.bones it.* = .{};
    skeleton.bind_pose, error = allocate_values(*file.allowance, stored.count, Transform);
    if !error model.current_pose, error = allocate_values(*file.allowance, stored.count, Transform);
    if !error model.bone_matrices, error = allocate_values(*file.allowance, stored.count, Matrix);
    if error return error;
    worlds:, error = allocate_values(*file.allowance, stored.count, Placement);
    if error return error;
    defer array_free(worlds);

    for bone, i: stored {
        info := *skeleton.bones[i];
        info.name, error = stored_name(file, bone.name);
        info.parent = max(bone.parent, -1);
        if !error error = place_bone(skeleton.bind_pose, worlds, i, info.parent, bone.place);
        if error return tprint("bones[%]: %", i, error);
        model.current_pose[i] = skeleton.bind_pose[i];
        model.bone_matrices[i] = Math.Matrix4_Identity;
    }
    return "";
}

place_bone :: (pose: ModelAnimPose, worlds: [] Placement, bone: s64, parent: s64, place: Iqm_Place) -> error: string {
    if parent >= bone return tprint("Its parent % does not come before it.", parent);
    local := placement_of(.{
        translation = .{place[0], place[1], place[2]},
        rotation = unit_rotation(.[place[3], place[4], place[5], place[6]]),
        scale = .{place[7], place[8], place[9]},
    });
    worlds[bone] = ifx parent < 0 then local else placed_below(worlds[parent], local);
    finite: bool;
    pose[bone], finite = transform_of(worlds[bone]);
    return ifx finite then "" else "Its place is not a finite number.";
}

open_vertices :: (file: *Iqm_File) -> Iqm_Vertices, error: string {
    vertices: Iqm_Vertices;
    span := Iqm_Span.{file.header.vertex_array_count, file.header.vertex_array_offset};
    arrays, error := records_at(file, "vertex arrays", span, Iqm_Vertex_Array);
    if error return vertices, error;
    for arrays {
        if it.kind == {
            case POSITION;     vertices.positions, error = vertex_values(file, "positions", it, 3, float32);
            case TEXCOORD;     vertices.texcoords, error = vertex_values(file, "texture coordinates", it, 2, float32);
            case NORMAL;       vertices.normals, error = vertex_values(file, "normals", it, 3, float32);
            case COLOR;        vertices.colors, error = vertex_values(file, "colors", it, 4, u8);
            case BONE_INDICES; vertices.bone_indices, error = vertex_values(file, "bone numbers", it, 4, u8);
            case BONE_WEIGHTS; vertices.bone_weights, error = vertex_values(file, "bone weights", it, 4, u8);
        }
        if error return vertices, error;
    }
    if file.header.vertex_count && !vertices.positions return vertices, "It has no positions made of three float32.";
    return vertices, "";
}

vertex_values :: (file: *Iqm_File, name: string, array: Iqm_Vertex_Array, components: s64, $T: Type) -> [] T, error: string {
    FORMAT :: #ifx T == float32 then FLOAT else UNSIGNED_BYTE;
    if array.format != FORMAT || array.size != components {
        trace_log(.WARNING, "%: The % are not % % and are left out.", file.name, name, components, T);
        return .[], "";
    }
    bytes, error := section(file, name, array.offset, file.header.vertex_count, components * size_of(T));
    if error return .[], error;
    values: [] T = .{bytes.count / size_of(T), xx bytes.data};
    #if T == float32 {
        for values if !Math.is_finite(it) return .[], tprint("Its % have a value for vertex % that is not finite.", name, it_index / components);
    }
    return values, "";
}

add_meshes :: (file: *Iqm_File, stored: [] Iqm_Mesh, bones: s64, meshes: *[..] Mesh, mesh_material: *[..] s64) -> error: string {
    triangles, error := records_at(file, "triangles", file.header.triangles, [3] u32);
    if error return error;
    vertices:, error = open_vertices(file);
    if error return error;

    empty := 0;
    for part, i: stored {
        if !part.triangle_count || !part.vertex_count {
            empty += 1;
            continue;
        }
        mesh: Mesh;
        error = spend(*file.allowance, size_of(Mesh));
        if !error error = read_mesh(file, part, triangles, vertices, bones, *mesh);
        if error {
            free_mesh_arrays(*mesh);
            return tprint("meshes[%]: %", i, error);
        }
        array_add(meshes, mesh);
        array_add(mesh_material, i);
    }
    if empty trace_log(.WARNING, "%: % meshes without a triangle are left out.", file.name, empty);
    return "";
}

read_mesh :: (file: *Iqm_File, part: Iqm_Mesh, triangles: [] [3] u32, vertices: Iqm_Vertices, bones: s64, mesh: *Mesh) -> error: string {
    first, count := cast(s64) part.first_vertex, cast(s64) part.vertex_count;
    if first + count > file.header.vertex_count return tprint("It uses the vertices up to %, but there are only %.", first + count - 1, file.header.vertex_count);
    last_triangle := cast(s64) part.first_triangle + part.triangle_count;
    if last_triangle > triangles.count return tprint("It uses the triangles up to %, but there are only %.", last_triangle - 1, triangles.count);

    mesh.vertex_count, mesh.triangle_count = count, part.triangle_count;
    allowance := *file.allowance;
    error: string;
    mesh.vertices, error = copy_values(allowance, vertices.positions, 3 * first, 3 * count);
    if !error mesh.texcoords, error = copy_values(allowance, vertices.texcoords, 2 * first, 2 * count);
    if !error mesh.normals, error = copy_values(allowance, vertices.normals, 3 * first, 3 * count);
    if !error mesh.colors, error = copy_values(allowance, vertices.colors, 4 * first, 4 * count);
    if !error mesh.indices, error = allocate_values(allowance, 3 * mesh.triangle_count, u32);
    if error return error;
    for corners, i: array_view(triangles, part.first_triangle, part.triangle_count) for corner, c: corners {
        if corner < first || corner >= first + count {
            return tprint("triangles[%] uses the vertex %, but the mesh has only % to %.", part.first_triangle + i, corner, first, first + count - 1);
        }
        mesh.indices[3 * i + 2 - c] = xx (corner - first);
    }
    if !bones || !vertices.bone_indices || !vertices.bone_weights return "";

    mesh.bone_count = bones;
    mesh.bone_indices, error = copy_values(allowance, vertices.bone_indices, 4 * first, 4 * count);
    if !error mesh.bone_weights, error = allocate_values(allowance, 4 * count, float32);
    if error return error;
    for * mesh.bone_indices {
        weight := vertices.bone_weights[4 * first + it_index];
        mesh.bone_weights[it_index] = weight / 255.0;
        if it.* < bones continue;
        if weight return tprint("Vertex % hangs on the bone %, but there are only %.", first + it_index / 4, it.*, bones);
        it.* = 0;
    }
    return "";
}

copy_values :: (allowance: *s64, all: [] $T, first: s64, count: s64) -> [] T, error: string {
    if !all return .[], "";
    values, error := allocate_values(allowance, count, T);
    if !error memcpy(values.data, *all[first], count * size_of(T));
    return values, error;
}

check_bones :: (bones: [] Iqm_Pose, numbers_per_frame: s64) -> error: string {
    used := 0;
    for bones {
        if it.parent >= it_index return tprint("bones[%] of the animations: Its parent % does not come before it.", it_index, it.parent);
        for number: 0..Iqm_Place.count - 1 if it.changes & (cast(u32) 1 << number) used += 1;
    }
    if used == numbers_per_frame return "";
    return tprint("Each of its frames has % numbers, but its bones need %.", numbers_per_frame, used);
}

read_animation :: (file: *Iqm_File, stored: Iqm_Animation, bones: [] Iqm_Pose, numbers: [] u16, worlds: [] Placement, animation: *ModelAnimation) -> error: string {
    frames := cast(s64) stored.first_frame + stored.frame_count;
    if frames > file.header.frame_count return tprint("It uses the frames up to %, but there are only %.", frames - 1, file.header.frame_count);
    animation.bone_count = bones.count;
    error: string;
    animation.name, error = stored_name(file, stored.name);
    if !error animation.keyframe_poses, error = allocate_values(*file.allowance, stored.frame_count, ModelAnimPose);
    if error return error;
    for * animation.keyframe_poses it.* = .[];
    mirrors:, error = allocate_values(*file.allowance, cast(s64) stored.frame_count * bones.count, u64);
    if error return error;
    defer array_free(mirrors);

    next := cast(s64) stored.first_frame * file.header.numbers_per_frame;
    for * pose, frame: animation.keyframe_poses {
        pose.*, error = allocate_values(*file.allowance, bones.count, Transform);
        if error return error;
        for bone, i: bones {
            place := bone.base;
            for * place if bone.changes & (cast(u32) 1 << it_index) {
                it.* += numbers[next] * bone.step[it_index];
                next += 1;
            }
            error = place_bone(pose.*, worlds, i, bone.parent, place);
            if error return tprint("frame %, bone %: %", frame, i, error);
            mirrors[frame * bones.count + i] = worlds[i].mirrors;
        }
    }
    for bones if it.parent >= 0 keep_turn_at_mirrors(animation.keyframe_poses, mirrors, it_index);
    return "";
}

load_picture :: (file: *Iqm_File, mesh: s64) -> Texture2D, error: string {
    image, error := iqm_image(file, mesh);
    if error || !image.data return .{}, error;
    defer unload_image(image);
    texture, refused := load_texture_from_image(image);
    return texture, refused;
}
