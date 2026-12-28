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

Cost :: struct {
    seconds: float64;
    bytes: s64;
    allocations: s64;
}

cost_so_far :: () -> Cost {
    HUNDRED_NANOSECONDS :: 0.0000001;
    created, ended, in_system, in_program: Win.FILETIME;
    Win.GetThreadTimes(Win.GetCurrentThread(), *created, *ended, *in_system, *in_program);
    seconds :: (time: Win.FILETIME) -> float64 { copy := time; return (cast(*s64) *copy).* * HUNDRED_NANOSECONDS; }
    return .{seconds(in_system) + seconds(in_program), requested_bytes, live_allocations};
}

expect_small_cost :: (name: string, start: Cost) {
    end := cost_so_far();
    require(end.allocations == start.allocations, "% left % allocations", name, end.allocations - start.allocations);
    require(end.bytes - start.bytes < 200_000_000, "% asked for % bytes", name, end.bytes - start.bytes);
    require(end.seconds - start.seconds < 1, "% took % seconds", name, end.seconds - start.seconds);
}

bytes_read_from_files :: () -> s64 {
    counters: IO_COUNTERS;
    require(GetProcessIoCounters(Win.GetCurrentProcess(), *counters) != 0, "Windows did not count the bytes read");
    return cast(s64) counters.ReadTransferCount;
}

repeated :: (text: string, count: s64) -> string {
    push_allocator(temp);
    list: String_Builder;
    for 1..count {
        if it > 1 append(*list, ",");
        append(*list, text);
    }
    return builder_to_string(*list);
}

NO_PICTURE_BYTES :: 3 << 20;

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
    x_half_way, y_half_way, z_half_way: Vector3;
}

TWO_FRAMES :: Two_Frames.[
    .{"an arm on a turned root that grows from nothing", .[0, 0, HALF_ROOT, HALF_ROOT], .[.{0, 0, 0}, .{1, 1, 1}], .[0, 0], .{0, 0.5, 0}, .{-0.5, 0, 0}, .{0, 0, 0.5}},
    .{"a turned arm that grows from a line", .[0, 0, 0, 1], .[.{0, 0, 1}, .{1, 1, 1}], .[90, 90], .{0, 0.5, 0}, .{-0.5, 0, 0}, .{0, 0, 1}},
    .{"an arm turned about Z on a root turned about X that grows from nothing", .[HALF_ROOT, 0, 0, HALF_ROOT], .[.{0, 0, 0}, .{1, 1, 1}], .[90, 90], .{0, 0, 0.5}, .{-0.5, 0, 0}, .{0, -0.5, 0}},
    .{"an arm that turns by 120 degrees while its root grows from nothing", .[0, 0, 0, 1], .[.{0, 0, 0}, .{1, 1, 1}], .[0, 120], .{0.25, 0.4330127, 0}, .{-0.4330127, 0.25, 0}, .{0, 0, 0.5}},
    .{"an arm that turns by 120 degrees while its root grows from a line", .[0, 0, 0, 1], .[.{0, 0, 1}, .{1, 1, 1}], .[0, 120], .{0.25, 0.4330127, 0}, .{-0.4330127, 0.25, 0}, .{0, 0, 1}},
    .{"a turned arm that grows from a line below a mirrored root", .[0, 0, 0, 1], .[.{-1, 0, 0}, .{-1, 1, 1}], .[90, 90], .{0, 0.5, 0}, .{1, 0, 0}, .{0, 0, 0.5}},
    .{"a turned arm below a mirrored root that shrinks to nothing", .[0, 0, 0, 1], .[.{-1, 1, 1}, .{0, 0, 0}], .[90, 90], .{0, 0.5, 0}, .{0.5, 0, 0}, .{0, 0, 0.5}},
    .{"an arm turned by 180 degrees on a root that is pressed flat", .[0, 0, 0, 1], .[.{1, 1, 1}, .{0, 1, 1}], .[180, 180], .{-0.5, 0, 0}, .{0, -1, 0}, .{0, 0, 1}},
    .{"an arm turned by 90 degrees whose root becomes its mirror image", .[0, 0, 0, 1], .[.{1, 1, 1}, .{-1, 1, 1}], .[90, 90], .{0, 1, 0}, .{0, 0, 0}, .{0, 0, 1}},
    .{"an arm turned by 90 degrees on a root turned about X that becomes its mirror image", .[HALF_ROOT, 0, 0, HALF_ROOT], .[.{1, 1, 1}, .{-1, 1, 1}], .[90, 90], .{0, 0, 1}, .{0, 0, 0}, .{0, -1, 0}},
    .{"an arm turned by 90 degrees whose root is mirrored along two axes", .[0, 0, 0, 1], .[.{1, 1, 1}, .{-1, 1, -1}], .[90, 90], .{0, 1, 0}, .{0, 0, 0}, .{0, 0, 0}},
    .{"an arm turned by 90 degrees whose root is flat and becomes wide along two axes and mirrored along one", .[0, 0, 0, 1], .[.{-1, 0, 0}, .{1, 1, 1}], .[90, 90], .{0, 0.5, 0}, .{0, 0, 0}, .{0, 0, 0.5}},
    .{"an arm that swings through the plane of the mirror", .[0, 0, 0, 1], .[.{1, 1, 1}, .{-1, 1, 1}], .[80, 100], .{0.1736482, 0.9848078, 0}, .{0, 0, 0}, .{0, 0, 1}},
    .{"an arm that turns past 45 degrees below a mirrored root", .[0, 0, 0, 1], .[.{-1, 1, 1}, .{-1, 1, 1}], .[30, 60], .{-HALF_ROOT, HALF_ROOT, 0}, .{HALF_ROOT, HALF_ROOT, 0}, .{0, 0, 1}},
    .{"an arm that turns by 120 degrees below a mirrored root", .[0, 0, 0, 1], .[.{-1, 1, 1}, .{-1, 1, 1}], .[30, 150], .{0, 1, 0}, .{1, 0, 0}, .{0, 0, 1}},
];

ANIMATIONS_PLAY :: #run is_built_for_vulkan();

is_built_for_vulkan :: () -> bool {
    Compiler :: #import "Compiler";
    for Compiler.get_build_options().compile_time_command_line if it == "mrkn_backend=d3d12" return false;
    return true;
}

blended :: (first: ModelAnimation, first_frame: float32, second: ModelAnimation, second_frame: float32, blend: float32) -> Model {
    bones := first.bone_count;
    model := Model.{
        skeleton = .{bones = NewArray(bones, BoneInfo), bind_pose = NewArray(bones, Transform)},
        current_pose = NewArray(bones, Transform),
        bone_matrices = NewArray(bones, Matrix)
    };
    played, error := update_model_animation(model, first, first_frame, second, second_frame, blend);
    require(played, "the animation does not play: %", error);
    return model;
}

axes_between :: (first: ModelAnimation, first_frame: float32, second: ModelAnimation, second_frame: float32, blend: float32, bone := 1) -> [9] float32 {
    m := blended(first, first_frame, second, second_frame, blend).bone_matrices[bone];
    return .[m._11, m._21, m._31, m._12, m._22, m._32, m._13, m._23, m._33];
}

axes_at :: (animation: ModelAnimation, frame: float32, bone := 1) -> [9] float32 {
    return axes_between(animation, frame, animation, frame, 0, bone);
}

expect_axes :: (name: string, actual: [9] float32, x: Vector3, y: Vector3, z: Vector3) {
    expect_floats(tprint("the axes of %", name), actual, x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z);
}

expect_end_of_blend :: (name: string, first: ModelAnimation, first_frame: float32, second: ModelAnimation, second_frame: s64, bone := 1) {
    pose := blended(first, first_frame, second, cast(float32) second_frame, 1).current_pose[bone];
    expect_transform(tprint("% at the end of a blend", name), pose, second.keyframe_poses[second_frame][bone]);
}

expect_half_way :: (frames: Two_Frames, animation: ModelAnimation, bone := 1) {
    if !ANIMATIONS_PLAY return;
    x, y, z := frames.x_half_way, frames.y_half_way, frames.z_half_way;
    require(animation.keyframe_poses.count == 2, "% has % frames", frames.name, animation.keyframe_poses.count);
    expect_axes(tprint("% half way", frames.name), axes_at(animation, 0.5, bone), x, y, z);
    expect_axes(tprint("% half way from the end to the start", frames.name), axes_at(animation, 1.5, bone), x, y, z);
    expect_axes(tprint("% in the middle of a blend", frames.name), axes_between(animation, 0, animation, 1, 0.5, bone), x, y, z);
    expect_end_of_blend(frames.name, animation, 0, animation, 1, bone);
    expect_end_of_blend(tprint("% from the end to the start", frames.name), animation, 1, animation, 0, bone);
}

THERE_AND_BACK_SIZES :: Vector3.[.{1, 1, 1}, .{1, 1, 1}, .{-1, 1, 1}, .{-1, 1, 1}, .{1, 1, 1}];
THERE_AND_BACK_TURNS :: float32.[0, 90, 90, 0, 0];

expect_still_at_the_end :: (animation: ModelAnimation) {
    if !ANIMATIONS_PLAY return;
    require(animation.keyframe_poses.count == 5, "there and back has % frames", animation.keyframe_poses.count);
    expect_axes("an arm between equal frames at the end and the start", axes_at(animation, 4.5), .{1, 0, 0}, .{0, 1, 0}, .{0, 0, 1});
}

make_folder :: (name: string) {
    folder = Temporary.make_temp_dir(name);
    before_exit = remove_folder;
}

#scope_file

IO_COUNTERS :: struct {
    ReadOperationCount, WriteOperationCount, OtherOperationCount: u64;
    ReadTransferCount, WriteTransferCount, OtherTransferCount: u64;
}

kernel32 :: #library,system "kernel32";
GetProcessIoCounters :: (process: Win.HANDLE, counters: *IO_COUNTERS) -> s32 #foreign kernel32;

Temporary :: #import "Extensions/File";
Win :: #import "Windows";
