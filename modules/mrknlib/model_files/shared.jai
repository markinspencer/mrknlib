#scope_module

Allowance :: struct {
    bytes: s64 = MOST_MODEL_BYTES;
    picture_bytes: s64 = MOST_PICTURE_BYTES;
    frames: s64 = MOST_FRAMES;
    steps: s64 = MOST_STEPS;
}

MOST_MODEL_BYTES :: 1 << 30;
MOST_PICTURE_BYTES :: 1 << 32;
MOST_BYTES_OF_A_PICTURE :: 1 << 30;
MOST_FRAMES :: 1 << 20;
MOST_STEPS :: 1 << 27;
STEPS_PER_BONE :: 8;
STEPS_PER_TRACK :: 3;
MATERIAL_BYTES :: size_of(Material) + size_of([12] MaterialMap);
MESH_BYTES :: 1 << 16;
TEXTURE_BYTES :: 1 << 18;

number_at :: (bytes: [] u8, offset: s64) -> s64 {
    number: u32;
    memcpy(*number, *bytes[offset], size_of(u32));
    return number;
}

path_beside :: (model_name: string, name: string) -> path: string, error: string {
    if name.count > MOST_BYTES_OF_A_FILE_NAME return "", "The name of the file is longer than 1024 bytes.";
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
    return !unusable && can_load_file(path);
}

spend :: (allowance: *Allowance, bytes: s64) -> error: string {
    return take(*allowance.bytes, bytes, "The file needs more than 1 GiB of memory.");
}

spend_steps :: (allowance: *Allowance, steps: s64) -> error: string {
    return take(*allowance.steps, steps, "The file takes more than 134,217,728 steps to read.");
}

spend_frames :: (allowance: *Allowance, frames: s64) -> error: string {
    return take(*allowance.frames, frames, "Its animations have more than 1,048,576 frames.");
}

spend_on_pictures :: (allowance: *Allowance, bytes: s64) -> error: string {
    allowance.picture_bytes -= bytes;
    return ifx allowance.picture_bytes < 0 then "The pictures of the file need more than 4 GiB." else "";
}

allocate_values :: (allowance: *Allowance, count: s64, $T: Type) -> [] T, error: string {
    if !count return .[], "";
    refused := spend(allowance, count * size_of(T));
    if refused return .[], refused;
    values := NewArray(count, T, initialize = false);
    if !values.data return .[], NO_MEMORY;
    return values, "";
}

allocate_poses :: (allowance: *Allowance, frames: s64, bones: s64) -> [] ModelAnimPose, error: string {
    refused := spend(allowance, frames * (size_of(ModelAnimPose) + bones * size_of(Transform)));
    if refused return .[], refused;
    poses := NewArray(frames, ModelAnimPose);
    for * poses {
        it.* = NewArray(bones, Transform, initialize = false);
        if !it.data return poses, NO_MEMORY;
    }
    return poses, "";
}

free_animations :: (animations: [] ModelAnimation) {
    for animations {
        free(it.name);
        for pose: it.keyframe_poses array_free(pose);
        array_free(it.keyframe_poses);
    }
    array_free(animations);
}

decode_picture :: (allowance: *Allowance, bytes: [] u8, file_type := "") -> Image, error: string {
    refused := spend_on_pictures(allowance, bytes.count);
    if refused return .{}, refused;
    image, error, decoded_bytes := decode_image(file_type, bytes, min(allowance.picture_bytes, MOST_BYTES_OF_A_PICTURE));
    if decoded_bytes > MOST_BYTES_OF_A_PICTURE return .{}, "The picture needs more than 1 GiB.";
    refused = spend_on_pictures(allowance, decoded_bytes);
    return image, ifx refused then refused else error;
}

picture_beside :: (allowance: *Allowance, model_name: string, names: .. string) -> Image, error: string {
    path, error: string;
    bytes: [] u8;
    for names {
        path, error = path_beside(model_name, it);
        if !error bytes, error = read_file_data(path);
        if !error break;
    }
    if error return .{}, error;
    defer array_free(bytes);
    image:, error = decode_picture(allowance, bytes, String.path_extension(path));
    if error return .{}, tprint("Could not load %. %", path, error);
    return image, "";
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
}

placement_of :: (place: Transform) -> Placement {
    signs := signs_of(place.scale);
    return .{matrix_of(place), matrix_compose(.{}, place.rotation, signs), signs};
}

placed_below :: (parent: Placement, child: Placement) -> Placement {
    return .{parent.world * child.world, parent.axes * child.axes, times(parent.signs, child.signs)};
}

transform_of :: (placed: Placement) -> Transform, finite: bool {
    mirror := matrix_scale(placed.signs.x, placed.signs.y, placed.signs.z);
    unmirrored := placed.world * mirror;
    translation, rotation, scale, finite := matrix_decompose(unmirrored);
    left, flat := without_missing_axes(unmirrored);
    if finite && flat {
        turned := placed.axes * mirror;
        _, rest := matrix_decompose(Math.transpose(turned) * left);
        rotation = quaternion_from_matrix(turned) * rest;
        scale = sizes_along(rotation, unmirrored);
    }
    return .{translation, rotation, times(scale, placed.signs)}, finite;
}

#scope_file

NO_MEMORY :: "There is not enough memory for the file.";
MOST_BYTES_OF_A_FILE_NAME :: 1024;

take :: (left: *s64, amount: s64, refusal: string) -> error: string {
    if amount > left.* return refusal;
    left.* -= amount;
    return "";
}

signs_of :: (scale: Vector3) -> Vector3 {
    return .{ifx scale.x < 0 then -1.0 else 1, ifx scale.y < 0 then -1.0 else 1, ifx scale.z < 0 then -1.0 else 1};
}

without_missing_axes :: (mat: Matrix) -> left: Matrix, flat: bool {
    axes := Vector3.[.{mat._11, mat._21, mat._31}, .{mat._12, mat._22, mat._32}, .{mat._13, mat._23, mat._33}];
    shortest := 0.00001 * max(length(axes[0]), length(axes[1]), length(axes[2]));
    left, flat := mat, false;
    for * axis, column: axes {
        for before: 0..column - 1 axis.* -= axes[before] * dot(axis.*, axes[before]);
        missing := length(axis.*) <= shortest;
        axis.* = ifx missing then Vector3.{} else normalize(axis.*);
        if missing for row: 0..2 left.coef[row][column] = 0;
        flat = flat || missing;
    }
    return left, flat;
}

sizes_along :: (rotation: Quaternion, mat: Matrix) -> Vector3 {
    sizes := Math.transpose(quaternion_to_matrix(rotation)) * mat;
    x, y, z := sizes._11, sizes._22, sizes._33;
    rounding := 0.0000001 * max(x, y, z);
    return .{ifx x > rounding then x, ifx y > rounding then y, ifx z > rounding then z};
}

times :: (a: Vector3, b: Vector3) -> Vector3 {
    return .{a.x * b.x, a.y * b.y, a.z * b.z};
}

#import "Basic";
Math :: #import "Math";
String :: #import "String";
