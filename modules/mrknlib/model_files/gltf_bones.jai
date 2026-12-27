#scope_module

load_gltf_animations :: (file_name: string) -> [] ModelAnimation, error: string {
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .[], unreadable;
    defer array_free(bytes);

    file: Gltf_File;
    defer close_gltf(*file);
    animations: [] ModelAnimation;
    error := open_gltf(*file, bytes, file_name);
    if !error animations, error = gltf_animations(*file);
    if !error error = adopt_animations(animations);
    if error return .[], tprint("Could not load %. %", file_name, error);
    return animations, "";
}

Gltf_Bones :: struct {
    list: [..] Gltf_Bone;
    first_of_node: [] s64;
    from_carrier: [] Matrix;
    carriers: [] s64;
    skins: [] Gltf_Placed_Skin;
    chain: [] s64;
    too_many: bool;
    move: bool;
}

Gltf_Bone :: struct {
    node: s64;
    parent: s64;
    next_of_node: s64;
    rest: Transform;
    size_of_skin: float32;
}

Gltf_Placed_Skin :: struct {
    place: Matrix;
    size: float32;
    rests: [] Transform;
    bones: [] s64;
}

find_bones :: (file: *Gltf_File) -> error: string {
    nodes, skins := file.document.nodes, file.document.skins;
    bones := *file.bones;
    bones.first_of_node = NewArray(nodes.count, s64);
    for * bones.first_of_node it.* = GLTF_NONE;
    refused := spend(*file.allowance, skins.count * size_of(Gltf_Placed_Skin));
    if refused return refused;
    bones.skins = NewArray(skins.count, Gltf_Placed_Skin);
    for skin, i: skins {
        error := place_skin(file, skin, *bones.skins[i]);
        if error return tprint("skins[%]: %", i, error);
    }
    for * placed, i: bones.skins {
        placed.bones = NewArray(placed.rests.count, s64);
        for rest, n: placed.rests {
            if bones.too_many break;
            refused = spend_steps(*file.allowance, bones.list.count);
            if refused return refused;
            placed.bones[n] = add_bone(bones, .{node = skins[i].joints[n], rest = rest, size_of_skin = placed.size});
        }
    }

    moves := moving_nodes(file);
    bones.carriers = NewArray(nodes.count, s64);
    bones.from_carrier = NewArray(nodes.count, Matrix);
    for node: file.order {
        parent := file.parents[node];
        bones.carriers[node], bones.from_carrier[node] = node, matrix_identity();
        if moves[node] || bones.first_of_node[node] != GLTF_NONE continue;
        bones.carriers[node] = ifx parent == GLTF_NONE then GLTF_NONE else bones.carriers[parent];
        if parent != GLTF_NONE bones.from_carrier[node] = bones.from_carrier[parent] * local_placement(nodes[node]).world;
    }
    for node, n: nodes {
        carrier := bones.carriers[n];
        if node.mesh == GLTF_NONE || node.skin != GLTF_NONE || carrier == GLTF_NONE || bones.first_of_node[carrier] != GLTF_NONE continue;
        rest, finite := rest_of(file.worlds[carrier]);
        if !finite return tprint("nodes[%]: %", carrier, NOT_FINITE);
        add_bone(bones, .{node = carrier, rest = rest});
    }

    if bones.too_many {
        bones.list.count = 0;
        return "";
    }
    above := NewArray(nodes.count, s64);
    for node: file.order {
        parent := file.parents[node];
        if parent == GLTF_NONE above[node] = GLTF_NONE;
        else above[node] = ifx bones.first_of_node[parent] != GLTF_NONE then bones.first_of_node[parent] else above[parent];
    }
    for * bones.list it.parent = above[it.node];
    bones.chain = nodes_above_bones(file);
    for bones.chain if moves[it] bones.move = true;
    return "";
}

make_skeleton :: (file: *Gltf_File, model: *Model) -> error: string {
    bones := file.bones.list;
    if !bones return "";
    error: string;
    name_bytes := 0;
    for bones name_bytes += file.document.nodes[it.node].name.count;
    error = spend(*file.allowance, name_bytes);
    if !error model.skeleton.bones, error = allocate_values(*file.allowance, bones.count, BoneInfo);
    if error return error;
    for bone, i: bones model.skeleton.bones[i] = .{name = copy_string(file.document.nodes[bone.node].name), parent = bone.parent};
    model.skeleton.bind_pose, error = allocate_values(*file.allowance, bones.count, Transform);
    if !error model.current_pose, error = allocate_values(*file.allowance, bones.count, Transform);
    if !error model.bone_matrices, error = allocate_values(*file.allowance, bones.count, Matrix);
    if error return error;
    for bone, i: bones {
        model.skeleton.bind_pose[i], model.current_pose[i] = bone.rest, bone.rest;
        model.bone_matrices[i] = matrix_identity();
    }
    return "";
}

hang_on_bones :: (file: *Gltf_File, node: s64, attributes: Gltf_Attributes, mesh: *Mesh) -> place: Matrix, error: string {
    number, bones := file.document.nodes[node].skin, *file.bones;
    if number != GLTF_NONE && attributes.JOINTS_0 != GLTF_NONE && attributes.WEIGHTS_0 != GLTF_NONE {
        skin := bones.skins[number];
        error: string;
        if !bones.too_many error = read_weights(file, attributes, skin.bones, mesh);
        return skin.place, error;
    }

    carrier := bones.carriers[node];
    if bones.too_many || carrier == GLTF_NONE || bones.first_of_node[carrier] == GLTF_NONE return file.worlds[node].world, "";
    bone := bones.first_of_node[carrier];
    error: string;
    mesh.bone_indices, error = allocate_values(*file.allowance, SLOTS * mesh.vertex_count, u8);
    if !error mesh.bone_weights, error = allocate_values(*file.allowance, SLOTS * mesh.vertex_count, float32);
    if error return .{}, error;
    for 0..SLOTS * mesh.vertex_count - 1 {
        first := it % SLOTS == 0;
        mesh.bone_indices[it], mesh.bone_weights[it] = ifx first then cast(u8) bone, ifx first then 1.0;
    }
    mesh.bone_count = bones.list.count;
    return matrix_of(bones.list[bone].rest) * bones.from_carrier[node], "";
}

gltf_animations :: (file: *Gltf_File) -> [] ModelAnimation, error: string {
    stored := file.document.animations;
    if !stored return .[], "";
    if file.bones.too_many return .[], TOO_MANY_BONES;
    if !file.bones.move return .[], "Its animations move no bones and no meshes.";
    push_allocator(file.allocator);
    error := spend(*file.allowance, file.document.nodes.count * MOMENT_BYTES);
    if error return .[], error;
    animations:, error = allocate_values(*file.allowance, stored.count, ModelAnimation);
    if error return .[], error;
    for * animations it.* = .{};
    moment := moment_at_rest(file);
    defer free_moment(moment);
    for stored {
        error = read_animation(file, it, *moment, *animations[it_index]);
        if !error continue;
        free_animations(animations);
        return .[], tprint("animations[%]: %", it_index, error);
    }
    return animations, "";
}

TOO_MANY_BONES :: "It has more than 256 bones.";

#scope_file

MOST_BONES :: 256;
SLOTS :: 4;
FRAMES_PER_SECOND :: 60;
NOT_FINITE :: "Its place is not a finite number.";

rest_of :: (placed: Placement) -> Transform, finite: bool {
    rest, finite := transform_of(placed);
    if !rest.scale.x rest.scale.x = 1;
    if !rest.scale.y rest.scale.y = 1;
    if !rest.scale.z rest.scale.z = 1;
    return rest, finite;
}

place_skin :: (file: *Gltf_File, skin: Gltf_Skin, placed: *Gltf_Placed_Skin) -> error: string {
    nodes, joints := file.document.nodes, skin.joints;
    if !joints return "It has no joints.";
    refused := spend(*file.allowance, joints.count * (size_of(Matrix) + size_of(Transform) + size_of(s64)));
    if refused return refused;
    for joints if it >= nodes.count return tprint("It uses the node %, but there are only %.", it, nodes.count);
    to_joints := NewArray(joints.count, Matrix, initialize = false);
    for * to_joints it.* = matrix_identity();
    if skin.inverse_bind_matrices != GLTF_NONE {
        numbers, error := read_accessor_as(file, skin.inverse_bind_matrices, "MAT4", joints.count);
        if error return error;
        for * to_joints it.* = transpose((cast(*Matrix) *numbers[16 * it_index]).*);
    }

    placed.place = matrix_identity();
    for joints {
        place := file.worlds[it].world * to_joints[it_index];
        _, invertible := matrix_invert(place);
        if !invertible continue;
        placed.place = place;
        break;
    }
    placed.rests = NewArray(joints.count, Transform);
    for joint, i: joints {
        from_joint, invertible := matrix_invert(to_joints[i]);
        if !invertible return tprint("The inverse bind matrix of its joint % has no inverse.", i);
        finite: bool;
        in_scene := file.worlds[joint];
        in_scene.world = placed.place * from_joint;
        placed.rests[i], finite = rest_of(in_scene);
        if !finite return tprint("nodes[%]: %", joint, NOT_FINITE);
        placed.size = max(placed.size, distance(placed.rests[0].translation, placed.rests[i].translation));
    }
    return "";
}

add_bone :: (bones: *Gltf_Bones, bone: Gltf_Bone) -> s64 {
    if bones.too_many return 0;
    nearest, known := GLTF_NONE, bones.first_of_node[bone.node];
    smallest: float32;
    while known != GLTF_NONE {
        same, gap := same_place(bones.list[known], bone);
        if same && (nearest == GLTF_NONE || gap < smallest) nearest, smallest = known, gap;
        known = bones.list[known].next_of_node;
    }
    if nearest != GLTF_NONE return nearest;
    if bones.list.count == MOST_BONES {
        bones.too_many = true;
        return 0;
    }
    number := bones.list.count;
    array_add(*bones.list, bone);
    bones.list[number].next_of_node = bones.first_of_node[bone.node];
    bones.first_of_node[bone.node] = number;
    return number;
}

same_place :: (a: Gltf_Bone, b: Gltf_Bone) -> bool, gap: float32 {
    TOLERANCE :: 0.00001;
    apart := distance(a.rest.translation, b.rest.translation);
    left, right := matrix_of(a.rest), matrix_of(b.rest);
    size, gap: float32;
    for row: 0..2 for column: 0..2 {
        size = max(size, abs(left.coef[row][column]), abs(right.coef[row][column]));
        gap = max(gap, abs(left.coef[row][column] - right.coef[row][column]));
    }
    return apart <= TOLERANCE * min(a.size_of_skin, b.size_of_skin) && gap <= TOLERANCE * size, apart + gap;
}

moving_nodes :: (file: *Gltf_File) -> [] bool {
    moves := NewArray(file.document.nodes.count, bool);
    for file.document.animations for it.channels {
        node := it.target.node;
        if node >= 0 && node < moves.count && part_of(it) != .OTHER moves[node] = true;
    }
    return moves;
}

read_accessor_as :: (file: *Gltf_File, index: s64, type: string, count: s64) -> [] float32, error: string {
    accessor, missing := accessor_at(file, index);
    if missing return .[], missing;
    if accessor.type != type return .[], tprint("accessors[%] has the type % instead of %.", index, accessor.type, type);
    values, error := read_accessor(file, index, float32, count);
    return values, error;
}

read_weights :: (file: *Gltf_File, attributes: Gltf_Attributes, bones: [] s64, mesh: *Mesh) -> error: string {
    slots := SLOTS * mesh.vertex_count;
    joints, weights, error := read_influences(file, attributes.JOINTS_0, attributes.WEIGHTS_0, mesh.vertex_count);
    mesh.bone_weights = weights;
    defer array_free(joints);
    if error || !weights return error;
    if attributes.JOINTS_1 != GLTF_NONE && attributes.WEIGHTS_1 != GLTF_NONE {
        more_joints:, more_weights:, error = read_influences(file, attributes.JOINTS_1, attributes.WEIGHTS_1, mesh.vertex_count);
        defer array_free(more_joints);
        defer array_free(more_weights);
        if error return error;
        if more_weights warn(file, "Corners with more than four bones keep the four strongest of the first eight.");
        for more_weights keep_strongest(it, more_joints[it_index], array_view(weights, it_index / SLOTS * SLOTS, SLOTS), array_view(joints, it_index / SLOTS * SLOTS, SLOTS));
    }

    mesh.bone_indices, error = allocate_values(*file.allowance, slots, u8);
    if error return error;
    for joints {
        if it >= bones.count && weights[it_index] return tprint("Vertex % hangs on the joint %, but the skin has only %.", it_index / SLOTS, it, bones.count);
        mesh.bone_indices[it_index] = ifx weights[it_index] then cast(u8) bones[it];
    }
    mesh.bone_count = file.bones.list.count;
    return "";
}

read_influences :: (file: *Gltf_File, joints_at: s64, weights_at: s64, vertex_count: s64) -> joints: [] u32, weights: [] float32, error: string {
    accessor, error := accessor_at(file, joints_at);
    if error return .[], .[], error;
    if accessor.type != "VEC4" || !is_unsigned(accessor.component_type) return .[], .[], "Its joints are not VEC4 of whole numbers without a sign.";
    weights:, error = read_attribute(file, weights_at, vertex_count, "VEC4");
    if error || !weights return .[], .[], error;
    joints:, error = read_accessor(file, joints_at, u32, vertex_count);
    if !error return joints, weights, "";
    array_free(weights);
    return .[], .[], error;
}

keep_strongest :: (weight: float32, joint: u32, weights: [] float32, joints: [] u32) {
    weakest := 0;
    for weights if it < weights[weakest] weakest = it_index;
    if weight > weights[weakest] weights[weakest], joints[weakest] = weight, joint;
}

Gltf_Part :: enum {
    TRANSLATION;
    ROTATION;
    SCALE;
    OTHER;
}

Gltf_Track :: struct {
    node: s64;
    part: Gltf_Part;
    cubic, stepped: bool;
    times: [] float32;
    values: [] float32;
    key: s64;
}

part_of :: (channel: Gltf_Channel) -> Gltf_Part {
    if channel.target.path == {
        case "translation"; return .TRANSLATION;
        case "rotation";    return .ROTATION;
        case "scale";       return .SCALE;
    }
    return .OTHER;
}

read_tracks :: (file: *Gltf_File, stored: Gltf_Animation, tracks: *[..] Gltf_Track) -> error: string {
    refused := spend(*file.allowance, stored.channels.count * size_of(Gltf_Track));
    if refused return refused;
    array_reserve(tracks, stored.channels.count);
    for stored.channels {
        part, node, nodes := part_of(it), it.target.node, file.document.nodes.count;
        if node == GLTF_NONE || part == .OTHER continue;
        if node < 0 || node >= nodes return tprint("channels[%] moves the node %, but there are only %.", it_index, node, nodes);
        if it.sampler < 0 || it.sampler >= stored.samplers.count {
            return tprint("channels[%] uses the sampler %, but there are only %.", it_index, it.sampler, stored.samplers.count);
        }
        track, error := read_track(file, stored.samplers[it.sampler], part);
        if error return tprint("samplers[%]: %", it.sampler, error);
        track.node = node;
        array_add(tracks, track);
    }
    return "";
}

read_track :: (file: *Gltf_File, sampler: Gltf_Sampler, part: Gltf_Part) -> Gltf_Track, error: string {
    track := Gltf_Track.{part = part, cubic = sampler.interpolation == "CUBICSPLINE", stepped = sampler.interpolation == "STEP"};
    if !track.cubic && !track.stepped && sampler.interpolation != "LINEAR" return track, tprint("The interpolation \"%\" is not known.", sampler.interpolation);
    times, error := accessor_at(file, sampler.input);
    if error return track, error;
    if !times.count return track, "It has no times.";
    track.times, error = read_accessor_as(file, sampler.input, "SCALAR", times.count);
    if error return track, error;
    for 1..track.times.count - 1 if track.times[it] < track.times[it - 1] {
        array_free(track.times);
        return track, tprint("Its time % lies before the one ahead of it.", it);
    }
    track.values, error = read_accessor_as(file, sampler.output, ifx part == .ROTATION then "VEC4" else "VEC3", ifx track.cubic then 3 * cast(s64) times.count else times.count);
    if error array_free(track.times);
    return track, error;
}

read_animation :: (file: *Gltf_File, stored: Gltf_Animation, moment: *Gltf_Moment, animation: *ModelAnimation) -> error: string {
    tracks: [..] Gltf_Track;
    defer {
        for tracks {
            array_free(it.times);
            array_free(it.values);
        }
        array_free(tracks);
    }
    error := read_tracks(file, stored, *tracks);
    if error return error;
    duration: float32;
    for tracks duration = max(duration, it.times[it.times.count - 1]);

    frames := cast(s64) min(duration * FRAMES_PER_SECOND, cast(float32) MOST_FRAMES) + 1;
    animation.bone_count = file.bones.list.count;
    error = spend_frames(*file.allowance, frames);
    steps_per_frame := file.bones.chain.count + tracks.count * STEPS_PER_TRACK + file.bones.list.count * STEPS_PER_BONE;
    if !error error = spend_steps(*file.allowance, frames * steps_per_frame);
    if !error error = spend(*file.allowance, stored.name.count);
    if error return error;
    animation.name = copy_string(stored.name);
    animation.keyframe_poses, error = allocate_poses(*file.allowance, frames, animation.bone_count);
    if error return error;

    start_moving(file, moment, tracks);
    defer stop_moving(file, moment, tracks);
    for pose, frame: animation.keyframe_poses {
        move_nodes(file, moment, tracks, cast(float32) frame / FRAMES_PER_SECOND);
        for bone, i: file.bones.list {
            finite: bool;
            pose[i], finite = transform_of(moment.worlds[bone.node]);
            if !finite return tprint("frame %, nodes[%]: %", frame, bone.node, NOT_FINITE);
        }
    }
    return "";
}

nodes_above_bones :: (file: *Gltf_File) -> [] s64 {
    needed := NewArray(file.order.count, bool);
    defer array_free(needed);
    count := 0;
    for bone: file.bones.list {
        node := bone.node;
        while node != GLTF_NONE && !needed[node] {
            needed[node] = true;
            count += 1;
            node = file.parents[node];
        }
    }
    nodes: [..] s64;
    array_reserve(*nodes, count);
    for file.order if needed[it] array_add(*nodes, it);
    return nodes;
}

Gltf_Moment :: struct {
    moves: [] bool;
    places: [] Transform;
    locals: [] Placement;
    worlds: [] Placement;
}

MOMENT_BYTES :: size_of(bool) + size_of(Transform) + 2 * size_of(Placement);

moment_at_rest :: (file: *Gltf_File) -> Gltf_Moment {
    nodes := file.document.nodes;
    moment := Gltf_Moment.{NewArray(nodes.count, bool), NewArray(nodes.count, Transform), NewArray(nodes.count, Placement), NewArray(nodes.count, Placement)};
    for nodes moment.locals[it_index] = local_placement(it);
    return moment;
}

start_moving :: (file: *Gltf_File, moment: *Gltf_Moment, tracks: [] Gltf_Track) {
    for tracks if !moment.moves[it.node] {
        moment.moves[it.node] = true;
        moment.places[it.node] = local_transform(file.document.nodes[it.node]);
    }
}

stop_moving :: (file: *Gltf_File, moment: *Gltf_Moment, tracks: [] Gltf_Track) {
    for tracks if moment.moves[it.node] {
        moment.moves[it.node] = false;
        moment.locals[it.node] = local_placement(file.document.nodes[it.node]);
    }
}

free_moment :: (moment: Gltf_Moment) {
    array_free(moment.moves);
    array_free(moment.places);
    array_free(moment.locals);
    array_free(moment.worlds);
}

move_nodes :: (file: *Gltf_File, moment: *Gltf_Moment, tracks: [] Gltf_Track, time: float32) {
    for * track: tracks {
        value, place := value_at(track, time), *moment.places[track.node];
        if track.part == {
            case .TRANSLATION; place.translation = .{value.x, value.y, value.z};
            case .ROTATION;    place.rotation = unit_rotation(value.component);
            case .SCALE;       place.scale = .{value.x, value.y, value.z};
        }
    }
    for file.bones.chain {
        parent := file.parents[it];
        if moment.moves[it] moment.locals[it] = placement_of(moment.places[it]);
        moment.worlds[it] = ifx parent == GLTF_NONE then moment.locals[it] else placed_below(moment.worlds[parent], moment.locals[it]);
    }
}

value_at :: (track: *Gltf_Track, time: float32) -> Vector4 {
    times := track.times;
    while track.key + 1 < times.count && times[track.key + 1] <= time track.key += 1;
    key := track.key;
    start := key_value(track, key);
    if track.stepped || key + 1 == times.count || time <= times[key] return start;
    end := key_value(track, key + 1);
    seconds := times[key + 1] - times[key];
    progress := (time - times[key]) / seconds;
    if track.cubic {
        return cubic_hermite(start, stored_value(track, 3 * key + 2) * seconds, end, stored_value(track, 3 * key + 3) * seconds, progress);
    }
    if track.part != .ROTATION return lerp(start, end, progress);
    turned := quaternion_slerp(unit_rotation(start.component), unit_rotation(end.component), progress);
    return .{turned.x, turned.y, turned.z, turned.w};
}

key_value :: (track: *Gltf_Track, key: s64) -> Vector4 {
    return stored_value(track, ifx track.cubic then 3 * key + 1 else key);
}

stored_value :: (track: *Gltf_Track, index: s64) -> Vector4 {
    if track.part == .ROTATION return (cast(*Vector4) *track.values[4 * index]).*;
    value := (cast(*Vector3) *track.values[3 * index]).*;
    return .{value.x, value.y, value.z, 0};
}

#import "Basic";
#import "Math";
