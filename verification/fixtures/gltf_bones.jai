#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "gltf_samples.jai";

UNTURNED :: float32.[0, 0, 0, 1];
QUARTER :: float32.[0, 0, HALF_ROOT, HALF_ROOT];

animations_from :: (bytes: [] u8, allowance := mrknlib.Allowance.{}) -> [] ModelAnimation, error: string {
    push_allocator(counting);
    file := mrknlib.Gltf_File.{allowance = allowance};
    defer mrknlib.close_gltf(*file);
    error := mrknlib.open_gltf(*file, bytes, "sample.glb");
    if error return .[], error;
    animations:, error = mrknlib.gltf_animations(*file);
    return animations, error;
}

expect_animations :: (name: string, bytes: [] u8, count: s64) -> [] ModelAnimation {
    animations, error := animations_from(place_before_guard_page(bytes));
    require(!error, "%: %", name, error);
    require(animations.count == count, "% has % animations instead of %", name, animations.count, count);
    return animations;
}

free_list :: (animations: [] ModelAnimation) {
    push_allocator(counting);
    for animations {
        free(it.name);
        for pose: it.keyframe_poses array_free(pose);
        array_free(it.keyframe_poses);
    }
    array_free(animations);
}

matrix_of :: (place: Transform) -> Matrix {
    return matrix_compose(place.translation, place.rotation, place.scale);
}

moved_corner :: (model: Model, mesh: Mesh, vertex: s64, pose: ModelAnimPose) -> Vector3 {
    rest := Vector3.{mesh.vertices[3 * vertex], mesh.vertices[3 * vertex + 1], mesh.vertices[3 * vertex + 2]};
    if !mesh.bone_indices return rest;
    sum: Vector3;
    for 4 * vertex .. 4 * vertex + 3 {
        bone := mesh.bone_indices[it];
        in_bone := vector3_transform(rest, matrix_invert(matrix_of(model.skeleton.bind_pose[bone])));
        sum += vector3_transform(in_bone, matrix_of(pose[bone])) * mesh.bone_weights[it];
    }
    return sum;
}

expect_corner :: (name: string, model: Model, mesh: s64, vertex: s64, pose: ModelAnimPose, wanted: Vector3) {
    found := moved_corner(model, model.meshes[mesh], vertex, pose);
    require(distance(found, wanted) < 0.00001, "%: corner % of mesh % is at % instead of %", name, vertex, mesh, found, wanted);
}

expect_place :: (name: string, actual: Transform, place: Vector3, turn: [4] float32 = UNTURNED, size: float32 = 1) {
    expect_transform(name, actual, .{place, .{turn[0], turn[1], turn[2], turn[3]}, .{size, size, size}});
}

LEG :: #string END
'nodes':[
    {'name':'stand','translation':[10,0,0],'scale':[2,2,2],'children':[1,4]},
    {'name':'hip','children':[2]},
    {'name':'between','translation':[0,1,0],'children':[3]},
    {'name':'knee','translation':[0,1,0]},
    {'mesh':0,'skin':0,'translation':[5,5,5]}],
'skins':[{'joints':[3,1],'inverseBindMatrices':1}],
'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':2,'WEIGHTS_0':3}}]}],
'animations':[
    {'name':'bend','samplers':[{'input':4,'output':5}],'channels':[{'sampler':0,'target':{'node':3,'path':'rotation'}}]},
    {'samplers':[{'input':6,'output':7,'interpolation':'STEP'}],'channels':[{'sampler':0,'target':{'node':2,'path':'translation'}}]}]
END
LEG_CORNERS :: float32.[0, 0, 0, 0, 3, 0, 1, 1, 0];

leg_sample :: (joints: [] $J, weights: [] $W, more := "") -> Sample {
    sample: Sample;
    add_values(*sample, LEG_CORNERS, "VEC3", 3);
    add_values(*sample, float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, -2, 0, 1,  1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], "MAT4", 2);
    add_values(*sample, joints, "VEC4", 3);
    add_values(*sample, weights, "VEC4", 3, more);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0, HALF_ROOT, HALF_ROOT], "VEC4", 2);
    add_values(*sample, float32.[0, 0.5], "SCALAR", 2);
    add_values(*sample, float32.[0, 1, 0, 0, 3, 0], "VEC3", 2);
    return sample;
}

plain_leg :: () -> [] u8 {
    return glb(leg_sample(u8.[1, 200, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0], float32.[1, 0, 0, 0, 1, 0, 0, 0, 0.8, 0.2, 0, 0]), LEG);
}

check_leg :: (name: string, bytes: [] u8) {
    model := expect_model(name, bytes, 1);
    bones := model.skeleton.bones;
    require(bones.count == 2 && bones[0].name == "knee" && bones[0].parent == 1 && bones[1].name == "hip" && bones[1].parent == -1, "% has the bones %", name, bones);
    expect_place("the knee at rest", model.skeleton.bind_pose[0], .{10, 4, 0}, size = 2);
    expect_place("the hip at rest", model.skeleton.bind_pose[1], .{10, 0, 0}, size = 2);
    expect_place("the first pose of the knee", model.current_pose[0], .{10, 4, 0}, size = 2);
    require(model.current_pose.count == 2 && model.bone_matrices.count == 2 && model.bone_matrices[1] == matrix_identity(), "% has the matrices %", name, model.bone_matrices);
    mesh := model.meshes[0];
    expect_floats("the corners of the leg at rest", mesh.vertices, 10, 0, 0, 10, 6, 0, 12, 2, 0);
    expect_same("the bones of the corners", mesh.bone_indices, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0);
    expect_floats("the weights of the corners", mesh.bone_weights, 1, 0, 0, 0, 1, 0, 0, 0, 0.8, 0.2, 0, 0);
    require(mesh.bone_count == 2 && !mesh.anim_vertices, "% has % bones in its mesh", name, mesh.bone_count);

    animations := expect_animations(name, bytes, 2);
    bend, lift := animations[0], animations[1];
    require(bend.name == "bend" && bend.bone_count == 2 && bend.keyframe_poses.count == 61, "the bend has the name \"%\" and % frames", bend.name, bend.keyframe_poses.count);
    require(lift.name == "" && lift.keyframe_poses.count == 31, "the lift has the name \"%\" and % frames", lift.name, lift.keyframe_poses.count);
    expect_place("the bent knee", bend.keyframe_poses[60][0], .{10, 4, 0}, QUARTER, 2);
    expect_place("the hip below a bent knee", bend.keyframe_poses[60][1], .{10, 0, 0}, size = 2);
    expect_corner("straight", model, 0, 1, bend.keyframe_poses[0], .{10, 6, 0});
    expect_corner("half bent", model, 0, 1, bend.keyframe_poses[30], .{10 - 2 * HALF_ROOT, 4 + 2 * HALF_ROOT, 0});
    expect_corner("bent", model, 0, 0, bend.keyframe_poses[60], .{10, 0, 0});
    expect_corner("bent", model, 0, 1, bend.keyframe_poses[60], .{8, 4, 0});
    expect_corner("bent", model, 0, 2, bend.keyframe_poses[60], .{12, 2.8, 0});
    expect_corner("before the step", model, 0, 1, lift.keyframe_poses[29], .{10, 6, 0});
    expect_corner("after the step", model, 0, 1, lift.keyframe_poses[30], .{10, 10, 0});
    free_list(animations);
    free_model(model);
}

check_types :: () {
    check_leg("bones as u8 and weights as float32", plain_leg());
    joints := u16.[1, 60000, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0];
    check_leg("bones as u16 and weights as u8", glb(leg_sample(joints, u8.[255, 0, 0, 0, 255, 0, 0, 0, 204, 51, 0, 0], ",'normalized':true"), LEG));
    check_leg("bones and weights as u16", glb(leg_sample(joints, u16.[0xffff, 0, 0, 0, 0xffff, 0, 0, 0, 52428, 13107, 0, 0], ",'normalized':true"), LEG));
}

check_quarter_turn_in_a_wide_chain :: (side: float32) {
    sample := one_joint_sample();
    add_values(*sample, float32.[
        0.5 * side, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0,  0, 0, 0, 1,
        0, -0.5 * side, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0,  0, 1, 0, 1,
        0, -0.5 * side, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, -1, 1, 0, 1], "MAT4", 3);
    add_values(*sample, float32.[0], "SCALAR", 1);
    add_values(*sample, float32.[3 * side, 1, 1], "VEC3", 1);
    bytes := glb(sample, tprint(#string END
        'nodes':[
            {'name':'root','scale':[%,1,1],'children':[1]},
            {'name':'elbow','translation':[1,0,0],'rotation':[0,0,0.70710678,0.70710678],'children':[2]},
            {'name':'tip','translation':[1,0,0]},
            {'mesh':0,'skin':0}],
        'skins':[{'joints':[0,1,2],'inverseBindMatrices':3}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':4,'output':5}],'channels':[{'sampler':0,'target':{'node':0,'path':'scale'}}]}]
    END, 2 * side));
    model := expect_model("a wide chain", bytes, 1);
    animations := expect_animations("a wide chain", bytes, 1);
    for pose: ModelAnimPose.[model.skeleton.bind_pose, animations[0].keyframe_poses[0]] {
        elbow, tip := pose[1], pose[2];
        width: float32 = ifx it_index == 0 then 2 else 3;
        turn, size := Quaternion.{0, 0, side * HALF_ROOT, HALF_ROOT}, Vector3.{side, width, 1};
        expect_transform("the elbow of a wide chain", elbow, .{.{side * width, 0, 0}, turn, size});
        expect_transform("the tip of a wide chain", tip, .{.{side * width, 1, 0}, turn, size});
    }
    free_list(animations);
    free_model(model);
}

Motion :: struct {
    path: string;
    interpolation: string;
    times: [] float32;
    values: [] float32;
    frames: s64;
    moments: [] Moment;
}

Moment :: struct {
    frame: s64;
    value: [] float32;
}

MOTIONS :: Motion.[
    .{"translation", "LINEAR", .[0.5, 1.5, 2], .[1, 0, 0, 3, 0, 8, 3, 0, 8], 121, .[
        .{0, .[1, 0, 0]}, .{30, .[1, 0, 0]}, .{60, .[2, 0, 4]}, .{90, .[3, 0, 8]}, .{120, .[3, 0, 8]}]},
    .{"translation", "STEP", .[0, 0.5, 1], .[1, 0, 0, 2, 0, 0, 5, 0, 0], 61, .[
        .{29, .[1, 0, 0]}, .{30, .[2, 0, 0]}, .{59, .[2, 0, 0]}, .{60, .[5, 0, 0]}]},
    .{"translation", "CUBICSPLINE", .[0, 2], .[9, 9, 9, 0, 0, 0, 4, 0, 0, -4, 0, 0, 2, 0, 0, 9, 9, 9], 121, .[
        .{0, .[0, 0, 0]}, .{30, .[1.8125, 0, 0]}, .{60, .[3, 0, 0]}, .{120, .[2, 0, 0]}]},
    .{"rotation", "LINEAR", .[0, 1], .[0, 0, 0, 1, 0, 0, -HALF_ROOT, -HALF_ROOT], 61, .[
        .{30, .[0, 0, 0.3826834, 0.9238795]}]},
    .{"rotation", "CUBICSPLINE", .[0, 1], .[9, 9, 9, 9, 0, 0, 0, 1, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0, 1, 0, 9, 9, 9, 9], 61, .[
        .{0, .[0, 0, 0, 1]}, .{30, .[0, 0, 0.4472136, 0.8944272]}, .{60, .[0, 0, 1, 0]}]},
    .{"rotation", "STEP", .[0], .[0, 0, 0, 0], 1, .[.{0, .[0, 0, 0, 1]}]},
    .{"scale", "LINEAR", .[0, 1], .[1, 1, 1, 3, 1, 5], 61, .[
        .{30, .[2, 1, 3]}]},
    .{"scale", "LINEAR", .[0, 1], .[1, 1, 1, -1, 1, 1], 61, .[
        .{0, .[1, 1, 1]}, .{15, .[0.5, 1, 1]}, .{45, .[-0.5, 1, 1]}, .{60, .[-1, 1, 1]}]},
    .{"scale", "LINEAR", .[0, 1], .[1, 1, 1, 1, -3, -1], 61, .[
        .{0, .[1, 1, 1]}, .{45, .[1, -2, -0.5]}, .{60, .[1, -3, -1]}]},
    .{"scale", "STEP", .[0.25], .[4, 4, 4], 16, .[
        .{0, .[4, 4, 4]}, .{15, .[4, 4, 4]}]},
    .{"translation", "LINEAR", .[0], .[6, 0, 0], 1, .[.{0, .[6, 0, 0]}]},
    .{"translation", "LINEAR", .[0, 0.51], .[0, 0, 0, 51, 0, 0], 31, .[.{30, .[50, 0, 0]}]},
    .{"translation", "LINEAR", .[0, 0.35], .[0, 0, 0, 7, 0, 0], 22, .[.{21, .[7, 0, 0]}]},
    .{"translation", "LINEAR", .[0, 0.5, 0.5, 1], .[0, 0, 0, 1, 0, 0, 5, 0, 0, 5, 0, 0], 61, .[
        .{15, .[0.5, 0, 0]}, .{30, .[5, 0, 0]}, .{45, .[5, 0, 0]}]},
];

ONE_JOINT :: "'nodes':[{'name':'joint'},{'mesh':0,'skin':0}],'skins':[{'joints':[0]}],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],'animations':[{'samplers':[{'input':3,'output':4%}],'channels':[{'sampler':0,'target':{'node':0,'path':'%'}}]}]";

one_joint_sample :: () -> Sample {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    add_values(*sample, u8.[0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    return sample;
}

expect_moment :: (name: string, path: string, place: Transform, moment: Moment) {
    expected := Transform.{rotation = .{0, 0, 0, 1}, scale = .{1, 1, 1}};
    part := ifx path == "translation" then cast(*float32) *expected.translation else ifx path == "rotation" then cast(*float32) *expected.rotation else cast(*float32) *expected.scale;
    for moment.value part[it_index] = it;
    expect_transform(tprint("% in frame %", name, moment.frame), place, expected);
}

check_motions :: () {
    for motion: MOTIONS {
        sample := one_joint_sample();
        width := ifx motion.path == "rotation" then 4 else 3;
        add_values(*sample, motion.times, "SCALAR", motion.times.count);
        add_values(*sample, motion.values, ifx width == 4 then "VEC4" else "VEC3", motion.values.count / width);
        name := tprint("% with %", motion.path, motion.interpolation);
        animations := expect_animations(name, glb(sample, tprint(ONE_JOINT, tprint(",'interpolation':'%'", motion.interpolation), motion.path)), 1);
        poses := animations[0].keyframe_poses;
        require(poses.count == motion.frames, "% up to % has % frames instead of %", name, motion.times, poses.count, motion.frames);
        for motion.moments expect_moment(name, motion.path, poses[it.frame][0], it);
        free_list(animations);
    }

    sample := one_joint_sample();
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, s16.[0, 0, 0, 32767, 0, 0, 23170, 23170], "VEC4", 2, ",'normalized':true");
    animations := expect_animations("a turn in whole numbers", glb(sample, tprint(ONE_JOINT, "", "rotation")), 1);
    require(abs(animations[0].keyframe_poses[60][0].rotation.z - HALF_ROOT) < 0.0001, "a turn in whole numbers ends at %", animations[0].keyframe_poses[60][0].rotation);
    free_list(animations);
}

one_key_a_frame :: (sample: *Sample, nodes: string, sizes: [] Vector3, turns: [] float32, turned_node: s64) -> [] u8 {
    times, scales, rotations: [..] float32;
    for size, frame: sizes {
        array_add(*times, frame / 60.0);
        array_add(*scales, size.x, size.y, size.z);
        array_add(*rotations, 0, 0, sin(turns[frame] * PI / 360), cos(turns[frame] * PI / 360));
    }
    add_values(sample, times, "SCALAR", times.count);
    add_values(sample, scales, "VEC3", times.count);
    add_values(sample, rotations, "VEC4", times.count);
    return glb(sample.*, tprint(#string END
        'nodes':[%,{'mesh':0,'skin':0}],
        'skins':[{'joints':[0,1]}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':3,'output':4},{'input':3,'output':5}],'channels':[
            {'sampler':0,'target':{'node':0,'path':'scale'}},{'sampler':1,'target':{'node':%,'path':'rotation'}}]}]
    END, nodes, turned_node));
}

one_clip :: (name: string, nodes: string, sizes: [] Vector3, turns: [] float32, turned_node := 1) -> [] ModelAnimation {
    sample := one_joint_sample();
    return expect_animations(name, one_key_a_frame(*sample, nodes, sizes, turns, turned_node), 1);
}

ROOT_AND_ARM :: "{'children':[1]},{}";

check_half_way :: () {
    for frames: TWO_FRAMES {
        turn := frames.turn_of_root;
        nodes := tprint("{'rotation':[%,%,%,%],'children':[1]},{'name':'arm'}", turn[0], turn[1], turn[2], turn[3]);
        clip := one_clip(frames.name, nodes, frames.sizes_of_root, frames.turns_of_arm);
        expect_half_way(frames, clip[0]);
        free_list(clip);
    }

    rolled := Two_Frames.{name = "a hand turned about X on an arm turned about Z on a root that is pressed flat",
        x_half_way = .{-0.5, 0, 0}, y_half_way = .{0, 1, 0}, z_half_way = .{0, 0, -1}};
    clip := one_clip(rolled.name, "{'children':[2]},{'rotation':[1,0,0,-4.371139e-8]},{'children':[1]}", .[.{1, 1, 1}, .{0, 1, 1}], .[180, 180], 2);
    expect_half_way(rolled, clip[0]);
    free_list(clip);

    shown := Two_Frames.{name = "an arm that turns by 120 degrees while it grows from nothing below a root that is always mirrored",
        x_half_way = .{-0.25, 0.4330127, 0}, y_half_way = .{0.4330127, 0.25, 0}, z_half_way = .{0, 0, 0.5}};
    clip = one_clip(shown.name, "{'children':[1]},{},{'scale':[-1,1,1],'children':[0]}", .[.{0, 0, 0}, .{1, 1, 1}], .[0, 120]);
    expect_half_way(shown, clip[0]);
    free_list(clip);

    twice := Two_Frames.{name = "an arm at 90 degrees that is always mirrored, while its root grows from a line to its mirror image",
        x_half_way = .{0, -0.5, 0}, y_half_way = .{0.5, 0, 0}, z_half_way = .{0, 0, 1}};
    clip = one_clip(twice.name, "{'children':[1]},{'scale':[-1,1,1]}", .[.{0, 0, 1}, .{-1, 1, 1}], .[90, 90]);
    expect_half_way(twice, clip[0]);
    free_list(clip);

    root := Two_Frames.{name = "a bone below a root that turns by 60 degrees while it becomes its mirror image",
        y_half_way = .{-0.5, 0.8660254, 0}, z_half_way = .{0, 0, 1}};
    clip = one_clip(root.name, ROOT_AND_ARM, .[.{1, 1, 1}, .{-1, 1, 1}], .[0, 60], 0);
    for bone: 0..1 expect_half_way(root, clip[0], bone);
    free_list(clip);
}

check_flat_root :: () {
    if !ANIMATIONS_PLAY return;
    clip := one_clip("a slanted root that is flat", "{'rotation':[0.3420201,0,0,0.9396926],'children':[1]},{}", .[.{0, 1, 1}, .{0, 1, 1}], .[30, 30]);
    axes := axes_at(clip[0], 0);
    expect_floats("the X axis of an arm at 30 degrees on a slanted root that is flat", .[axes[0], axes[1], axes[2]], 0, 0.3830222, 0.3213938);
    expect_floats("the Z axis of an arm at 30 degrees on a slanted root that is flat", .[axes[6], axes[7], axes[8]], 0, -0.6427876, 0.7660444);
    free_list(clip);
}

check_growing_from_flat :: () {
    sample: Sample;
    add_values(*sample, LEG_CORNERS, "VEC3", 3);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 1, 1, 1, 1, 1], "VEC3", 2);
    add_values(*sample, float32.[0, 0, 1, -4.371139e-8, 0, 0, 1, -4.371139e-8], "VEC4", 2);
    bytes := glb(sample, #string END
        'nodes':[{'rotation':[0.5,0.1,0.7,0.5],'scale':[0,1,1],'children':[1]},{'rotation':[0,0,1,-4.371139e-8],'mesh':0}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'animations':[{'samplers':[{'input':1,'output':2},{'input':1,'output':3}],'channels':[
            {'sampler':0,'target':{'node':0,'path':'scale'}},{'sampler':1,'target':{'node':1,'path':'rotation'}}]}]
    END);
    model := expect_model("a turned mesh on a root that is flat at first", bytes, 1);
    animations := expect_animations("a turned mesh on a root that is flat at first", bytes, 1);
    expect_corner("a turned mesh on a root that is no longer flat", model, 0, 2, animations[0].keyframe_poses[60], .{0.6, -0.32, -1.24});
    free_list(animations);
    free_model(model);
}

Dodge :: struct {
    name: string;
    sizes_of_root: [2] Vector3;
    frame: float32;
    width: float32;
}

DODGES :: Dodge.[
    .{"three quarters after a mirrored frame", .[.{-1, 1, 1}, .{1, 1, 1}], 0.75, 0.75},
    .{"just before the root is no longer mirrored", .[.{-1, 1, 1}, .{1, 1, 1}], 0.9999, 0.9999},
    .{"three quarters after a mirrored frame, over the end", .[.{1, 1, 1}, .{-1, 1, 1}], 1.75, 0.75},
    .{"just before the end returns to the start", .[.{1, 1, 1}, .{-1, 1, 1}], 1.9999, 0.9999},
    .{"at its normal size on the way to three times the width", .[.{-1, 1, 1}, .{3, 1, 1}], 0.5, 1},
    .{"at its normal size on the way, over the end", .[.{3, 1, 1}, .{-1, 1, 1}], 1.5, 1},
    .{"a quarter before a mirrored frame", .[.{1, 1, 1}, .{-1, 1, 1}], 0.25, 0.75},
];

check_blends_beside_a_mirror :: () {
    if !ANIMATIONS_PLAY return;
    attack := one_clip("attack", ROOT_AND_ARM, .[.{1, 1, 1}, .{1, 1, 1}], .[-30, -30]);
    for DODGES {
        dodge := one_clip("dodge", ROOT_AND_ARM, it.sizes_of_root, .[90, 90]);
        expect_axes(tprint("an arm between 90 and -30 degrees %", it.name), axes_between(dodge[0], it.frame, attack[0], 0, 0.5),
            .{0.8660254, 0.5, 0}, .{-0.5 * it.width, 0.8660254 * it.width, 0}, .{0, 0, 1});
        free_list(dodge);
    }
    free_list(attack);

    BELOW_A_MIRROR :: "{'children':[1]},{},{'scale':[-1,1,1],'children':[0]}";
    hidden := one_clip("hidden", BELOW_A_MIRROR, .[.{0, 0, 0}, .{0, 0, 0}], .[0, 0]);
    shown := one_clip("shown", BELOW_A_MIRROR, .[.{1, 1, 1}, .{1, 1, 1}], .[120, 120]);
    for frame: float32.[0, 0.5] {
        expect_axes("an arm below a mirrored root in the middle of a blend from hidden to 120 degrees", axes_between(hidden[0], frame, shown[0], 0, 0.5),
            .{-0.25, 0.4330127, 0}, .{0.4330127, 0.25, 0}, .{0, 0, 0.5});
    }
    free_list(hidden);
    free_list(shown);

    grow := one_clip("grow", ROOT_AND_ARM, .[.{0, 0, 0}, .{-1, 1, 1}], .[90, 90]);
    strike := one_clip("strike", ROOT_AND_ARM, .[.{-1, 1, 1}, .{-1, 1, 1}], .[-30, -30]);
    expect_axes("an arm that grows below a mirrored root, blended with one at -30 degrees", axes_between(grow[0], 0.5, strike[0], 0, 0.5),
        .{-0.6495191, 0.375, 0}, .{0.375, 0.6495191, 0}, .{0, 0, 0.75});
    free_list(grow);
    free_list(strike);

    BELOW_A_MIRROR_ALONG_Z :: "{'children':[1]},{},{'scale':[1,1,-1],'children':[0]}";
    turn_around := one_clip("turn around", BELOW_A_MIRROR_ALONG_Z, .[.{-1, 1, 0}, .{3, 1, 0}], .[0, 0]);
    unfold := one_clip("unfold", BELOW_A_MIRROR_ALONG_Z, .[.{1, 1, 1}, .{1, 1, 1}], .[120, 120]);
    expect_axes("a flat arm below a mirrored root that has just turned around, blended with one at 120 degrees", axes_between(turn_around[0], 0.5, unfold[0], 0, 0.5),
        .{0.5, 0.8660254, 0}, .{-0.8660254, 0.5, 0}, .{0, 0, -0.5});
    free_list(turn_around);
    free_list(unfold);
}

check_mirrors_in_playback :: () {
    if !ANIMATIONS_PLAY return;
    clip := one_clip("there and back", ROOT_AND_ARM, THERE_AND_BACK_SIZES, THERE_AND_BACK_TURNS);
    expect_still_at_the_end(clip[0]);
    free_list(clip);

    arrive := one_clip("arrive", ROOT_AND_ARM, .[.{-1, 1, 1}, .{1, 1, 1}], .[90, 90]);
    wait := one_clip("wait", ROOT_AND_ARM, .[.{1, 1, 1}, .{1, 1, 1}], .[90, 90]);
    expect_axes("an arm in the middle of a blend of two equal poses", axes_between(arrive[0], 1, wait[0], 0, 0.5), .{0, 1, 0}, .{-1, 0, 0}, .{0, 0, 1});
    expect_end_of_blend("an arm whose root turns around", arrive[0], 0, wait[0], 0);
    free_list(arrive);
    free_list(wait);

    twice := one_clip("mirrored along two axes", ROOT_AND_ARM, .[.{-1, -1, 1}, .{-1, -1, 1}], .[90, 90]);
    half_round := one_clip("half a turn instead of two mirrors", ROOT_AND_ARM, .[.{1, 1, 1}, .{1, 1, 1}], .[-90, -90]);
    expect_end_of_blend("an arm that is mirrored along two axes and then turned half round instead", twice[0], 0, half_round[0], 0);
    free_list(twice);
    free_list(half_round);

    clip = one_clip("a fast turn", ROOT_AND_ARM, .[.{1, 1, 1}, .{-1, 1, 1}], .[0, 120], 0);
    expect_floats("the axes of a bone without a turn of its own below a root that turns by 120 degrees while it becomes its mirror image",
        axes_at(clip[0], 0.5, 1), ..axes_at(clip[0], 0.5, 0));
    free_list(clip);

    THROUGH_ZERO :: Vector3.[.{1, 1, 1}, .{0, 1, 1}, .{-1, 1, 1}, .{-1, 1, 1}];
    clip = one_clip("a root pressed through its own plane", ROOT_AND_ARM, THROUGH_ZERO, .[45, 45, 45, 45]);
    for 1..THROUGH_ZERO.count - 1 {
        height := axes_at(clip[0], it - 0.5)[1];
        require(height > 0.70, "half way before frame % the tip of an arm at 45 degrees sinks from 0.707 to %", it, height);
    }
    expect_axes("an arm at 45 degrees after the mirror", axes_at(clip[0], 2.5), .{-HALF_ROOT, HALF_ROOT, 0}, .{HALF_ROOT, HALF_ROOT, 0}, .{0, 0, 1});
    free_list(clip);
}

shifted :: (y: float32) -> [16] float32 {
    return .[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, y, 0, 1];
}

check_two_skins :: () {
    sample: Sample;
    add_values(*sample, LEG_CORNERS, "VEC3", 3);
    add_values(*sample, u8.[1, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    binds: [..] float32;
    for float32.[0, -2, 0, -5] array_add(*binds, ..shifted(it));
    add_values(*sample, array_view(binds, 0, 32), "MAT4", 2);
    add_values(*sample, array_view(binds, 32, 32), "MAT4", 2);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0, HALF_ROOT, HALF_ROOT], "VEC4", 2);
    turned_bind := float32.[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1,  0, 1, 0, 0, -1, 0, 0, 0, 0, 0, 1, 0, 2, 0, 0, 1];
    add_values(*sample, turned_bind, "MAT4", 2);
    bytes := glb(sample, #string END
        'nodes':[{'name':'a','children':[1]},{'name':'b','translation':[0,2,0]},{'mesh':0,'skin':0},{'mesh':0,'skin':1},{'mesh':0,'skin':2},{'mesh':0,'skin':3}],
        'skins':[{'joints':[0,1],'inverseBindMatrices':3},{'joints':[0,1],'inverseBindMatrices':4},{'joints':[0,1],'inverseBindMatrices':3},{'joints':[0,1],'inverseBindMatrices':7}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':5,'output':6}],'channels':[{'sampler':0,'target':{'node':1,'path':'rotation'}}]}]
    END);
    model := expect_model("four skins", bytes, 4);
    bones := model.skeleton.bones;
    require(bones.count == 4 && bones[0].name == "a" && bones[1].name == "b" && bones[2].name == "b" && bones[2].parent == 0 && bones[3].name == "b", "four skins with the same joints have the bones %", bones);
    expect_same("the bones of the third skin", model.meshes[2].bone_indices, ..model.meshes[0].bone_indices);
    animations := expect_animations("four skins", bytes, 1);
    turned := animations[0].keyframe_poses[60];
    expect_corner("the first skin", model, 0, 1, turned, .{-1, 2, 0});
    expect_corner("the second skin", model, 1, 1, turned, .{2, 2, 0});
    expect_corner("the third skin", model, 2, 1, turned, .{-1, 2, 0});
    expect_corner("the fourth skin", model, 3, 1, turned, .{0, 1, 0});
    for 0..3 expect_corner("the joint that stays", model, it, 2, turned, .{1, 1, 0});
    free_list(animations);
    free_model(model);
}

check_two_skins_far_away :: () {
    FAR :: 1000000.0;
    sample: Sample;
    add_values(*sample, LEG_CORNERS, "VEC3", 3);
    add_values(*sample, u8.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    binds: [..] float32;
    for float32.[0, 0, 0, -2] array_add(*binds, ..shifted(it));
    add_values(*sample, array_view(binds, 0, 32), "MAT4", 2);
    add_values(*sample, array_view(binds, 32, 32), "MAT4", 2);
    add_values(*sample, float32.[0], "SCALAR", 1);
    add_values(*sample, float32.[0, 0, 0], "VEC3", 1);
    bytes := glb(sample, #string END
        'nodes':[{'name':'a','translation':[0,1000000,0],'children':[1]},{'name':'b'},{'mesh':0,'skin':0},{'mesh':0,'skin':1},{'mesh':0,'skin':0}],
        'skins':[{'joints':[0,1],'inverseBindMatrices':3},{'joints':[0,1],'inverseBindMatrices':4}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':5,'output':6}],'channels':[{'sampler':0,'target':{'node':1,'path':'translation'}}]}]
    END);
    model := expect_model("two skins far away", bytes, 3);
    require(model.skeleton.bones.count == 3, "two skins far away have % bones", model.skeleton.bones.count);
    animations := expect_animations("two skins far away", bytes, 1);
    for height: float32.[FAR, FAR - 2, FAR] {
        corner := moved_corner(model, model.meshes[it_index], 0, animations[0].keyframe_poses[0]);
        require(abs(corner.y - height) < 0.2, "far away the corner of the mesh % is at the height % instead of %", it_index, corner.y, height);
    }
    free_list(animations);
    free_model(model);
}

Bound_Skin :: struct {
    joints: string;
    heights, widths: [2] float32;
}

expect_skins :: (name: string, skins: [] Bound_Skin, bones: s64) -> Model, [] ModelAnimation {
    sample: Sample;
    add_values(*sample, LEG_CORNERS, "VEC3", 3);
    add_values(*sample, u8.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[0], "SCALAR", 1);
    add_values(*sample, float32.[0, 0, 0], "VEC3", 1);
    drawn, bound: String_Builder;
    for skins {
        binds: [..] float32;
        for height, joint: it.heights {
            bind := shifted(-height);
            bind[0] = it.widths[joint];
            array_add(*binds, ..bind);
        }
        add_values(*sample, binds, "MAT4", 2);
        print_to_builder(*drawn, ",{'mesh':0,'skin':%}", it_index);
        print_to_builder(*bound, "%{'joints':[%],'inverseBindMatrices':%}", ifx it_index then ",", it.joints, 5 + it_index);
    }
    bytes := glb(sample, tprint(#string END
        'nodes':[{'name':'a','children':[1,2]},{'name':'b'},{'name':'far','translation':[0,100000,0]}%],'skins':[%],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':0,'path':'translation'}}]}]
    END, builder_to_string(*drawn), builder_to_string(*bound)));
    model := expect_model(name, bytes, skins.count);
    require(model.skeleton.bones.count == bones, "% have % bones instead of %", name, model.skeleton.bones.count, bones);
    return model, expect_animations(name, bytes, 1);
}

check_order_of_skins :: () {
    NORMAL :: float32.[1, 1];
    PLACES :: Bound_Skin.[.{"0,1", .[0, 0], NORMAL}, .{"0,1", .[0, 0.125], NORMAL}, .{"2,1", .[100000, 0], NORMAL}];
    for order: ([3] s64).[.[0, 1, 2], .[0, 2, 1], .[1, 0, 2], .[1, 2, 0], .[2, 0, 1], .[2, 1, 0]] {
        name := tprint("two small skins and a large one in the order %", order);
        model, clip := expect_skins(name, .[PLACES[order[0]], PLACES[order[1]], PLACES[order[2]]], 4);
        for skin, mesh: order expect_corner(name, model, mesh, 0, clip[0].keyframe_poses[0], .{0, -PLACES[skin].heights[1], 0});
        free_list(clip);
        free_model(model);
    }

    WIDTHS :: Bound_Skin.[.{"0,1", .[0, 0], .[1, 0.9986478]}, .{"0,1", .[0, 0], .[1, 0.99863786]}];
    for order: ([2] s64).[.[0, 1], .[1, 0]] {
        model, clip := expect_skins(tprint("two skins of nearly the same width in the order %", order), .[WIDTHS[order[0]], WIDTHS[order[1]]], 2);
        free_list(clip);
        free_model(model);
    }

    NEAR :: "a skin between two others that are both near enough";
    for heights: ([2] float32).[.[0, 1.5], .[1.5, 0]] {
        model, clip := expect_skins(NEAR, .[.{"2,1", .[100000, heights[0]], NORMAL}, .{"2,1", .[100000, heights[1]], NORMAL}, .{"2,1", .[100000, 0.875], NORMAL}], 3);
        corner := moved_corner(model, model.meshes[2], 0, clip[0].keyframe_poses[0]);
        require(abs(corner.y + 1.5) < 0.01, "%: the corner is at the height % instead of -1.5", NEAR, corner.y);
        free_list(clip);
        free_model(model);
    }
}

CARRIED :: #string END
'nodes':[
    {'name':'root','children':[1,8]},
    {'name':'head','translation':[0,5,0],'children':[2]},
    {'translation':[0,1,0],'children':[3]},
    {'name':'hat','mesh':1},
    {'mesh':0,'skin':0},
    {'name':'wheel','translation':[20,0,0],'children':[6]},
    {'name':'cap','translation':[1,0,0],'mesh':1},
    {'name':'floor','translation':[0,-1,0],'mesh':1},
    {'name':'shoe','mesh':1}],
'skins':[{'joints':[0,1],'inverseBindMatrices':3}],
'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]},{'primitives':[{'attributes':{'POSITION':0}}]}],
'animations':[{'samplers':[{'input':4,'output':5},{'input':7,'output':6}],'channels':[
    {'sampler':0,'target':{'node':1,'path':'translation'}},
    {'sampler':1,'target':{'node':5,'path':'rotation'}},
    {'sampler':1,'target':{'path':'rotation'}},
    {'sampler':1,'target':{'node':7,'path':'weights'}}]}]
END

check_carried_meshes :: () {
    sample := one_joint_sample();
    binds: [..] float32;
    for float32.[0, -3] array_add(*binds, ..shifted(it));
    add_values(*sample, binds, "MAT4", 2);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 5, 0, 7, 5, 0], "VEC3", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0, HALF_ROOT, HALF_ROOT], "VEC4", 2);
    add_values(*sample, float32.[0, 2], "SCALAR", 2);
    bytes := glb(sample, CARRIED);
    model := expect_model("carried meshes", bytes, 5);
    bones := model.skeleton.bones;
    require(bones.count == 3 && bones[1].name == "head" && bones[2].name == "wheel" && bones[2].parent == -1, "carried meshes have the bones %", bones);
    hat, skinned, cap, floor, shoe := 0, 1, 2, 3, 4;
    expect_floats("the hat at rest", model.meshes[hat].vertices, 0, 4, 0, 2, 4, 0, 0, 7, 0);
    expect_floats("the cap at rest", model.meshes[cap].vertices, 21, 0, 0, 23, 0, 0, 21, 3, 0);
    require(model.meshes[hat].bone_count == 3 && !model.meshes[floor].bone_indices && !model.meshes[floor].bone_count, "the floor hangs on a bone");
    require(model.meshes[shoe].bone_indices && !model.meshes[shoe].bone_indices[0], "the shoe does not hang on the root");

    animations := expect_animations("carried meshes", bytes, 1);
    poses := animations[0].keyframe_poses;
    expect_corner("the start", model, hat, 1, poses[0], .{2, 6, 0});
    expect_corner("half the way", model, hat, 1, poses[60], .{9, 6, 0});
    expect_corner("half the way", model, skinned, 1, poses[60], .{2, 0, 0});
    expect_corner("the start", model, cap, 1, poses[0], .{23, 0, 0});
    expect_corner("half the way", model, cap, 1, poses[60], .{20 + 3 * HALF_ROOT, 3 * HALF_ROOT, 0});
    require(poses.count == 121, "the longest track of 2 seconds gives % frames", poses.count);
    expect_corner("the end", model, cap, 1, poses[120], .{20, 3, 0});
    expect_corner("the end", model, hat, 1, poses[120], .{9, 6, 0});
    expect_corner("the end", model, floor, 1, poses[120], .{2, -1, 0});
    free_list(animations);
    free_model(model);
}

check_turning_without_a_skin :: () {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 1, 1], "VEC3", 2);
    bytes := glb(sample, #string END
        'nodes':[{'name':'growing','mesh':0,'scale':[0,0,0],'translation':[4,0,0]},{'name':'camera'}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'animations':[{'samplers':[{'input':1,'output':2}],'channels':[{'sampler':0,'target':{'node':0,'path':'scale'}},{'sampler':0,'target':{'node':1,'path':'translation'}}]}]
    END);
    model := expect_model("a growing mesh", bytes, 1);
    require(model.skeleton.bones.count == 1 && model.skeleton.bones[0].name == "growing", "a growing mesh has the bones %", model.skeleton.bones);
    animations := expect_animations("a growing mesh", bytes, 1);
    expect_corner("nothing yet", model, 0, 1, animations[0].keyframe_poses[0], .{4, 0, 0});
    expect_corner("half grown", model, 0, 1, animations[0].keyframe_poses[30], .{5, 0, 0});
    expect_corner("grown", model, 0, 1, animations[0].keyframe_poses[60], .{6, 0, 0});
    free_list(animations);
    free_model(model);

    bytes = glb(sample, #string END
        'nodes':[{'mesh':0},{'name':'camera'}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'animations':[{'samplers':[{'input':1,'output':2}],'channels':[{'sampler':0,'target':{'node':1,'path':'translation'}}]}]
    END);
    model = expect_model("a mesh beside a moving camera", bytes, 1);
    require(!model.skeleton.bones && !model.meshes[0].bone_indices, "a moving camera gave the mesh bones");
    free_model(model);
    _, error := animations_from(bytes);
    require(contains(error, "move no bones and no meshes"), "a moving camera gave the error \"%\"", error);
}

check_clips_beside_a_skin :: () {
    CAMERA :: "{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':2,'path':'translation'}}]}";
    HAND   :: "{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':3,'path':'translation'}}]}";
    SMILE  :: "{'samplers':[{'input':3,'output':5}],'channels':[{'sampler':0,'target':{'node':1,'path':'weights'}}]}";
    STAND  :: "{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':4,'path':'translation'}}]}";
    sample := one_joint_sample();
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 2, 0, 0], "VEC3", 2);
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    clips :: (sample: Sample, stored: ..string) -> [] u8 {
        return glb(sample, tprint(#string END
            'nodes':[{'name':'joint','children':[3]},{'mesh':0,'skin':0},{'name':'camera'},{'name':'hand'},{'name':'stand','children':[0]}],
            'skins':[{'joints':[0]}],
            'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
            'animations':[%]
        END, joined(stored)));
    }
    for ([] string).[.[CAMERA], .[SMILE], .[HAND], .[CAMERA, SMILE, HAND]] {
        animations, error := animations_from(clips(sample, ..it));
        require(!animations && contains(error, "move no bones and no meshes"), "the clips % gave % animations and the error \"%\"", it, animations.count, error);
    }
    animations := expect_animations("a real clip behind a camera", clips(sample, CAMERA, STAND), 2);
    expect_place("the joint while the camera moves", animations[0].keyframe_poses[60][0], .{0, 0, 0});
    expect_place("the joint while its parent moves", animations[1].keyframe_poses[60][0], .{2, 0, 0});
    free_list(animations);
}

check_skin_without_matrices :: () {
    sample := one_joint_sample();
    add_values(*sample, u8.[0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0], "VEC4", 3);
    add_values(*sample, float32.[0], "SCALAR", 1);
    add_values(*sample, float32.[0, 2, 0], "VEC3", 1);
    bytes := glb(sample, #string END
        'nodes':[{'translation':[1,0,0],'children':[1]},{'matrix':[1,0,0,0, 0,1,0,0, 0,0,1,0, 0,2,0,1]},{'mesh':0,'skin':0}],
        'skins':[{'joints':[0,1]}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':3,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':4,'output':5}],'channels':[{'sampler':0,'target':{'node':1,'path':'translation'}}]}]
    END);
    model := expect_model("a skin without matrices", bytes, 1);
    expect_floats("the corners of a skin without matrices", model.meshes[0].vertices, 1, 0, 0, 3, 0, 0, 1, 3, 0);
    animations := expect_animations("a skin without matrices", bytes, 1);
    expect_place("the joint with a matrix", animations[0].keyframe_poses[0][1], .{1, 2, 0});
    expect_corner("the first joint", model, 0, 2, animations[0].keyframe_poses[0], .{1, 3, 0});
    expect_corner("the second joint", model, 0, 1, animations[0].keyframe_poses[0], .{3, 2, 0});
    free_list(animations);
    free_model(model);
}

check_eight_bones_a_corner :: () {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    first, second: [12] u8;
    strong, weak: [12] float32;
    for 0..3 {
        first[it], second[it] = cast(u8) it, cast(u8) (4 + it);
        strong[it], weak[it] = float32.[0.05, 0.11, 0.3, 0.2][it], float32.[0.15, 0.04, 0.06, 0.09][it];
    }
    strong[4], strong[8] = 1, 1;
    add_values(*sample, first, "VEC4", 3);
    add_values(*sample, strong, "VEC4", 3);
    add_values(*sample, second, "VEC4", 3);
    add_values(*sample, weak, "VEC4", 3);
    forget_messages();
    model := expect_model("eight bones a corner", glb(sample, #string END
        'nodes':[{},{},{},{},{},{},{},{},{'mesh':0,'skin':0}],'skins':[{'joints':[0,1,2,3,4,5,6,7]}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2,'JOINTS_1':3,'WEIGHTS_1':4}}]}]
    END), 1);
    kept: [8] float32;
    for 0..3 kept[model.meshes[0].bone_indices[it]] += model.meshes[0].bone_weights[it];
    expect_floats("the four strongest of eight bones", kept, 0, 0.11, 0.3, 0.2, 0.15, 0, 0, 0);
    require(messages.count == 1 && contains(messages[0], "the four strongest of the first eight"), "eight bones a corner gave the messages %", messages);
    free_model(model);
}

check_many_bones :: () {
    for count: s64.[256, 257] {
        sample := one_joint_sample();
        last := cast(u16) (count - 1);
        add_values(*sample, u16.[last, 0, 0, 0, last, 0, 0, 0, last, 0, 0, 0], "VEC4", 3);
        add_values(*sample, float32.[0], "SCALAR", 1);
        add_values(*sample, float32.[0, 2, 0], "VEC3", 1);
        nodes, joints: [..] string;
        for 0..count - 1 {
            array_add(*nodes, "{}");
            array_add(*joints, tprint("%", it));
        }
        array_add(*nodes, "{'mesh':0,'skin':0}");
        bytes := glb(sample, tprint("'nodes':[%],'skins':[{'joints':[%]}],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':3,'WEIGHTS_0':2}}]}],'animations':[{'samplers':[{'input':4,'output':5}],'channels':[{'sampler':0,'target':{'node':0,'path':'translation'}}]}]",
            joined(nodes), joined(joints)));
        forget_messages();
        model := expect_model("a skin of many joints", bytes, 1);
        expect_floats("the corners of a skin of many joints", model.meshes[0].vertices, ..TRIANGLE);
        if count == 256 {
            require(model.skeleton.bones.count == 256 && model.meshes[0].bone_indices[0] == 255 && !messages, "256 joints gave % bones and the messages %", model.skeleton.bones.count, messages);
            free_list(expect_animations("256 joints", bytes, 1));
        } else {
            require(!model.skeleton.bones && !model.meshes[0].bone_indices, "257 joints gave % bones", model.skeleton.bones.count);
            require(messages.count == 1 && contains(messages[0], "more than 256 bones"), "257 joints gave the messages %", messages);
            _, error := animations_from(bytes);
            require(contains(error, "more than 256 bones"), "257 joints gave the error \"%\"", error);
        }
        free_model(model);
    }
}

DAMAGED_SKINS :: Damage.[
    .{"'joints':[3,1]", "'joints':[]", "skins[0]: It has no joints"},
    .{"'joints':[3,1]", "'joints':[3,9]", "skins[0]: It uses the node 9, but there are only 5"},
    .{"'joints':[3,1]", "'joints':[3,-1]", "skins[0].joints"},
    .{"'joints':[3,1]", "'joints':[3,1,2]", "accessors[1] has 2 elements where 3 are needed"},
    .{"'joints':[3,1]", "'joints':[3]", "Vertex 0 hangs on the joint 1, but the skin has only 1"},
    .{"'inverseBindMatrices':1", "'inverseBindMatrices':99", "skins[0]: It uses the accessor 99"},
    .{"'inverseBindMatrices':1", "'inverseBindMatrices':-2", "skins[0]: It uses the accessor -2"},
    .{"'inverseBindMatrices':1", "'inverseBindMatrices':0", "accessors[0] has the type VEC3 instead of MAT4"},
    .{"'inverseBindMatrices':1", "'inverseBindMatrices':8", "The inverse bind matrix of its joint 1 has no inverse"},
    .{"'inverseBindMatrices':1", "'inverseBindMatrices':9", "nodes[1]: Its place is not a finite number"},
    .{"'skin':0", "'skin':3", "nodes[4] uses the skin 3, but there are only 1"},
    .{"'skin':0", "'skin':-2", "nodes[4] uses the skin -2"},
    .{"'JOINTS_0':2", "'JOINTS_0':99", "accessor 99"},
    .{"'JOINTS_0':2", "'JOINTS_0':3", "Its joints are not VEC4 of whole numbers"},
    .{"'JOINTS_0':2", "'JOINTS_0':10", "accessors[10] has 2 elements where 3 are needed"},
    .{"'WEIGHTS_0':3", "'WEIGHTS_0':99", "accessor 99"},
    .{"'WEIGHTS_0':3", "'WEIGHTS_0':5", "accessors[5] has 2 elements where 3 are needed"},
];

DAMAGED_ANIMATIONS :: Damage.[
    .{"'sampler':0,'target':{'node':3", "'sampler':1,'target':{'node':3", "animations[0]: channels[0] uses the sampler 1, but there are only 1"},
    .{"'sampler':0,'target':{'node':3", "'sampler':-1,'target':{'node':3", "channels[0] uses the sampler -1"},
    .{"'node':3", "'node':5", "animations[0]: channels[0] moves the node 5, but there are only 5"},
    .{"'node':3", "'node':-2", "animations[0]: channels[0] moves the node -2"},
    .{"'input':4", "'input':99", "animations[0]: samplers[0]: It uses the accessor 99"},
    .{"'input':4", "'input':0", "accessors[0] has the type VEC3 instead of SCALAR"},
    .{"'input':4", "'input':11", "accessors[5] has 2 elements where 3 are needed"},
    .{"'input':4", "'input':12", "Its time 1 lies before the one ahead of it"},
    .{"'input':4", "'input':13", "more than 1,048,576 frames"},
    .{"'input':4", "'input':14", "accessors[14]: Element 1 is not a finite number"},
    .{"'input':4", "'input':15", "It has no times"},
    .{"'output':5", "'output':99", "samplers[0]: It uses the accessor 99"},
    .{"'output':5", "'output':7", "accessors[7] has the type VEC3 instead of VEC4"},
    .{"'output':7", "'output':16", "animations[1]: frame 30, nodes[3]: Its place is not a finite number"},
    .{"'STEP'", "'CUBICSPLINE'", "accessors[7] has 2 elements where 6 are needed"},
    .{"'STEP'", "'SMOOTH'", "The interpolation \"SMOOTH\" is not known"},
];

leg_with_damages :: () -> Sample {
    sample := leg_sample(u8.[1, 200, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0], float32.[1, 0, 0, 0, 1, 0, 0, 0, 0.8, 0.2, 0, 0]);
    binds: [..] float32;
    array_add(*binds, ..shifted(-2));
    for 1..16 array_add(*binds, 1);
    add_values(*sample, binds, "MAT4", 2);
    far := binds;
    for shifted(0) far[16 + it_index] = it;
    far[16 + 12] = -3.0e38;
    add_values(*sample, far, "MAT4", 2);
    add_values(*sample, u8.[0, 0, 0, 0, 0, 0, 0, 0], "VEC4", 2);
    add_values(*sample, float32.[0, 1, 2], "SCALAR", 3);
    add_values(*sample, float32.[1, 0], "SCALAR", 2);
    add_values(*sample, float32.[0, 1.0e30], "SCALAR", 2);
    add_values(*sample, float32.[0, FLOAT32_INFINITY], "SCALAR", 2);
    add_accessor(*sample, "'componentType':5126,'count':0,'type':'SCALAR'");
    add_values(*sample, float32.[0, 1, 0, 3.0e38, 0, 0], "VEC3", 2);
    return sample;
}

read_both :: (bytes: [] u8) -> error: string {
    model, error := model_from(bytes);
    if error return error;
    for mesh: model.meshes for mesh.bone_indices require(it < model.skeleton.bones.count, "a corner hangs on the bone % of %", it, model.skeleton.bones.count);
    bones := model.skeleton.bones.count;
    free_model(model);
    animations:, error = animations_from(bytes);
    for animations for pose: it.keyframe_poses require(pose.count == bones, "a pose has % bones instead of %", pose.count, bones);
    free_list(animations);
    return error;
}

expect_failure :: (name: string, bytes: [] u8, reason: string) {
    before := live_allocations;
    error := read_both(place_before_guard_page(bytes));
    require(contains(error, reason), "% gave the error \"%\" without \"%\"", name, error, reason);
    require(live_allocations == before, "% left % allocations", name, live_allocations - before);
}

check_damaged_numbers :: () {
    sample := leg_with_damages();
    error := read_both(glb(sample, LEG));
    require(!error, "the healthy leg failed: %", error);
    for damages: ([] Damage).[DAMAGED_SKINS, DAMAGED_ANIMATIONS] for damages {
        damaged, places := replace(LEG, it.healthy, it.damaged);
        require(places == 1, "\"%\" is there % times", it.healthy, places);
        expect_failure(it.damaged, glb(sample, damaged), it.reason);
    }
    for DAMAGED_ANIMATIONS {
        model := expect_model(it.damaged, glb(sample, replace(LEG, it.healthy, it.damaged)), 1);
        require(model.skeleton.bones.count == 2, "a model beside damaged animations has % bones", model.skeleton.bones.count);
        free_model(model);
    }
}

check_damaged_bytes :: () {
    healthy := array_copy(plain_leg(),, context.default_allocator);
    defer array_free(healthy,, context.default_allocator);
    for 1..healthy.count - 1 {
        reason := ifx it < 4 then "glTF text is not valid" else ifx it < 12 then "cut off" else "GLB header promises";
        expect_failure(tprint("a GLB cut to % bytes", it), array_view(healthy, 0, it), reason);
        reset_temporary_storage();
        forget_messages();
    }

    accepted, refused: s64;
    for index: 0..healthy.count - 1 for bit: 0..7 {
        damaged := place_before_guard_page(healthy);
        damaged[index] ^= cast(u8) (1 << bit);
        before := live_allocations;
        error := read_both(damaged);
        if error refused += 1; else accepted += 1;
        require(live_allocations == before, "a GLB with byte % damaged left memory behind", index);
        reset_temporary_storage();
        forget_messages();
    }
    print("% changed bits refused, % still a model with animations\n", refused, accepted);
}

check_every_limit :: () {
    bytes := plain_leg();
    smallest_room: s64;
    before := live_allocations;
    while true {
        file: mrknlib.Gltf_File;
        error := mrknlib.open_gltf(*file, bytes, "sample.glb",, counting);
        require(!error, "the leg does not open: %", error);
        file.allowance.bytes = smallest_room;
        model:, error = mrknlib.gltf_model(*file,, counting);
        if !error {
            animations:, error = mrknlib.gltf_animations(*file,, counting);
            free_list(animations);
            free_model(model);
        }
        mrknlib.close_gltf(*file,, counting);
        require(live_allocations == before, "a limit of % bytes left % allocations", smallest_room, live_allocations - before);
        if !error break;
        require(contains(error, "1 GiB"), "a limit of % bytes gave the error \"%\"", smallest_room, error);
        smallest_room += 4;
    }
    ROOM_OF_THE_POSES :: (61 + 31) * 2 * size_of(Transform);
    require(smallest_room > ROOM_OF_THE_POSES, "% bytes are enough for poses of % bytes", smallest_room, ROOM_OF_THE_POSES);
}

with_times :: (last: float32, channels: s64) -> [] u8 {
    sample: Sample;
    add_values(*sample, TRIANGLE, "VEC3", 3);
    add_values(*sample, float32.[0, last], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0], "VEC3", 2);
    return glb(sample, tprint(#string END
        'nodes':[{'mesh':0}],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
        'animations':[{'samplers':[{'input':1,'output':2}],'channels':[%]}]
    END, repeated("{'sampler':0,'target':{'node':0,'path':'translation'}}", channels)));
}

with_moving_skin :: (bones: s64, last: float32) -> [] u8 {
    sample := one_joint_sample();
    add_values(*sample, float32.[0, last], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0], "VEC3", 2);
    joints: [..] string;
    for 1..bones array_add(*joints, tprint("%", it));
    return glb(sample, tprint(#string END
        'nodes':[{'mesh':0,'skin':0},%],'skins':[{'joints':[%]}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}],
        'animations':[{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':1,'path':'translation'}}]}]
    END, repeated("{}", bones), joined(joints)));
}

expect_refusal :: (name: string, bytes: [] u8, reason: string) {
    start := cost_so_far();
    animations, error := animations_from(bytes);
    require(contains(error, reason) && !animations, "% give the error \"%\" without \"%\"", name, error, reason);
    expect_small_cost(name, start);
}

check_long_animations :: () {
    expect_refusal("1048577 frames", with_times(17476.27, 1), "more than 1,048,576 frames");
    expect_refusal("18 million frames", with_times(300000, 1), "more than 1,048,576 frames");
    expect_refusal("1000 tracks over 50 minutes", with_times(3000, 1000), "more than 134,217,728 steps");
    expect_refusal("43 tracks over 4.7 hours", with_times(17000, 43), "more than 134,217,728 steps");
    expect_refusal("17 bones over 4.7 hours", with_moving_skin(17, 17000), "more than 134,217,728 steps");

    NODES, TRACKS, BONES, PAIRS_OF_JOINTS :: 2, 1, 2, 1;
    NEEDED :: 61 * (NODES + 3 * TRACKS + 8 * BONES) + PAIRS_OF_JOINTS;
    for steps: s64.[NEEDED - 1, NEEDED] {
        animations, error := animations_from(with_moving_skin(2, 1), .{steps = steps});
        require(ifx steps < NEEDED then contains(error, "134,217,728 steps") else !error, "% steps for two bones in 61 frames give the error \"%\"", steps, error);
        free_list(animations);
    }

    FRAMES_OF_BOTH :: 61 + 31;
    _, error := animations_from(plain_leg(), .{frames = FRAMES_OF_BOTH - 1});
    require(contains(error, "animations[1]") && contains(error, "1,048,576 frames"), "the second animation past the limit gives the error \"%\"", error);
    animations:, error = animations_from(plain_leg(), .{frames = FRAMES_OF_BOTH});
    require(!error && animations.count == 2, "two animations at the limit give the error \"%\"", error);
    free_list(animations);
}

check_animations_of_many_nodes :: () {
    sample := one_joint_sample();
    add_values(*sample, float32.[0], "SCALAR", 1);
    add_values(*sample, float32.[5, 6, 7], "VEC3", 1);
    MOVES :: "{'samplers':[{'input':3,'output':4}],'channels':[{'sampler':0,'target':{'node':0,'path':'translation'}}]}";
    bytes := glb(sample, tprint("'nodes':[{'mesh':0,'translation':[1,2,3]},%],'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],'animations':[%,%]",
        repeated("{}", 50000), MOVES, repeated("{}", 200)));
    start := cost_so_far();
    animations, error := animations_from(bytes);
    require(!error && animations.count == 201, "201 animations give % and the error \"%\"", animations.count, error);
    expect_place("the moved node", animations[0].keyframe_poses[0][0], .{5, 6, 7});
    expect_place("the node at rest", animations[200].keyframe_poses[0][0], .{1, 2, 3});
    free_list(animations);
    expect_small_cost("201 animations over 50001 nodes", start);
}

check_long_name :: () {
    JOINTS :: 256;
    sample := one_joint_sample();
    matrices: [JOINTS * 16] float32;
    for joint: 0..JOINTS - 1 {
        for 0..3 matrices[16 * joint + 5 * it] = 1;
        matrices[16 * joint + 12] = cast(float32) joint;
    }
    add_values(*sample, matrices, "MAT4", JOINTS);
    name := talloc_string(5 << 20);
    memset(name.data, #char "a", name.count);
    bytes := glb(sample, tprint(#string END
        'nodes':[{'name':'%'},{'mesh':0,'skin':0}],'skins':[{'joints':[%],'inverseBindMatrices':3}],
        'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}]
    END, name, repeated("0", JOINTS)));
    start := cost_so_far();
    model, error := model_from(bytes);
    require(contains(error, "1 GiB") && !model.meshes, "a name of 5 MB on 256 bones gives the error \"%\"", error);
    expect_small_cost("a name of 5 MB on 256 bones", start);
}

check_sum_of_all_memory :: () {
    MANY :: 20000;
    ROOM_FOR_SMALL_THINGS :: 1 << 20;
    sample := one_joint_sample();
    add_values(*sample, float32.[0, 1], "SCALAR", 2);
    add_values(*sample, float32.[0, 0, 0, 1, 0, 0], "VEC3", 2);
    bytes := glb(sample, tprint(#string END
        'nodes':[{'name':'joint'},{'mesh':0,'skin':0},%],'skins':[{'joints':[%]},%],
        'meshes':[{'primitives':[%]}],'materials':[%],
        'textures':[{'source':0}],'images':[{'uri':'a.png'}],
        'animations':[{'name':'move','samplers':[{'input':3,'output':4}],'channels':[%]}]
    END, repeated("{}", MANY), repeated("0", MANY), repeated("{'joints':[0]}", MANY),
        repeated("{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}", MANY),
        repeated("{'pbrMetallicRoughness':{'baseColorTexture':{'index':0}}}", MANY),
        repeated("{'sampler':0,'target':{'node':0,'path':'translation'}}", MANY)));

    refused := true;
    room := 1 << 20;
    while refused {
        start := cost_so_far();
        model, error := model_from(bytes, allowance = .{bytes = room});
        if !error free_model(model);
        for_model := cost_so_far();
        animations, animation_error := animations_from(bytes, .{bytes = room});
        if !animation_error free_list(animations);
        for_animations := cost_so_far();

        for string.[error, animation_error] require(!it || contains(it, "1 GiB"), "room for % bytes gives the error \"%\"", room, it);
        for s64.[for_model.bytes - start.bytes, for_animations.bytes - for_model.bytes] {
            require(it < room + ROOM_FOR_SMALL_THINGS, "% bytes were requested where % are allowed", it, room);
        }
        require(for_animations.allocations == start.allocations, "room for % bytes leaves % allocations", room, for_animations.allocations - start.allocations);
        refused = error || animation_error;
        room += room / 8;
    }
}

check_many_skins :: () {
    JOINTS :: 256;
    sample := one_joint_sample();
    joints: [..] string;
    for 0..JOINTS - 1 array_add(*joints, tprint("%", it));
    skins := repeated(tprint("{'joints':[%]}", joined(joints)), 10);
    bytes := glb(sample, tprint(#string END
        'nodes':[%,{'mesh':0,'skin':9}],'skins':[%],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'JOINTS_0':1,'WEIGHTS_0':2}}]}]
    END, repeated("{}", JOINTS), skins));
    COMPARISONS :: 9 * JOINTS * JOINTS;
    _, error := model_from(bytes, allowance = .{steps = COMPARISONS});
    require(contains(error, "134,217,728 steps"), "ten skins of 256 joints give the error \"%\"", error);
    model:, error = model_from(bytes, allowance = .{steps = COMPARISONS + JOINTS * JOINTS});
    require(!error && model.skeleton.bones.count == JOINTS, "ten skins of 256 joints give % bones and the error \"%\"", model.skeleton.bones.count, error);
    free_model(model);
}

main :: () {
    heap := context.default_allocator;
    counting = .{count_allocations, *heap};
    context.allocator = temp;
    forget_messages();
    set_trace_log_callback(keep_message);

    check_types();
    check_quarter_turn_in_a_wide_chain(1);
    check_quarter_turn_in_a_wide_chain(-1);
    check_motions();
    check_half_way();
    check_flat_root();
    check_growing_from_flat();
    check_mirrors_in_playback();
    check_blends_beside_a_mirror();
    check_two_skins();
    check_two_skins_far_away();
    check_order_of_skins();
    check_carried_meshes();
    check_turning_without_a_skin();
    check_clips_beside_a_skin();
    check_skin_without_matrices();
    check_eight_bones_a_corner();
    check_many_bones();
    check_many_skins();
    check_sum_of_all_memory();
    check_long_name();
    check_long_animations();
    check_animations_of_many_nodes();
    check_every_limit();
    check_damaged_numbers();
    check_damaged_bytes();
    require(!live_allocations, "% allocations are left", live_allocations);
    print("PASS bones and animations of glTF\n");
}
