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

expect_transform :: (name: string, actual: Transform, expected: Transform) {
    numbers :: (place: Transform) -> [12] float32 {
        x, y := vector3_rotate_by_quaternion(.{1, 0, 0}, place.rotation), vector3_rotate_by_quaternion(.{0, 1, 0}, place.rotation);
        return .[place.translation.x, place.translation.y, place.translation.z, x.x, x.y, x.z, y.x, y.y, y.z, place.scale.x, place.scale.y, place.scale.z];
    }
    expect_floats(tprint("place, X axis, Y axis and size of %", name), numbers(actual), ..numbers(expected));
}

HALF_ROOT :: 0.70710678;

Two_Frames :: struct {
    name: string;
    turn_of_root: [4] float32;
    sizes_of_root: [2] Vector3;
    turns_of_arm: [2] float32;
    x_half_way, y_half_way: Vector3;
}

TWO_FRAMES :: Two_Frames.[
    .{"an arm on a turned root that grows from nothing", .[0, 0, HALF_ROOT, HALF_ROOT], .[.{0, 0, 0}, .{1, 1, 1}], .[0, 0], .{0, 0.5, 0}, .{-0.5, 0, 0}},
    .{"a turned arm that grows from a line", .[0, 0, 0, 1], .[.{0, 0, 1}, .{1, 1, 1}], .[90, 90], .{0, 0.5, 0}, .{-0.5, 0, 0}},
    .{"an arm turned about Z on a root turned about X that grows from nothing", .[HALF_ROOT, 0, 0, HALF_ROOT], .[.{0, 0, 0}, .{1, 1, 1}], .[90, 90], .{0, 0, 0.5}, .{-0.5, 0, 0}},
    .{"a turned arm that grows from a line below a mirrored root", .[0, 0, 0, 1], .[.{-1, 0, 0}, .{-1, 1, 1}], .[90, 90], .{0, 0.5, 0}, .{1, 0, 0}},
    .{"an arm turned by 90 degrees whose root becomes its mirror image", .[0, 0, 0, 1], .[.{1, 1, 1}, .{-1, 1, 1}], .[90, 90], .{0, 1, 0}, .{0, 0, 0}},
    .{"an arm that swings through the plane of the mirror", .[0, 0, 0, 1], .[.{1, 1, 1}, .{-1, 1, 1}], .[80, 100], .{0.1736482, 0.9848078, 0}, .{0, 0, 0}},
    .{"an arm that turns past 45 degrees below a mirrored root", .[0, 0, 0, 1], .[.{-1, 1, 1}, .{-1, 1, 1}], .[30, 60], .{-HALF_ROOT, HALF_ROOT, 0}, .{HALF_ROOT, HALF_ROOT, 0}},
    .{"an arm that turns by 120 degrees below a mirrored root", .[0, 0, 0, 1], .[.{-1, 1, 1}, .{-1, 1, 1}], .[30, 150], .{0, 1, 0}, .{1, 0, 0}},
];

axes_half_way :: (first: Transform, second: Transform) -> x: Vector3, y: Vector3 {
    half_way := matrix_compose(
        lerp(first.translation, second.translation, 0.5),
        quaternion_slerp(first.rotation, second.rotation, 0.5),
        lerp(first.scale, second.scale, 0.5));
    return vector3_transform(.{1, 0, 0}, half_way), vector3_transform(.{0, 1, 0}, half_way);
}

expect_half_way :: (frames: Two_Frames, first: Transform, second: Transform) {
    x, y := axes_half_way(first, second);
    expect_floats(tprint("% half way: x and y of the arm", frames.name), .[x.x, x.y, x.z, y.x, y.y, y.z],
        frames.x_half_way.x, frames.x_half_way.y, frames.x_half_way.z, frames.y_half_way.x, frames.y_half_way.y, frames.y_half_way.z);
}

make_folder :: (name: string) {
    folder = Temporary.make_temp_dir(name);
    before_exit = remove_folder;
}

#scope_file

Temporary :: #import "Extensions/File";
