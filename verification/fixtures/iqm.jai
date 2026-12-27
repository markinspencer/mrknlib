#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "model_checks.jai";
mrknlib :: #import "mrknlib";

NAMES :: "\0skin.png\0root\0arm\0hand\0wave\0rest\0../skin.png\0";

Place :: enum {
    HEADER;
    NAMES;
    MESHES;
    TRIANGLES;
    ARRAYS;
    BONES;
    POSES;
    ANIMATIONS;
    FRAMES;
    POSITIONS;
    TEXCOORDS;
    NORMALS;
    COLORS;
    BONE_NUMBERS;
    BONE_WEIGHTS;
}

VERSION          :: 0;
FILE_SIZE        :: 1;
NAME_COUNT       :: 3;
MESH_COUNT       :: 5;
MESH_OFFSET      :: 6;
ARRAY_COUNT      :: 7;
VERTEX_COUNT     :: 8;
ARRAY_OFFSET     :: 9;
TRIANGLE_COUNT   :: 10;
TRIANGLE_OFFSET  :: 11;
BONE_COUNT       :: 13;
BONE_OFFSET      :: 14;
POSE_COUNT       :: 15;
POSE_OFFSET      :: 16;
ANIMATION_COUNT  :: 17;
ANIMATION_OFFSET :: 18;
FRAME_COUNT      :: 19;
FRAME_NUMBERS    :: 20;
FRAME_OFFSET     :: 21;
HEADER_NUMBERS   :: 27;

U8      :: 1;
FLOAT32 :: 7;

INFINITY_BITS :: 0x7f80_0000;

Sample :: struct {
    bytes: [] u8;
    places: [#run enum_highest_value(Place) + 1] s64;
}

name_offset :: (name: string) -> u32 {
    at := find_index_from_left(NAMES, tprint("\0%\0", name));
    require(at >= 0, "the sample has no name %", name);
    return cast(u32) at + 1;
}

number_at :: (sample: Sample, place: Place, index: s64) -> *u32 {
    return xx (sample.bytes.data + sample.places[place] + 4 * index);
}

make_sample :: () -> Sample {
    push_allocator(temp);
    sample: Sample;
    bytes: [..] u8;
    header: [HEADER_NUMBERS] u32;

    add :: (values: [] $T, place: Place) #expand {
        while bytes.count % 4 array_add(*bytes, 0);
        sample.places[place] = bytes.count;
        array_add(*bytes, ..as_bytes(values));
    }
    add_u32 :: (numbers: ..u32) #expand { array_add(*bytes, ..as_bytes(numbers)); }
    add_floats :: (numbers: ..float32) #expand { array_add(*bytes, ..as_bytes(numbers)); }
    bits :: (value: float32) -> u32 { copy := value; return (cast(*u32) *copy).*; }

    array_add(*bytes, ..cast([] u8) "INTERQUAKEMODEL\0");
    add(header, .HEADER);
    add(cast([] u8) NAMES, .NAMES);
    add(float32.[0, 0, 0, 2, 0, 0, 0, 3, 0, 5, 5, 5, 6, 5, 5, 6, 6, 5, 5, 6, 5], .POSITIONS);
    add(float32.[0, 0, 0.5, 0, 0, 1, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8], .TEXCOORDS);
    add(float32.[0, 0, 1, 0, 0, 1, 0, 0, 1, 1, 0, 0, 0, 1, 0, 0, -1, 0, -1, 0, 0], .NORMALS);
    add(u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28], .COLORS);
    add(u8.[0, 0, 0, 0, 1, 0, 0, 0, 1, 2, 0, 0, 2, 0, 0, 0, 2, 0, 0, 0, 2, 1, 0, 9, 0, 0, 0, 0], .BONE_NUMBERS);
    add(u8.[255, 0, 0, 0, 255, 0, 0, 0, 204, 51, 0, 0, 255, 0, 0, 0, 255, 0, 0, 0, 51, 204, 0, 0, 255, 0, 0, 0], .BONE_WEIGHTS);
    add(u32.[0, 1, 2, 3, 4, 5, 3, 5, 6], .TRIANGLES);
    add(u32.[
        0, name_offset("skin.png"), 0, 3, 0, 1,
        0, 0,                       3, 4, 1, 2], .MESHES);
    arrays := u32.[
        0, 0, FLOAT32, 3, cast(u32) sample.places[Place.POSITIONS],
        1, 0, FLOAT32, 2, cast(u32) sample.places[Place.TEXCOORDS],
        2, 0, FLOAT32, 3, cast(u32) sample.places[Place.NORMALS],
        6, 0, U8,      4, cast(u32) sample.places[Place.COLORS],
        4, 0, U8,      4, cast(u32) sample.places[Place.BONE_NUMBERS],
        5, 0, U8,      4, cast(u32) sample.places[Place.BONE_WEIGHTS]];
    add(arrays, .ARRAYS);

    NO_PARENT :: 0xffff_ffff;
    add(u32.[name_offset("root"), NO_PARENT], .BONES);
    add_floats(1, 0, 0, 0, 0, HALF_ROOT, HALF_ROOT, 2, 2, 2);
    add_u32(name_offset("arm"), 0);
    add_floats(1, 0, 0, HALF_ROOT, 0, 0, HALF_ROOT, 1, 1, 1);
    add_u32(name_offset("hand"), 1);
    add_floats(0, 0, 3, 0, 0, 0, 1, 1, 0.5, 1);

    MOVES_X :: 1 << 0;
    MOVES_Z :: 1 << 2;
    TURNS_Z :: 1 << 5;
    TURNS_W :: 1 << 6;
    SCALES_X :: 1 << 7;
    add(u32.[NO_PARENT, MOVES_X], .POSES);
    add_floats(0, 0, 0, 0, 0, 0, 1, 2, 2, 2);
    add_floats(0.5, 9, 9, 9, 9, 9, 9, 9, 9, 9);
    add_u32(0, TURNS_Z | TURNS_W);
    add_floats(1, 0, 0, 0, 0, 0, 0, 1, 1, 1);
    add_floats(9, 9, 9, 9, 9, 0.001, 0.001, 9, 9, 9);
    add_u32(1, MOVES_Z | SCALES_X);
    add_floats(1, 0, 3, 0, 0, 0, 1, 1, 1, 1);
    add_floats(9, 9, -1, 9, 9, 9, 9, 1, 9, 9);

    add(u32.[
        name_offset("wave"), 0, 2, bits(24), 0,
        name_offset("rest"), 2, 1, bits(24), 0], .ANIMATIONS);
    add(u16.[
        0, 0, 1000, 0, 0,
        4, 1000, 1000, 2, 1,
        2, 0, 500, 1, 0], .FRAMES);
    while bytes.count % 4 array_add(*bytes, 0);
    sample.bytes = bytes;

    set :: (sample: Sample, first: s64, numbers: ..s64) {
        for numbers number_at(sample, .HEADER, first + it_index).* = xx it;
    }
    places := sample.places;
    set(sample, VERSION, 2, bytes.count);
    set(sample, NAME_COUNT, NAMES.count, places[Place.NAMES]);
    set(sample, MESH_COUNT, 2, places[Place.MESHES]);
    set(sample, ARRAY_COUNT, 6, 7, places[Place.ARRAYS]);
    set(sample, TRIANGLE_COUNT, 3, places[Place.TRIANGLES]);
    set(sample, BONE_COUNT, 3, places[Place.BONES]);
    set(sample, POSE_COUNT, 3, places[Place.POSES]);
    set(sample, ANIMATION_COUNT, 2, places[Place.ANIMATIONS]);
    set(sample, FRAME_COUNT, 3, 5, places[Place.FRAMES]);
    return sample;
}

open :: (bytes: [] u8, file_name := "sample.iqm") -> mrknlib.Iqm_File, error: string {
    file, error := mrknlib.open_iqm(bytes, file_name);
    return file, error;
}

model_from :: (bytes: [] u8) -> Model, error: string {
    push_allocator(counting);
    file, error := open(bytes);
    if error return .{}, error;
    model:, error = mrknlib.iqm_model(*file);
    return model, error;
}

animations_from :: (bytes: [] u8) -> [] ModelAnimation, error: string {
    push_allocator(counting);
    file, error := open(bytes);
    if error return .[], error;
    animations:, error = mrknlib.iqm_animations(*file);
    return animations, error;
}

free_animations :: (animations: [] ModelAnimation) {
    push_allocator(counting);
    for animations {
        free(it.name);
        for pose: it.keyframe_poses array_free(pose);
        array_free(it.keyframe_poses);
    }
    array_free(animations);
}

expect_model :: (name: string, sample: Sample, meshes: s64) -> Model {
    model, error := model_from(place_before_guard_page(sample.bytes));
    require(!error, "%: %", name, error);
    require(model.meshes.count == meshes && model.mesh_material.count == meshes, "% has % meshes and % material numbers instead of %",
        name, model.meshes.count, model.mesh_material.count, meshes);
    return model;
}

expect_place :: (name: string, actual: Transform, expected: ..float32) {
    expect_transform(name, actual, (cast(*Transform) expected.data).*);
}

check_meshes :: () {
    model := expect_model("the sample", make_sample(), 2);
    first, second := model.meshes[0], model.meshes[1];
    require(first.vertex_count == 3 && first.triangle_count == 1 && second.vertex_count == 4 && second.triangle_count == 2,
        "the meshes have % and % vertices, % and % triangles", first.vertex_count, second.vertex_count, first.triangle_count, second.triangle_count);
    expect_floats("the positions of mesh 0", first.vertices, 0, 0, 0, 2, 0, 0, 0, 3, 0);
    expect_floats("the positions of mesh 1", second.vertices, 5, 5, 5, 6, 5, 5, 6, 6, 5, 5, 6, 5);
    expect_floats("the texture coordinates of mesh 0", first.texcoords, 0, 0, 0.5, 0, 0, 1);
    expect_floats("the texture coordinates of mesh 1", second.texcoords, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8);
    expect_floats("the normals of mesh 1", second.normals, 1, 0, 0, 0, 1, 0, 0, -1, 0, -1, 0, 0);
    expect_same("the colors of mesh 1", second.colors, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28);
    expect_same("the indices of mesh 0", first.indices, 2, 1, 0);
    expect_same("the indices of mesh 1", second.indices, 2, 1, 0, 3, 2, 0);
    expect_same("the materials", model.mesh_material, 0, 1);
    require(model.materials.count == 2, "two meshes have % materials", model.materials.count);
    require(!model.id && !first.id, "the reader gave out numbers");

    expect_same("the bone numbers of mesh 0", first.bone_indices, 0, 0, 0, 0, 1, 0, 0, 0, 1, 2, 0, 0);
    expect_floats("the bone weights of mesh 0", first.bone_weights, 1, 0, 0, 0, 1, 0, 0, 0, 0.8, 0.2, 0, 0);
    expect_same("the bone numbers of mesh 1", second.bone_indices, 2, 0, 0, 0, 2, 0, 0, 0, 2, 1, 0, 0, 0, 0, 0, 0);
    expect_floats("the bone weights of mesh 1", second.bone_weights, 1, 0, 0, 0, 1, 0, 0, 0, 0.2, 0.8, 0, 0, 1, 0, 0, 0);
    require(first.bone_count == 3 && second.bone_count == 3, "the meshes have % and % bones", first.bone_count, second.bone_count);
    free_model(model);
}

check_skeleton :: () {
    model := expect_model("the sample", make_sample(), 2);
    bones := model.skeleton.bones;
    require(bones.count == 3 && bones[0].name == "root" && bones[1].name == "arm" && bones[2].name == "hand", "the bones are %", bones);
    require(bones[0].parent == -1 && bones[1].parent == 0 && bones[2].parent == 1, "the bones have wrong parents: %", bones);
    require(model.skeleton.bind_pose.count == 3 && model.current_pose.count == 3 && model.bone_matrices.count == 3, "a list of the skeleton is too short");
    for pose: ModelAnimPose.[model.skeleton.bind_pose, model.current_pose] {
        expect_place("the root", pose[0], 1, 0, 0, 0, 0, HALF_ROOT, HALF_ROOT, 2, 2, 2);
        expect_place("the arm", pose[1], 1, 2, 0, 0.5, 0.5, 0.5, 0.5, 2, 2, 2);
        expect_place("the hand", pose[2], 7, 2, 0, 0.5, 0.5, 0.5, 0.5, 2, 1, 2);
    }
    for model.bone_matrices require(it == Matrix4_Identity, "a bone starts with the matrix %", it);
    free_model(model);
}

Chain :: struct {
    name: string;
    size_of_root: Vector3;
    turn_of_arm: [4] float32;
    size_of_arm: Vector3;
    arm, hand: [10] float32;
}

CHAINS :: Chain.[
    .{"a chain that is twice as large", .{2, 2, 2}, .[0, 0, HALF_ROOT, HALF_ROOT], .{1, 1, 1},
        .[2, 0, 0, 0, 0, HALF_ROOT, HALF_ROOT, 2, 2, 2], .[2, 2, 0, 0, 0, HALF_ROOT, HALF_ROOT, 2, 2, 2]},
    .{"a quarter turn in a chain that is twice as wide", .{2, 1, 1}, .[0, 0, HALF_ROOT, HALF_ROOT], .{1, 1, 1},
        .[2, 0, 0, 0, 0, HALF_ROOT, HALF_ROOT, 1, 2, 1], .[2, 1, 0, 0, 0, HALF_ROOT, HALF_ROOT, 1, 2, 1]},
    .{"an eighth of a turn in a chain that is twice as wide", .{2, 1, 1}, .[0, 0, 0.3826834, 0.9238795], .{1, 1, 1},
        .[2, 0, 0, 0, 0, 0.2297529, 0.9732490, 1.5811388, 1.264911, 1], .[3.4142137, 0.7071068, 0, 0, 0, 0.2297529, 0.9732490, 1.5811388, 1.264911, 1]},
    .{"a turn of zeros", .{1, 1, 1}, .[0, 0, 0, 0], .{1, 1, 1},
        .[1, 0, 0, 0, 0, 0, 1, 1, 1, 1], .[2, 0, 0, 0, 0, 0, 1, 1, 1, 1]},
    .{"a mirrored arm", .{1, 1, 1}, .[0, 0, 0, 1], .{-1, 1, 1},
        .[1, 0, 0, 0, 0, 0, 1, -1, 1, 1], .[0, 0, 0, 0, 0, 0, 1, -1, 1, 1]},
    .{"a quarter turn in a mirrored chain", .{-1, 1, 1}, .[0, 0, HALF_ROOT, HALF_ROOT], .{1, 1, 1},
        .[-1, 0, 0, 0, 0, -HALF_ROOT, HALF_ROOT, -1, 1, 1], .[-1, 1, 0, 0, 0, -HALF_ROOT, HALF_ROOT, -1, 1, 1]},
    .{"a mirror along X inside a mirror along Y", .{1, -1, 1}, .[0, 0, 0, 1], .{-2, 1, 1},
        .[1, 0, 0, 0, 0, 0, 1, -2, -1, 1], .[-1, 0, 0, 0, 0, 0, 1, -2, -1, 1]},
];

check_chains :: () {
    set_place :: (sample: Sample, bone: s64, place: ..float32) {
        for place {
            (cast(*float32) number_at(sample, .BONES, 12 * bone + 2 + it_index)).* = it;
            (cast(*float32) number_at(sample, .POSES, 22 * bone + 2 + it_index)).* = it;
        }
        number_at(sample, .POSES, 22 * bone + 1).* = 0;
    }
    for CHAINS {
        sample := make_sample();
        number_at(sample, .HEADER, FRAME_NUMBERS).* = 0;
        size, turn, arm := it.size_of_root, it.turn_of_arm, it.size_of_arm;
        set_place(sample, 0, 0, 0, 0, 0, 0, 0, 1, size.x, size.y, size.z);
        set_place(sample, 1, 1, 0, 0, turn[0], turn[1], turn[2], turn[3], arm.x, arm.y, arm.z);
        set_place(sample, 2, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1);
        model := expect_model(it.name, sample, 2);
        animations, error := animations_from(sample.bytes);
        require(!error && animations.count == 2, "%: %", it.name, error);
        for pose: ModelAnimPose.[model.skeleton.bind_pose, animations[0].keyframe_poses[1]] {
            expect_place(tprint("the arm of %", it.name), pose[1], ..it.arm);
            expect_place(tprint("the hand of %", it.name), pose[2], ..it.hand);
        }
        free_animations(animations);
        free_model(model);
    }
}

set_channel :: (sample: Sample, bone: s64, part: s64, first: float32, second: float32) {
    (cast(*float32) number_at(sample, .POSES, 22 * bone + 2 + part)).* = first;
    (cast(*float32) number_at(sample, .POSES, 22 * bone + 12 + part)).* = second - first;
}

check_half_way :: () {
    for frames: TWO_FRAMES {
        sample := make_sample();
        for bone: 0..2 for part: 0..9 set_channel(sample, bone, part, ifx part < 6 then 0 else 1, 0);
        for frames.turn_of_root set_channel(sample, 0, 3 + it_index, it, it);
        half_turns := float32.[frames.turns_of_arm[0] * PI / 360, frames.turns_of_arm[1] * PI / 360];
        set_channel(sample, 1, 5, sin(half_turns[0]), sin(half_turns[1]));
        set_channel(sample, 1, 6, cos(half_turns[0]), cos(half_turns[1]));
        for part: 0..2 set_channel(sample, 0, 7 + part, frames.sizes_of_root[0].component[part], frames.sizes_of_root[1].component[part]);
        number_at(sample, .POSES, 1).* = 0b11_1000_0000;
        number_at(sample, .POSES, 23).* = 0b110_0000;
        number_at(sample, .POSES, 45).* = 0;
        numbers := cast(*u16) number_at(sample, .FRAMES, 0);
        for 0..9 numbers[it] = cast(u16) (it / 5);
        animations, error := animations_from(sample.bytes);
        require(!error, "%: %", frames.name, error);
        expect_half_way(frames, animations[0]);
        free_animations(animations);
    }
}

check_end_to_start :: () {
    sample := make_sample();
    for bone: 0..2 for part: 0..9 set_channel(sample, bone, part, ifx part < 6 then 0 else 1, 0);
    set_channel(sample, 0, 7, 1, -1);
    set_channel(sample, 1, 5, 0, HALF_ROOT);
    set_channel(sample, 1, 6, 1, HALF_ROOT);
    number_at(sample, .POSES, 1).* = 0b1000_0000;
    number_at(sample, .POSES, 23).* = 0b110_0000;
    number_at(sample, .POSES, 45).* = 0;
    numbers := cast(*u16) number_at(sample, .FRAMES, 0);
    for size, frame: THERE_AND_BACK_SIZES {
        numbers[3 * frame] = ifx size.x < 0 then 1;
        for 1..2 numbers[3 * frame + it] = ifx THERE_AND_BACK_TURNS[frame] then 1;
    }
    number_at(sample, .HEADER, FRAME_COUNT).* = 5;
    number_at(sample, .HEADER, FRAME_NUMBERS).* = 3;
    number_at(sample, .ANIMATIONS, 2).* = 5;
    animations, error := animations_from(sample.bytes);
    require(!error, "there and back: %", error);
    expect_still_at_the_end(animations[0]);
    free_animations(animations);
}

check_animations :: () {
    animations, error := animations_from(place_before_guard_page(make_sample().bytes));
    require(!error && animations.count == 2, "the sample gives % animations and the error \"%\"", animations.count, error);
    wave, rest := animations[0], animations[1];
    require(wave.name == "wave" && rest.name == "rest", "the animations are % and %", wave.name, rest.name);
    require(wave.bone_count == 3 && wave.keyframe_poses.count == 2 && rest.keyframe_poses.count == 1, "% bones, % and % frames",
        wave.bone_count, wave.keyframe_poses.count, rest.keyframe_poses.count);
    expect_place("the root in frame 0", wave.keyframe_poses[0][0], 0, 0, 0, 0, 0, 0, 1, 2, 2, 2);
    expect_place("the arm in frame 0", wave.keyframe_poses[0][1], 2, 0, 0, 0, 0, 0, 1, 2, 2, 2);
    expect_place("the hand in frame 0", wave.keyframe_poses[0][2], 4, 0, 6, 0, 0, 0, 1, 2, 2, 2);
    expect_place("the root in frame 1", wave.keyframe_poses[1][0], 2, 0, 0, 0, 0, 0, 1, 2, 2, 2);
    expect_place("the arm in frame 1", wave.keyframe_poses[1][1], 4, 0, 0, 0, 0, HALF_ROOT, HALF_ROOT, 2, 2, 2);
    expect_place("the hand in frame 1", wave.keyframe_poses[1][2], 4, 2, 2, 0, 0, HALF_ROOT, HALF_ROOT, 4, 2, 2);
    expect_place("the hand at rest", rest.keyframe_poses[0][2], 5, 0, 4, 0, 0, 0, 1, 2, 2, 2);
    free_animations(animations);

    alone := make_sample();
    for count: s64.[NAME_COUNT, MESH_COUNT, ARRAY_COUNT, VERTEX_COUNT, TRIANGLE_COUNT, BONE_COUNT] number_at(alone, .HEADER, count).* = 0;
    for 0..1 number_at(alone, .ANIMATIONS, 5 * it).* = 0;
    animations, error = animations_from(alone.bytes);
    require(!error && animations.count == 2 && !animations[0].name, "a file with nothing but animations gives % and the error \"%\"", animations.count, error);
    free_animations(animations);
    _, error = model_from(alone.bytes);
    require(contains(error, "no mesh"), "a file with nothing but animations gives the model error \"%\"", error);
}

check_pictures :: () {
    push_allocator(counting);
    RED :: Color.{250, 10, 20, 255};
    save_file_data(in_folder("skin.png"), png(1, RED,, allocator = temp));
    sample := make_sample();
    file, error := open(sample.bytes, in_folder("model.iqm"));
    require(!error, "the sample: %", error);
    image:, error = mrknlib.iqm_image(*file, 0);
    require(!error && image.width == 1 && get_image_color(image, 0, 0) == RED, "the picture of mesh 0 is % and the error \"%\"", image, error);
    unload_image(image);
    image, error = mrknlib.iqm_image(*file, 1);
    require(!error && !image.data, "a mesh without a picture gives the error \"%\"", error);

    for folder_of_model: string.["", "gone/"] {
        file, error = open(sample.bytes, in_folder(tprint("%model.iqm", folder_of_model)));
        file.allowance.picture_bytes = 0;
        image, error = mrknlib.iqm_image(*file, 0);
        require(contains(error, "4 GiB") && !image.data, "a picture past the limit gives the error \"%\"", error);
    }

    number_at(sample, .MESHES, 1).* = name_offset("../skin.png");
    file, error = open(sample.bytes, in_folder("model.iqm"));
    image, error = mrknlib.iqm_image(*file, 0);
    require(contains(error, "outside the folder") && !image.data, "a picture above the model gives the error \"%\"", error);
}

check_repeated_broken_picture :: () {
    save_file_data(in_folder("skin.png"), NewArray(NO_PICTURE_BYTES, u8));
    file, error := open(make_sample().bytes, in_folder("model.iqm"));
    require(!error, "the sample: %", error);
    start := cost_so_far();
    for 1..100 {
        image:, error = mrknlib.iqm_image(*file, 0,, counting);
        require(contains(error, "skin.png") && !image.data, "use % of a broken picture gives the error \"%\"", it, error);
    }
    expect_small_cost("a broken picture that is used 100 times", start);
}

check_left_out_parts :: () {
    MESH_NUMBERS :: 6;
    ARRAY_NUMBERS :: 5;
    sample := make_sample();
    number_at(sample, .MESHES, 5).* = 0;
    model := expect_model("a mesh without triangles", sample, 1);
    expect_same("the material of the mesh after it", model.mesh_material, 1);
    require(messages.count == 1 && begins_with(messages[0], "sample.iqm: 1 meshes"), "the messages are %", messages);
    free_model(model);
    forget_messages();

    sample = make_sample();
    for array: 1..5 number_at(sample, .ARRAYS, ARRAY_NUMBERS * array + 2).* = 8;
    model = expect_model("unusual number types", sample, 2);
    mesh := model.meshes[0];
    require(!mesh.texcoords && !mesh.normals && !mesh.colors && !mesh.bone_indices && !mesh.bone_weights, "values of an unusual type were read");
    require(messages.count == 5, "% messages for 5 arrays: %", messages.count, messages);
    free_model(model);
    forget_messages();

    sample = make_sample();
    number_at(sample, .HEADER, BONE_COUNT).* = 0;
    model = expect_model("a file without bones", sample, 2);
    require(!model.skeleton.bones && !model.meshes[0].bone_indices && !model.meshes[0].bone_weights && !model.meshes[0].bone_count,
        "a file without bones ties vertices to bones");
    free_model(model);
}

Damage :: struct {
    place: Place;
    index: s64;
    value: u32;
    in_model: string;
    in_animations: string;
}

DAMAGES :: Damage.[
    .{.HEADER, VERSION, 1, "version 1", "version 1"},
    .{.HEADER, FILE_SIZE, 100000, "promises 100000 bytes", "promises 100000 bytes"},
    .{.HEADER, NAME_COUNT, 0xffff_ffff, "names reach past", "names reach past"},
    .{.HEADER, NAME_COUNT, 5, "bones[0]: Its name starts at byte 10", "animations[0]: Its name starts at byte 24"},
    .{.HEADER, MESH_COUNT, 0xffff_ffff, "meshes reach past", ""},
    .{.HEADER, MESH_COUNT, 0, "no mesh", ""},
    .{.HEADER, MESH_OFFSET, 0xffff_ffff, "meshes reach past", ""},
    .{.HEADER, ARRAY_COUNT, 0xffff_ffff, "vertex arrays reach past", ""},
    .{.HEADER, ARRAY_COUNT, 0, "no positions", ""},
    .{.HEADER, ARRAY_OFFSET, 0xffff_fff0, "vertex arrays reach past", ""},
    .{.HEADER, VERTEX_COUNT, 0xffff_ffff, "positions reach past", ""},
    .{.HEADER, VERTEX_COUNT, 6, "meshes[1]: It uses the vertices up to 6, but there are only 6", ""},
    .{.HEADER, TRIANGLE_COUNT, 0xffff_ffff, "triangles reach past", ""},
    .{.HEADER, TRIANGLE_COUNT, 2, "meshes[1]: It uses the triangles up to 2, but there are only 2", ""},
    .{.HEADER, TRIANGLE_OFFSET, 0x7fff_ffff, "triangles reach past", ""},
    .{.HEADER, BONE_COUNT, 0xffff_ffff, "bones reach past", ""},
    .{.HEADER, BONE_COUNT, 2, "Vertex 2 hangs on the bone 2, but there are only 2", ""},
    .{.HEADER, BONE_OFFSET, 0xffff_ffff, "bones reach past", ""},
    .{.HEADER, POSE_COUNT, 0xffff_ffff, "", "bones of the animations reach past"},
    .{.HEADER, POSE_COUNT, 0, "", "no bones"},
    .{.HEADER, POSE_COUNT, 2, "", "Each of its frames has 5 numbers, but its bones need 3"},
    .{.HEADER, POSE_OFFSET, 0xffff_ffff, "", "bones of the animations reach past"},
    .{.HEADER, ANIMATION_COUNT, 0xffff_ffff, "", "animations reach past"},
    .{.HEADER, ANIMATION_OFFSET, 0xffff_ffff, "", "animations reach past"},
    .{.HEADER, FRAME_COUNT, 0xffff_ffff, "", "frames reach past"},
    .{.HEADER, FRAME_COUNT, 1, "", "animations[0]: It uses the frames up to 1, but there are only 1"},
    .{.HEADER, FRAME_NUMBERS, 0xffff_ffff, "", "frames reach past"},
    .{.HEADER, FRAME_NUMBERS, 4, "", "Each of its frames has 4 numbers, but its bones need 5"},
    .{.HEADER, FRAME_OFFSET, 0xffff_ffff, "", "frames reach past"},
    .{.MESHES, 2, 0xffff_ffff, "meshes[0]: It uses the vertices", ""},
    .{.MESHES, 3, 0xffff_ffff, "meshes[0]: It uses the vertices", ""},
    .{.MESHES, 4, 0xffff_ffff, "meshes[0]: It uses the triangles", ""},
    .{.MESHES, 5, 0xffff_ffff, "meshes[0]: It uses the triangles", ""},
    .{.TRIANGLES, 1, 3, "meshes[0]: triangles[0] uses the vertex 3, but the mesh has only 0 to 2", ""},
    .{.TRIANGLES, 8, 2, "meshes[1]: triangles[2] uses the vertex 2, but the mesh has only 3 to 6", ""},
    .{.TRIANGLES, 3, 0xffff_ffff, "triangles[1] uses the vertex 4294967295", ""},
    .{.ARRAYS, 2, U8, "no positions", ""},
    .{.ARRAYS, 3, 2, "no positions", ""},
    .{.ARRAYS, 4, 0xffff_ffff, "positions reach past", ""},
    .{.ARRAYS, 29, 0xffff_ffff, "bone weights reach past", ""},
    .{.POSITIONS, 4, INFINITY_BITS, "positions have a value for vertex 1 that is not finite", ""},
    .{.TEXCOORDS, 13, 0x7fc0_0000, "texture coordinates have a value for vertex 6 that is not finite", ""},
    .{.BONE_NUMBERS, 1, 3, "Vertex 1 hangs on the bone 3, but there are only 3", ""},
    .{.BONES, 0, 0xffff_ffff, "bones[0]: Its name", ""},
    .{.BONES, 1, 0, "bones[0]: Its parent 0", ""},
    .{.BONES, 13, 2, "bones[1]: Its parent 2", ""},
    .{.BONES, 2, INFINITY_BITS, "bones[0]: Its place is not a finite number", ""},
    .{.BONES, 5, INFINITY_BITS, "bones[0]: Its place is not a finite number", ""},
    .{.BONES, 10, 0x7f00_0000, "bones[2]: Its place is not a finite number", ""},
    .{.POSES, 0, 0, "", "bones[0] of the animations: Its parent 0"},
    .{.POSES, 22, 1, "", "bones[1] of the animations: Its parent 1"},
    .{.POSES, 1, 3, "", "its bones need 6"},
    .{.POSES, 2, INFINITY_BITS, "", "animations[0]: frame 0, bone 0: Its place is not a finite number"},
    .{.ANIMATIONS, 0, 0xffff_ffff, "", "animations[0]: Its name"},
    .{.ANIMATIONS, 1, 0xffff_ffff, "", "animations[0]: It uses the frames"},
    .{.ANIMATIONS, 7, 0xffff_ffff, "", "animations[1]: It uses the frames"},
];

expect_errors :: (name: string, bytes: [] u8, in_model: string, in_animations: string) {
    before := live_allocations;
    largest_request = 0;
    model, model_error := model_from(bytes);
    if in_model require(contains(model_error, in_model) && !model.meshes, "%: the model gives the error \"%\" instead of \"%\"", name, model_error, in_model);
    else require(!model_error, "%: the model gives the error \"%\"", name, model_error);
    if !model_error free_model(model);
    animations, error := animations_from(bytes);
    if in_animations require(contains(error, in_animations) && !animations, "%: the animations give the error \"%\" instead of \"%\"", name, error, in_animations);
    else require(!error, "%: the animations give the error \"%\"", name, error);
    if !error free_animations(animations);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
    require(largest_request < 1 << 16, "% allocated % bytes", name, largest_request);
}

check_damaged_numbers :: () {
    for DAMAGES {
        sample := make_sample();
        number_at(sample, it.place, it.index).* = it.value;
        expect_errors(tprint("% number % set to %", it.place, it.index, it.value), place_before_guard_page(sample.bytes), it.in_model, it.in_animations);
        reset_temporary_storage();
        forget_messages();
    }
}

check_cut_files :: () {
    size := make_sample().bytes.count;
    for 1..size - 1 {
        sample := make_sample();
        reason := ifx it < 16 then "not an IQM file" else ifx it < 124 then "cut off inside the header" else "header promises";
        expect_errors(tprint("a file cut to % bytes", it), place_before_guard_page(array_view(sample.bytes, 0, it)), reason, reason);
        if it >= 124 {
            number_at(sample, .HEADER, FILE_SIZE).* = cast(u32) it;
            cut := place_before_guard_page(array_view(sample.bytes, 0, it));
            before := live_allocations;
            model, model_error := model_from(cut);
            if !model_error free_model(model);
            animations, error := animations_from(cut);
            if !error free_animations(animations);
            end_of_bones := sample.places[Place.POSES];
            end_of_frames := sample.places[Place.FRAMES] + 3 * 5 * size_of(u16);
            require(!model_error == (it >= end_of_bones), "a file cut to % bytes with the right size gives the model error \"%\"", it, model_error);
            require(!error == (it >= end_of_frames), "a file cut to % bytes with the right size gives the error \"%\"", it, error);
            require(live_allocations == before, "a file cut to % bytes left memory behind", it);
        }
        reset_temporary_storage();
        forget_messages();
    }
}

check_changed_bits :: () {
    size := make_sample().bytes.count;
    accepted, refused: s64;
    for index: 0..size - 1 for bit: 0..7 {
        damaged := place_before_guard_page(make_sample().bytes);
        damaged[index] ^= cast(u8) (1 << bit);
        before := live_allocations;
        model, model_error := model_from(damaged);
        for model.meshes {
            for corner: it.indices require(corner < it.vertex_count, "byte % gave an index past the last vertex", index);
            for bone: it.bone_indices require(bone < model.skeleton.bones.count, "byte % gave a bone past the last one", index);
        }
        if !model_error free_model(model);
        animations, error := animations_from(damaged);
        if !error free_animations(animations);
        if model_error || error refused += 1; else accepted += 1;
        require(live_allocations == before, "a file with byte % damaged left memory behind", index);
        reset_temporary_storage();
        forget_messages();
    }
    print("% changed bits refused, % still a model\n", refused, accepted);
}

check_limits :: () {
    before := live_allocations;
    sample := make_sample();
    for pose: 0..2 number_at(sample, .POSES, 22 * pose + 1).* = 0;
    number_at(sample, .HEADER, FRAME_COUNT).* = 0xffff_ffff;
    number_at(sample, .HEADER, FRAME_NUMBERS).* = 0;
    error: string;
    for frames: u32.[1048577, 18000000, 0xffff_ffff] {
        number_at(sample, .ANIMATIONS, 2).* = frames;
        start := cost_so_far();
        _, error = animations_from(sample.bytes);
        require(contains(error, "more than 1,048,576 frames"), "% frames without numbers give the error \"%\"", frames, error);
        expect_small_cost(tprint("% frames without numbers", frames), start);
    }

    MANY_BONES :: 17;
    root := as_bytes([] u32.{22, number_at(sample, .POSES, 0)});
    number_at(sample, .HEADER, POSE_OFFSET).* = xx sample.bytes.count;
    number_at(sample, .HEADER, POSE_COUNT).* = MANY_BONES;
    number_at(sample, .HEADER, FILE_SIZE).* = xx (sample.bytes.count + MANY_BONES * root.count);
    number_at(sample, .ANIMATIONS, 2).* = 1048576;
    many_roots: [..] u8;
    array_add(*many_roots, ..sample.bytes);
    for 1..MANY_BONES array_add(*many_roots, ..root);
    start := cost_so_far();
    _, error = animations_from(many_roots);
    require(contains(error, "134,217,728 steps"), "17 bones in 1048576 frames give the error \"%\"", error);
    expect_small_cost("17 bones in 1048576 frames", start);

    FRAMES_OF_BOTH :: 3;
    for room: 0..FRAMES_OF_BOTH {
        file:, error = open(make_sample().bytes);
        file.allowance.frames = room;
        error = animations_from_file(*file);
        require(ifx room < FRAMES_OF_BOTH then contains(error, "1,048,576 frames") else !error, "room for % frames gives the error \"%\"", room, error);
    }
    CHECKED_ARRAYS :: 3;
    VERTICES :: 7;
    for steps: s64.[CHECKED_ARRAYS * VERTICES - 1, CHECKED_ARRAYS * VERTICES] {
        file:, error = open(make_sample().bytes);
        file.allowance.steps = steps;
        error = model_from_file(*file);
        require(ifx steps < CHECKED_ARRAYS * VERTICES then contains(error, "134,217,728 steps") else !error, "% steps give the error \"%\"", steps, error);
    }
    BONES :: 3;
    STEPS_OF_A_BONE :: 8;
    for steps: s64.[FRAMES_OF_BOTH * BONES * STEPS_OF_A_BONE - 1, FRAMES_OF_BOTH * BONES * STEPS_OF_A_BONE] {
        file:, error = open(make_sample().bytes);
        file.allowance.steps = steps;
        error = animations_from_file(*file);
        require(ifx steps % 2 then contains(error, "134,217,728 steps") else !error, "% steps give the animation error \"%\"", steps, error);
    }
    require(live_allocations == before, "% allocations are left after the limits", live_allocations - before);

    expect_every_limit("the animations", animations_from_file);
    expect_every_limit("the model", model_from_file);
}

animations_from_file :: (file: *mrknlib.Iqm_File) -> error: string {
    animations, error := mrknlib.iqm_animations(file,, counting);
    if !error free_animations(animations);
    return error;
}

model_from_file :: (file: *mrknlib.Iqm_File) -> error: string {
    model, error := mrknlib.iqm_model(file,, counting);
    if !error free_model(model);
    return error;
}

expect_every_limit :: (name: string, read: (file: *mrknlib.Iqm_File) -> error: string) {
    ROOM_FOR_ALIGNMENT :: 256;
    before := live_allocations;
    room := 0;
    limited := true;
    while limited {
        file, error := open(make_sample().bytes);
        require(!error, "the sample: %", error);
        file.allowance.bytes = room;
        requested_before := requested_bytes;
        error = read(*file);
        require(requested_bytes - requested_before <= room + ROOM_FOR_ALIGNMENT, "% asked for % bytes where % are allowed", name, requested_bytes - requested_before, room);
        require(!error || contains(error, "1 GiB"), "% in % bytes give the error \"%\"", name, room, error);
        require(live_allocations == before, "% in % bytes leave % allocations", name, room, live_allocations - before);
        limited = !!error;
        room += 4;
    }
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);

    check_meshes();
    check_skeleton();
    check_chains();
    check_half_way();
    check_end_to_start();
    check_animations();
    make_folder("mrknlib-iqm");
    check_pictures();
    check_repeated_broken_picture();
    remove_folder();
    check_left_out_parts();
    check_damaged_numbers();
    check_cut_files();
    check_changed_bits();
    check_limits();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS IQM models\n");
}
