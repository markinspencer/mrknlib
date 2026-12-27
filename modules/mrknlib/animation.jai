ModelAnimation :: struct {
    name: string;
    bone_count: s64;
    keyframe_poses: [] ModelAnimPose;
    id: u64;
}

update_model_animation :: (model: Model, anim: ModelAnimation, frame: float32) -> bool, string {
    ok, error := update_model_animation(model, anim, frame, anim, frame, 0);
    return ok, error;
}

update_model_animation :: (model: Model, anim_a: ModelAnimation, frame_a: float32, anim_b: ModelAnimation, frame_b: float32, blend: float32) -> bool, string {
    #if D3D12 return false, refused_without_vulkan("update_model_animation");
    first, error := moment_of(model, anim_a, frame_a);
    if error return false, error;
    second:, error = moment_of(model, anim_b, frame_b);
    if error return false, error;
    if !(blend >= 0 && blend <= 1) return false, "The blend must be a number from 0 to 1.";
    error = meshes_error(model);
    if !error error = move_model(model, first, second, blend);
    if error return false, error;
    for mesh, i: model.meshes if hangs_on_bones(mesh) && mesh.anim_vertices {
        points, normals := mesh.anim_vertices, mesh.anim_normals;
        if shader_moves(model, i) points, normals = mesh.vertices, mesh.normals;
        ok:, error = update_mesh_buffer(mesh, .POSITION, points, 0);
        if ok && mesh.normals ok, error = update_mesh_buffer(mesh, .NORMAL, normals, 0);
        if !ok return false, error;
    }
    return true, "";
}

is_model_animation_valid :: (model: Model, anim: ModelAnimation) -> bool {
    return !unloaded_error(model, anim) && model.skeleton.bones.count == anim.bone_count;
}

unload_model_animations :: (animations: [] ModelAnimation) -> bool, string {
    id := ownership.owner_of(animations.data);
    if ownership.items_of(id) == animations.count && ownership.release(id, .ANIMATIONS) return true, "";
    return false, "Provide the whole list from load_model_animations(). This one was never loaded or is already unloaded.";
}

#scope_module

adopt_animations :: (animations: [] ModelAnimation) -> error: string {
    if !animations.count return "This file has no animations.";
    id := renderer_types.take_ids();
    ownership.own(id, .ANIMATIONS, animations.count);
    ownership.keep(id, animations.data);
    for * animations {
        it.id = id;
        ownership.keep(id, it.name.data);
        ownership.keep(id, it.keyframe_poses.data);
        for pose: it.keyframe_poses ownership.keep(id, pose.data);
    }
    return "";
}

#scope_file


BONES_OF_A_VERTEX :: 4;

Moment :: struct {
    from, to: ModelAnimPose;
    progress: float32;
}

moment_of :: (model: Model, anim: ModelAnimation, frame: float32) -> Moment, error: string {
    error := animation_error(model, anim);
    if error return .{}, error;
    if !Math.is_finite(frame) return .{}, "The frame must be a finite number.";
    poses := anim.keyframe_poses;
    turns := Math.floor(cast(float64) frame / poses.count);
    place := frame - turns * poses.count;
    current := cast(s64) place;
    if current >= poses.count current, place = 0, 0;
    return .{poses[current], poses[(current + 1) % poses.count], cast(float32) (place - current)}, "";
}

move_model :: (model: Model, first: Moment, second: Moment, blend: float32) -> error: string {
    push_allocator(context.default_allocator);
    bones := model.skeleton.bones.count;
    pose := NewArray(bones, Transform, initialize = false);
    defer array_free(pose);
    points := NewArray(bones, Matrix, initialize = false);
    defer array_free(points);
    normals := NewArray(bones, Matrix, initialize = false);
    defer array_free(normals);
    for * pose {
        it.* = transform_at(first, it_index);
        if blend it.* = between(it.*, transform_at(second, it_index), blend);
        points[it_index] = matrix_multiply(matrix_invert(matrix_of(model.skeleton.bind_pose[it_index])), matrix_of(it.*));
        inverse, invertible := matrix_invert(points[it_index]);
        normals[it_index] = ifx invertible then transpose(inverse) else Matrix.{};
    }

    numbers: s64;
    for mesh, i: model.meshes if hangs_on_bones(mesh) && !shader_moves(model, i) numbers += mesh.vertices.count + mesh.normals.count;
    moved := NewArray(numbers, float32, initialize = false);
    defer array_free(moved);
    rest := moved;
    for mesh, i: model.meshes if hangs_on_bones(mesh) && !shader_moves(model, i) {
        vertices := take(*rest, mesh.vertices.count);
        if !move_vertices(mesh, points, vertices) return tprint("meshes[%]: The animation moves a vertex to a place that is not a finite number.", i);
        turn_normals(mesh, normals, take(*rest, mesh.normals.count));
    }

    rest = moved;
    for * mesh, i: model.meshes if hangs_on_bones(mesh.*) && !shader_moves(model, i) {
        keep_moved(mesh.id, *mesh.anim_vertices, take(*rest, mesh.vertices.count));
        keep_moved(mesh.id, *mesh.anim_normals, take(*rest, mesh.normals.count));
    }
    fill(model.current_pose, pose);
    fill(model.bone_matrices, points);
    return "";
}

unloaded_error :: (model: Model, anim: ModelAnimation) -> error: string {
    if model.id && !ownership.is_live(model.id, .MODEL) return MODEL_UNLOADED;
    if anim.id && !ownership.is_live(anim.id, .ANIMATIONS) return "This animation is already unloaded.";
    return "";
}

animation_error :: (model: Model, anim: ModelAnimation) -> error: string {
    unloaded := unloaded_error(model, anim);
    if unloaded return unloaded;
    bones := model.skeleton.bones.count;
    if !bones return "This model has no bones.";
    if model.skeleton.bind_pose.count != bones || model.current_pose.count != bones || model.bone_matrices.count != bones {
        return "Model.skeleton.bind_pose, Model.current_pose and Model.bone_matrices need one entry for each bone.";
    }
    if anim.bone_count != bones return tprint("The animation is for % bones, but the model has %.", anim.bone_count, bones);
    if !anim.keyframe_poses.count return "The animation has no frames.";
    for anim.keyframe_poses if it.count != bones return tprint("Frame % of the animation has % bones instead of %.", it_index, it.count, bones);
    return "";
}

hangs_on_bones :: (mesh: Mesh) -> bool {
    return mesh.bone_indices.count && mesh.bone_weights.count;
}

shader_moves :: (model: Model, mesh_index: s64) -> bool {
    if mesh_index >= model.mesh_material.count return false;
    material := model.mesh_material[mesh_index];
    if material < 0 || material >= model.materials.count return false;
    shader := model.materials[material].shader;
    return is_shader_valid(shader) && shader.locs.count > cast(s64) ShaderLocationIndex.VERTEX_BONEIDS && shader.locs[ShaderLocationIndex.VERTEX_BONEIDS] >= 0;
}

meshes_error :: (model: Model) -> error: string {
    for mesh, i: model.meshes if hangs_on_bones(mesh) {
        error := mesh_error(mesh, model.skeleton.bones.count);
        if error return tprint("meshes[%]: %", i, error);
    }
    return "";
}

mesh_error :: (mesh: Mesh, bones: s64) -> error: string {
    facts := ifx window.handle != null then backend.mesh_facts(mesh.id);
    if !facts || facts.lit return "Provide an uploaded mesh. This one is empty or already unloaded.";
    if mesh.vertex_count != facts.vertex_count return "Mesh.vertex_count has changed since the upload.";
    if mesh.vertices.count != 3 * mesh.vertex_count return "Mesh.vertices needs 3 numbers for each vertex.";
    if mesh.bone_indices.count != BONES_OF_A_VERTEX * mesh.vertex_count || mesh.bone_weights.count != mesh.bone_indices.count {
        return "Mesh.bone_indices and Mesh.bone_weights need 4 numbers for each vertex.";
    }
    if mesh.normals && (mesh.normals.count != mesh.vertices.count || !facts.array_bytes[MeshBuffer.NORMAL]) {
        return "Mesh.normals needs 3 numbers for each vertex, already in upload_mesh().";
    }
    if mesh.anim_vertices && mesh.anim_vertices.count != mesh.vertices.count return "Mesh.anim_vertices needs 3 numbers for each vertex.";
    if mesh.anim_normals && mesh.anim_normals.count != mesh.normals.count return "Mesh.anim_normals needs 3 numbers for each vertex.";
    for mesh.bone_indices if it >= bones && mesh.bone_weights[it_index] {
        return tprint("Vertex % hangs on the bone %, but the model has only %.", it_index / BONES_OF_A_VERTEX, it, bones);
    }
    return "";
}

keep_moved :: (mesh_id: u64, kept: *[] float32, moved: [] float32) {
    if !moved return;
    if !kept.* {
        kept.* = NewArray(moved.count, float32, initialize = false);
        ownership.keep(mesh_id, kept.data);
    }
    fill(kept.*, moved);
}

transform_at :: (moment: Moment, bone: s64) -> Transform {
    return between(moment.from[bone], moment.to[bone], moment.progress);
}

between :: (start: Transform, end: Transform, amount: float32) -> Transform {
    if amount == 1 return end;
    if have_same_signs(start.scale, end.scale) return mix(start, end, amount);

    half_turn := nearest_half_turn(end.rotation, start.rotation);
    mixed := mix(start, turn_with_scale(end, half_turn), amount);
    if !leaves_signs(start.scale, mixed.scale) return mixed;
    turned_back := turn_with_scale(mixed, half_turn);
    turned_back.scale = with_zeros_of(end.scale, turned_back.scale);
    return turned_back;
}

mix :: (start: Transform, end: Transform, amount: float32) -> Transform {
    return .{
        lerp(start.translation, end.translation, amount),
        quaternion_slerp(start.rotation, end.rotation, amount),
        with_zeros_of(start.scale, lerp(start.scale, end.scale, amount))
    };
}

with_zeros_of :: (signs: Vector3, scale: Vector3) -> Vector3 {
    signed := scale;
    for * signed.component if !it.* it.* = 0 * signs.component[it_index];
    return signed;
}

turn_with_scale :: (place: Transform, half_turn: Quaternion) -> Transform {
    return .{place.translation, place.rotation * half_turn, vector3_rotate_by_quaternion(place.scale, half_turn)};
}

have_same_signs :: (a: Vector3, b: Vector3) -> bool {
    return has_minus(a.x) == has_minus(b.x) && has_minus(a.y) == has_minus(b.y) && has_minus(a.z) == has_minus(b.z);
}

has_minus :: (number: float32) -> bool {
    bits := number;
    return (cast(*s32) *bits).* < 0;
}

leaves_signs :: (from: Vector3, to: Vector3) -> bool {
    for to.component if it != 0 && has_minus(it) != has_minus(from.component[it_index]) return true;
    return false;
}

nearest_half_turn :: (from: Quaternion, to: Quaternion) -> Quaternion {
    way := Math.conjugate(from) * to;
    axis := 3;
    for way.component if abs(it) > abs(way.component[axis]) axis = it_index;
    half_turn := Quaternion.{0, 0, 0, 0};
    half_turn.component[axis] = 1;
    return half_turn;
}

take :: (rest: *[] float32, count: s64) -> [] float32 {
    taken := array_view(rest.*, 0, count);
    rest.* = array_view(rest.*, count, rest.count - count);
    return taken;
}

fill :: (target: [] $T, values: [] T) {
    memcpy(target.data, values.data, values.count * size_of(T));
}

move_vertices :: (mesh: Mesh, matrices: [] Matrix, moved: [] float32) -> finite: bool {
    overflow: float32;
    for vertex: 0..mesh.vertex_count - 1 {
        x, y, z := mesh.vertices[3 * vertex], mesh.vertices[3 * vertex + 1], mesh.vertices[3 * vertex + 2];
        sum: Vector3;
        total: float32;
        for slot: BONES_OF_A_VERTEX * vertex .. BONES_OF_A_VERTEX * vertex + BONES_OF_A_VERTEX - 1 {
            weight := mesh.bone_weights[slot];
            if !weight continue;
            m := *matrices[mesh.bone_indices[slot]];
            sum.x += weight * (m._11 * x + m._12 * y + m._13 * z + m._14);
            sum.y += weight * (m._21 * x + m._22 * y + m._23 * z + m._24);
            sum.z += weight * (m._31 * x + m._32 * y + m._33 * z + m._34);
            total += weight;
        }
        if total <= 0 sum, total = .{x, y, z}, 1;
        moved[3 * vertex], moved[3 * vertex + 1], moved[3 * vertex + 2] = sum.x / total, sum.y / total, sum.z / total;
        overflow += 0 * (sum.x + sum.y + sum.z) / total;
    }
    return overflow == 0;
}

turn_normals :: (mesh: Mesh, matrices: [] Matrix, turned: [] float32) {
    for vertex: 0..turned.count / 3 - 1 {
        x, y, z := mesh.normals[3 * vertex], mesh.normals[3 * vertex + 1], mesh.normals[3 * vertex + 2];
        sum: Vector3;
        for slot: BONES_OF_A_VERTEX * vertex .. BONES_OF_A_VERTEX * vertex + BONES_OF_A_VERTEX - 1 {
            weight := mesh.bone_weights[slot];
            if !weight continue;
            m := *matrices[mesh.bone_indices[slot]];
            sum.x += weight * (m._11 * x + m._12 * y + m._13 * z);
            sum.y += weight * (m._21 * x + m._22 * y + m._23 * z);
            sum.z += weight * (m._31 * x + m._32 * y + m._33 * z);
        }
        size := Math.sqrt(sum.x * sum.x + sum.y * sum.y + sum.z * sum.z);
        if !(size > 0) sum, size = .{x, y, z}, 1;
        turned[3 * vertex], turned[3 * vertex + 1], turned[3 * vertex + 2] = sum.x / size, sum.y / size, sum.z / size;
    }
}

#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
