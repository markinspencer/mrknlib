Transform :: struct {
    translation: Vector3;
    rotation: Quaternion;
    scale: Vector3 = .{1, 1, 1};
}

BoneInfo :: struct {
    name: string;
    parent: s64;
}

ModelAnimPose :: [] Transform;

ModelSkeleton :: struct {
    bones: [] BoneInfo;
    bind_pose: ModelAnimPose;
}

Model :: struct {
    transform: Matrix = Math.Matrix4_Identity;
    meshes: [] Mesh;
    materials: [] Material;
    mesh_material: [] s64;
    skeleton: ModelSkeleton;
    current_pose: ModelAnimPose;
    bone_matrices: [] Matrix;
    id: u64;
}

load_model_from_mesh :: (mesh: Mesh) -> Model, string {
    model: Model;
    push_allocator(context.default_allocator);
    model.materials = NewArray(1, Material);
    model.materials[0] = load_material_default();
    uploaded := window.handle != null && backend.mesh_facts(mesh.id) != null;
    if uploaded {
        model.meshes = NewArray(1, Mesh);
        model.meshes[0] = mesh;
        model.mesh_material = NewArray(1, s64);
    }
    own_model(*model);
    return model, ifx uploaded then "" else "Provide an uploaded mesh to load_model_from_mesh(). This one is empty or already unloaded.";
}

unload_model :: (model: Model) -> bool, string {
    if !ownership.is_live(model.id, .MODEL) return false, "Provide a loaded model to unload_model(). This one was never loaded or is already unloaded.";
    for ownership.parts_of(model.id) {
        if ownership.release(it, .MATERIAL) continue;
        if window.handle != null release_mesh(it);
    }
    ownership.release(model.id, .MODEL);
    return true, "";
}

#scope_module

adopt_model :: (model: *Model) -> error: string {
    if model.id return "This model already has an id.";
    error: string;
    for * model.meshes {
        if error free_arrays(it);
        else if !it.id error = adopt_mesh(it);
    }
    for * model.materials if !it.id adopt_material(it);
    own_model(model);
    if !error return "";
    unload_model(model);
    model.* = .{};
    return error;
}

#scope_file

own_model :: (model: *Model) {
    model.id = renderer_types.take_ids();
    ownership.own(model.id, .MODEL);
    for model.meshes if it.id ownership.keep_part(model.id, it.id);
    for model.materials ownership.keep_part(model.id, it.id);
    for model.skeleton.bones ownership.keep(model.id, it.name.data);
    lists := (*void).[model.meshes.data, model.materials.data, model.mesh_material.data, model.skeleton.bones.data,
                       model.skeleton.bind_pose.data, model.current_pose.data, model.bone_matrices.data];
    for lists ownership.keep(model.id, it);
}

ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
