#scope_module

load_m3d_animations :: (file_name: string) -> [] ModelAnimation, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .[], unreadable;
    defer array_free(bytes);

    file: M3d_File;
    defer close_m3d(*file);
    animations: [] ModelAnimation;
    error := open_m3d(*file, bytes, file_name);
    if !error animations, error = m3d_animations(*file);
    if !error error = adopt_animations(animations);
    if error return .[], tprint("Could not load %. %", file_name, error);
    return animations, "";
}

M3d_Bone :: struct {
    parent: s64;
    name: string;
    stance: M3d_Stance;
}

M3d_Stance :: struct {
    place: s32;
    rotation: s32;
}

M3d_Skin :: struct {
    bones: [4] u8;
    weights: [4] float32;
}

TOO_MANY_M3D_BONES :: "It has more than 255 bones.";

read_m3d_skeleton :: (file: *M3d_File) -> error: string {
    found, reader := first_m3d_part(file, "BONE");
    if !found return "";
    sizes := file.sizes;
    bones, skins := read_m3d_count(*reader, sizes.bone), read_m3d_count(*reader, sizes.skin);
    if bones > MOST_BONES {
        file.too_many_bones = true;
        return "";
    }
    error: string;
    file.bones, error = allocate_values(*file.allowance, bones, M3d_Bone);
    if error return error;
    for * file.bones {
        it.parent = max(read_m3d_index(*reader, sizes.bone), M3D_NONE);
        it.name, error = read_m3d_name(file, *reader);
        if !error it.stance, error = read_stance(file, *reader);
        if !error && it.parent >= it_index error = tprint("Its parent % does not come before it.", it.parent);
        if error return tprint("bones[%]: %", it_index, error);
    }
    if reader.cut || skins > reader.rest.count return cut_off("BONE");
    file.skins, error = allocate_values(*file.allowance, skins, M3d_Skin);
    for * file.skins if !error {
        it.*, error = read_skin(file, *reader);
        if error error = tprint("skins[%]: %", it_index, error);
    }
    return error;
}

make_m3d_skeleton :: (file: *M3d_File, model: *Model) -> error: string {
    if !file.bones return "";
    count := file.bones.count + 1;
    skeleton := *model.skeleton;
    error: string;
    skeleton.bones, error = allocate_values(*file.allowance, count, BoneInfo);
    for * skeleton.bones it.* = .{parent = M3D_NONE};
    if !error skeleton.bind_pose, error = allocate_values(*file.allowance, count, Transform);
    if !error model.current_pose, error = allocate_values(*file.allowance, count, Transform);
    if !error model.bone_matrices, error = allocate_values(*file.allowance, count, Matrix);
    if error return error;
    for file.bones {
        info := *skeleton.bones[it_index];
        info.parent = it.parent;
        if it.name info.name = copy_string(it.name);
        error = place_bone(file, skeleton.bind_pose, it_index, place_of(file, it.stance), rotation_of(file, it.stance));
        if error return tprint("bones[%]: %", it_index, error);
    }
    skeleton.bones[file.bones.count].name = copy_string("NO BONE");
    skeleton.bind_pose[file.bones.count] = .{};
    for * model.bone_matrices {
        model.current_pose[it_index] = skeleton.bind_pose[it_index];
        it.* = Math.Matrix4_Identity;
    }
    return "";
}

m3d_skin_of :: (file: *M3d_File, vertex: M3d_Vertex) -> M3d_Skin {
    if vertex.skin >= 0 && vertex.skin < file.skins.count return file.skins[vertex.skin];
    return without_bone(file);
}

m3d_animations :: (file: *M3d_File) -> [] ModelAnimation, error: string {
    push_allocator(file.allocator);
    if file.too_many_bones return .[], TOO_MANY_M3D_BONES;
    count := 0;
    for file.parts if it.name == "ACTN" count += 1;
    if count && !file.bones return .[], "It has animations, but no bones for them.";
    error := spend(*file.allowance, count * size_of(ModelAnimation));
    if error return .[], error;

    animations: [..] ModelAnimation;
    array_reserve(*animations, count);
    for part: file.parts if part.name == "ACTN" {
        action:, error = read_action(file, part.content);
        if !error && !action.keyframes continue;
        animation := array_add(*animations);
        if !error error = make_animation(file, action, animation);
        if !error continue;
        number := animations.count - 1;
        free_animations(animations);
        return .[], tprint("animations[%]: %", number, error);
    }
    if !animations.count array_reset(*animations);
    return animations, "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

MOST_BONES :: 255;
MILLISECONDS_PER_POSE :: 17;

M3d_Action :: struct {
    name: string;
    milliseconds: s64;
    keyframes: [] M3d_Keyframe;
}

M3d_Keyframe :: struct {
    milliseconds: s64;
    changes: [] M3d_Change;
}

M3d_Change :: struct {
    bone: s32;
    stance: M3d_Stance;
}

read_stance :: (file: *M3d_File, reader: *M3d_Reader) -> M3d_Stance, error: string {
    stance: M3d_Stance;
    stance.place = read_m3d_index(reader, file.sizes.vertex);
    stance.rotation = read_m3d_index(reader, file.sizes.vertex);
    for s32.[stance.place, stance.rotation] if it < 0 || it >= file.vertices.count {
        return stance, not_there("vertex", it, file.vertices.count);
    }
    return stance, "";
}

place_of :: (file: *M3d_File, stance: M3d_Stance) -> Vector3 {
    return file.vertices[stance.place].place.xyz * file.scale;
}

rotation_of :: (file: *M3d_File, stance: M3d_Stance) -> Quaternion {
    return unit_rotation(file.vertices[stance.rotation].place.component);
}

place_bone :: (file: *M3d_File, pose: ModelAnimPose, bone: s64, translation: Vector3, rotation: Quaternion) -> error: string {
    placed := Transform.{translation = translation, rotation = rotation};
    parent := file.bones[bone].parent;
    if parent >= 0 {
        above := pose[parent];
        placed.translation = above.translation + vector3_rotate_by_quaternion(translation, above.rotation);
        placed.rotation = above.rotation * rotation;
    }
    pose[bone] = placed;
    for placed.translation.component if !Math.is_finite(it) return "Its place is not a finite number.";
    return "";
}

read_skin :: (file: *M3d_File, reader: *M3d_Reader) -> M3d_Skin, error: string {
    stored: [8] u8;
    if file.sizes.weights == 1 stored[0] = 255;
    else for 0..file.sizes.weights - 1 stored[it] = read_m3d(reader, u8);
    skin: M3d_Skin;
    sum := 0;
    for weight, i: stored if weight {
        bone := read_m3d_index(reader, file.sizes.bone);
        if reader.cut || i >= skin.bones.count continue;
        if bone < 0 || bone >= file.bones.count return skin, not_there("bone", bone, file.bones.count);
        skin.bones[i], skin.weights[i] = xx bone, xx weight;
        sum += weight;
    }
    if reader.cut return skin, cut_off("BONE");
    if !sum return without_bone(file), "";
    for * skin.weights it.* /= sum;
    return skin, "";
}

without_bone :: (file: *M3d_File) -> M3d_Skin {
    return .{bones = .[xx file.bones.count, 0, 0, 0], weights = .[1, 0, 0, 0]};
}

read_action :: (file: *M3d_File, content: [] u8) -> M3d_Action, error: string {
    push_allocator(m3d_pool(file));
    reader := M3d_Reader.{rest = content};
    action: M3d_Action;
    error: string;
    action.name, error = read_m3d_name(file, *reader);
    count := cast(s64) read_m3d(*reader, u16);
    if !count || error return action, error;
    action.milliseconds = read_m3d(*reader, u32);
    action.keyframes, error = allocate_values(*file.allowance, count, M3d_Keyframe);
    for * action.keyframes if !error {
        it.milliseconds = read_m3d(*reader, u32);
        it.changes, error = read_changes(file, *reader);
        if error error = tprint("keyframes[%]: %", it_index, error);
    }
    return action, error;
}

read_changes :: (file: *M3d_File, reader: *M3d_Reader) -> [] M3d_Change, error: string {
    count := read_m3d_count(reader, file.sizes.changes);
    if reader.cut || count > reader.rest.count return .[], cut_off("ACTN");
    changes, error := allocate_values(*file.allowance, count, M3d_Change);
    for * changes {
        it.bone = read_m3d_index(reader, file.sizes.bone);
        it.stance, error = read_stance(file, reader);
        if reader.cut return .[], cut_off("ACTN");
        if !error && (it.bone < 0 || it.bone >= file.bones.count) error = not_there("bone", it.bone, file.bones.count);
        if error return .[], error;
    }
    return changes, error;
}

make_animation :: (file: *M3d_File, action: M3d_Action, animation: *ModelAnimation) -> error: string {
    bones := file.bones.count;
    count := max(action.milliseconds / MILLISECONDS_PER_POSE, 1);
    animation.bone_count = bones + 1;
    if action.name animation.name = copy_string(action.name);
    error := spend_frames(*file.allowance, count);
    if !error error = spend_steps(*file.allowance, count * bones * STEPS_PER_BONE);
    if !error animation.keyframe_poses, error = allocate_poses(*file.allowance, count, bones + 1);
    if error return error;

    current, next: [MOST_BONES] M3d_Stance;
    for file.bones current[it_index] = it.stance;
    passed, last, coming := 0, 0, -1;
    for pose, frame: animation.keyframe_poses {
        now := frame * MILLISECONDS_PER_POSE;
        while passed < action.keyframes.count && action.keyframes[passed].milliseconds <= now {
            last = action.keyframes[passed].milliseconds;
            change(current, action.keyframes[passed]);
            passed += 1;
        }
        following := action.keyframes[passed % action.keyframes.count];
        if coming != passed {
            next = current;
            change(next, following);
            coming = passed;
        }
        progress: float32 = 1;
        if now == last progress = 0;
        else if following.milliseconds > last progress = cast(float32) (now - last) / (following.milliseconds - last);
        for bone: 0..bones - 1 {
            place := lerp(place_of(file, current[bone]), place_of(file, next[bone]), progress);
            rotation := quaternion_slerp(rotation_of(file, current[bone]), rotation_of(file, next[bone]), progress);
            error = place_bone(file, pose, bone, place, rotation);
            if error return tprint("frame %, bone %: %", frame, bone, error);
        }
        pose[bones] = .{};
    }
    return "";
}

change :: (stances: [] M3d_Stance, keyframe: M3d_Keyframe) {
    for keyframe.changes stances[it.bone] = it.stance;
}
