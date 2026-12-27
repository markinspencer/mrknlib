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

attach_to_parent :: (pose: ModelAnimPose, bone: s64, parent: s64) {
    if parent < 0 return;
    from, to := pose[parent], *pose[bone];
    to.translation = from.translation + vector3_rotate_by_quaternion(times(to.translation, from.scale), from.rotation);
    to.rotation = from.rotation * to.rotation;
    to.scale = times(to.scale, from.scale);
}

#scope_file

times :: (a: Vector3, b: Vector3) -> Vector3 {
    return .{a.x * b.x, a.y * b.y, a.z * b.z};
}

#import "Basic";
#import "Math";
String :: #import "String";
