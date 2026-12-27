#load "image_samples/checks.jai";

folder: Temporary.Temp_Dir;

remove_folder :: () {
    push_allocator(temp);
    Temporary.remove_temp_dir(*folder);
}

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

counting: Allocator;
messages: [..] string;

keep_message :: (level: TraceLogLevel, message: string) {
    push_allocator(temp);
    array_add(*messages, copy_string(message));
}

forget_messages :: () {
    messages = [..] string.{allocator = temp};
}

as_bytes :: (values: [] $T) -> [] u8 {
    return .{values.count * size_of(T), xx values.data};
}

free_model :: (model: Model) {
    push_allocator(counting);
    for model.materials unload_material(it);
    for model.meshes {
        array_free(it.vertices);
        array_free(it.normals);
        array_free(it.tangents);
        array_free(it.texcoords);
        array_free(it.texcoords2);
        array_free(it.colors);
        array_free(it.indices);
        array_free(it.bone_indices);
        array_free(it.bone_weights);
    }
    for model.skeleton.bones free(it.name);
    array_free(model.skeleton.bones);
    array_free(model.skeleton.bind_pose);
    array_free(model.current_pose);
    array_free(model.bone_matrices);
    array_free(model.meshes);
    array_free(model.materials);
    array_free(model.mesh_material);
}

expect_floats :: (name: string, actual: [] float32, expected: ..float32) {
    close := actual.count == expected.count;
    if close for actual if abs(it - expected[it_index]) > 0.00001 close = false;
    require(close, "% are % instead of %", name, actual, expected);
}

expect_same :: (name: string, actual: [] $T, expected: ..T) {
    same := actual.count == expected.count;
    if same for actual if it != expected[it_index] same = false;
    require(same, "% are % instead of %", name, actual, expected);
}

png :: (width: s32, colors: ..Color) -> [] u8 {
    image := Image.{data = as_bytes(colors), width = width, height = cast(s32) (colors.count / width)};
    bytes, error := export_image_to_memory(image, "png");
    require(!error, "the fixture could not write a picture: %", error);
    return bytes;
}

make_folder :: (name: string) {
    folder = Temporary.make_temp_dir(name);
    before_exit = remove_folder;
}

#scope_file

Temporary :: #import "Extensions/File";
