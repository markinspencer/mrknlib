#scope_module

MOST_MODEL_BYTES :: 1 << 30;
MOST_PICTURE_BYTES :: 1 << 32;
MATERIAL_BYTES :: size_of(Material) + size_of([12] MaterialMap);
TOO_MANY_PICTURES :: "The pictures of the file need more than 4 GiB.";

path_beside :: (model_name: string, name: string) -> path: string, error: string {
    folders := 0;
    rest := name;
    more := true;
    while more {
        separator := String.find_index_of_any_from_left(rest, "/\\");
        more = separator >= 0;
        part := ifx more then String.slice(rest, 0, separator) else rest;
        if more rest = String.slice(rest, separator + 1, rest.count - separator - 1);
        if part == "." continue;
        folders += ifx part == ".." then -1 else 1;
        if folders < 0 return "", tprint("\"%\" lies outside the folder of the model.", name);
        if part != ".." && !is_file_name_valid(part) return "", tprint("\"%\" is not a file beside the model.", name);
    }
    return tprint("%1%2", String.path_strip_filename(model_name), name), "";
}

is_file_beside :: (model_name: string, name: string) -> bool {
    path, unusable := path_beside(model_name, name);
    if unusable return false;
    directory, exists := File_Utilities.is_directory(path);
    return exists && !directory;
}

spend :: (allowance: *s64, bytes: s64) -> error: string {
    if bytes > allowance.* return "The file needs more than 1 GiB of memory.";
    allowance.* -= bytes;
    return "";
}

spend_picture :: (allowance: *s64, image: Image) -> Image, error: string {
    allowance.* -= get_pixel_data_size(image.width, image.height, image.format, image.mipmaps);
    if allowance.* >= 0 return image, "";
    unload_image(image);
    return .{}, TOO_MANY_PICTURES;
}

allocate_values :: (allowance: *s64, count: s64, $T: Type) -> [] T, error: string {
    if !count return .[], "";
    refused := spend(allowance, count * size_of(T));
    if refused return .[], refused;
    values := NewArray(count, T, initialize = false);
    if !values.data return .[], "There is not enough memory for the file.";
    return values, "";
}

free_mesh_arrays :: (mesh: *Mesh) {
    array_free(mesh.vertices);
    array_free(mesh.normals);
    array_free(mesh.tangents);
    array_free(mesh.texcoords);
    array_free(mesh.texcoords2);
    array_free(mesh.colors);
    array_free(mesh.indices);
    array_free(mesh.bone_indices);
    array_free(mesh.bone_weights);
    mesh.* = .{};
}

free_parts :: (model: *Model) {
    for * model.meshes free_mesh_arrays(it);
    array_free(model.meshes);
    array_free(model.mesh_material);
    for model.skeleton.bones free(it.name);
    array_free(model.skeleton.bones);
    array_free(model.skeleton.bind_pose);
    array_free(model.current_pose);
    array_free(model.bone_matrices);
}

unit_rotation :: (numbers: [4] float32) -> Quaternion {
    rotation := Quaternion.{component = numbers};
    Math.normalize_or_identity(*rotation);
    return rotation;
}

matrix_of :: (place: Transform) -> Matrix {
    return matrix_compose(place.translation, place.rotation, place.scale);
}

Placement :: struct {
    world: Matrix;
    axes: Matrix;
    signs: Vector3;
    mirrors: u64;
}

placement_of :: (place: Transform) -> Placement {
    signs := signs_of(place.scale);
    mirrors := cast(u64) (ifx signs.x < 0 then 1) + (ifx signs.y < 0 then 2) + (ifx signs.z < 0 then 4);
    return .{matrix_of(place), matrix_compose(.{}, place.rotation, signs), signs, mirrors};
}

placed_below :: (parent: Placement, child: Placement) -> Placement {
    return .{parent.world * child.world, parent.axes * child.axes, times(parent.signs, child.signs), 31 * parent.mirrors + child.mirrors};
}

transform_of :: (placed: Placement) -> Transform, finite: bool {
    mirror := matrix_scale(placed.signs.x, placed.signs.y, placed.signs.z);
    translation, rotation, scale, finite := matrix_decompose(placed.world * mirror);
    if finite && is_flat(scale) {
        turned := placed.axes * mirror;
        _, rest:, scale, finite = matrix_decompose(Math.transpose(turned) * placed.world * mirror);
        rotation = quaternion_from_matrix(turned) * rest;
    }
    return .{translation, rotation, times(scale, placed.signs)}, finite;
}

keep_turn_at_mirrors :: (poses: [] ModelAnimPose, mirrors: [] u64, bone: s64) {
    half_turn: Quaternion;
    for frame: 1..poses.count - 1 {
        place := *poses[frame][bone];
        now := frame * poses[0].count + bone;
        if mirrors[now] != mirrors[now - poses[0].count] half_turn = nearest_half_turn(place.rotation, poses[frame - 1][bone].rotation);
        if half_turn.w == 1 continue;
        place.rotation = place.rotation * half_turn;
        place.scale = vector3_rotate_by_quaternion(place.scale, half_turn);
    }
}

#scope_file

signs_of :: (scale: Vector3) -> Vector3 {
    return .{ifx scale.x < 0 then -1.0 else 1, ifx scale.y < 0 then -1.0 else 1, ifx scale.z < 0 then -1.0 else 1};
}

is_flat :: (scale: Vector3) -> bool {
    FLATTEST :: 0.00001;
    x, y, z := abs(scale.x), abs(scale.y), abs(scale.z);
    return min(x, y, z) <= FLATTEST * max(x, y, z);
}

nearest_half_turn :: (from: Quaternion, to: Quaternion) -> Quaternion {
    way := Math.conjugate(from) * to;
    axis := 0;
    for way.component if abs(it) > abs(way.component[axis]) axis = it_index;
    half_turn := Quaternion.{0, 0, 0, 0};
    half_turn.component[axis] = 1;
    return half_turn;
}

times :: (a: Vector3, b: Vector3) -> Vector3 {
    return .{a.x * b.x, a.y * b.y, a.z * b.z};
}

#import "Basic";
File_Utilities :: #import "File_Utilities";
Math :: #import "Math";
String :: #import "String";
