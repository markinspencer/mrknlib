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

load_model :: (file_name: string) -> Model, string {
    model, error := read_model(file_name);
    if !error return model, "";
    logging.report_error("%", error);
    return model_without_meshes(), error;
}

load_model_from_mesh :: (mesh: Mesh) -> Model, string {
    if window.handle == null || !backend.mesh_facts(mesh.id) {
        return model_without_meshes(), "Provide an uploaded mesh to load_model_from_mesh(). This one is empty or already unloaded.";
    }
    model := model_with(mesh);
    own_model(*model);
    return model, "";
}

load_model_animations :: (file_name: string) -> [] ModelAnimation, string {
    animations, error := read_animations(file_name);
    if error logging.report_error("%", error);
    return animations, error;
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

is_model_valid :: (model: Model) -> bool {
    if !model.meshes.count || window.handle == null || model_error(model) return false;
    for model.meshes if !backend.mesh_facts(it.id) return false;
    return true;
}

set_model_mesh_material :: (model: *Model, mesh_id: int, material_id: int) -> bool, string {
    if model.id && !ownership.is_live(model.id, .MODEL) return false, MODEL_UNLOADED;
    if mesh_id < 0 || mesh_id >= min(model.meshes.count, model.mesh_material.count) return false, "The model has no mesh with this number.";
    if material_id < 0 || material_id >= model.materials.count return false, "The model has no material with this number.";
    model.mesh_material[mesh_id] = material_id;
    return true, "";
}

get_model_bounding_box :: (model: Model) -> BoundingBox {
    if model.id && !ownership.is_live(model.id, .MODEL) return .{};
    for model.meshes if is_unloaded(it) return .{};
    around: BoundingBox;
    for model.meshes {
        box := get_mesh_bounding_box(it);
        around = ifx it_index == 0 then box else .{min_components(around.min, box.min), max_components(around.max, box.max)};
    }
    placed: BoundingBox;
    for 0..7 {
        corner := vector3_transform(.{
            ifx it & 1 then around.max.x else around.min.x,
            ifx it & 2 then around.max.y else around.min.y,
            ifx it & 4 then around.max.z else around.min.z
        }, model.transform);
        placed = ifx it == 0 then .{corner, corner} else .{min_components(placed.min, corner), max_components(placed.max, corner)};
    }
    return placed;
}

draw_bounding_box :: (box: BoundingBox, color: Color) -> bool, string {
    error := draw_3d_error("draw_bounding_box", color);
    if error return false, error;
    ok:, error = draw_cube_wires((box.min + box.max) * 0.5, box.max - box.min, color);
    return ok, error;
}

draw_model :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string {
    UP :: Vector3.{0, 1, 0};
    ok, error := draw_model(model, position, UP, 0, .{scale, scale, scale}, tint);
    return ok, error;
}

draw_model :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string {
    error := draw_placed_model("draw_model", model, position, rotation_axis, rotation_angle, scale, tint);
    return !error, error;
}

draw_model_wires :: (model: Model, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string {
    UP :: Vector3.{0, 1, 0};
    ok, error := draw_model_wires(model, position, UP, 0, .{scale, scale, scale}, tint);
    return ok, error;
}

draw_model_wires :: (model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color = WHITE) -> bool, string {
    #if D3D12 return false, refused_without_vulkan("draw_model_wires");
    frame.draws_edges = true;
    defer frame.draws_edges = false;
    error := draw_placed_model("draw_model_wires", model, position, rotation_axis, rotation_angle, scale, tint);
    return !error, error;
}

load_materials :: (file_name: string) -> [] Material, string {
    materials: [] Material;
    error: string;
    if window.handle == null error = "Call init_window() before load_materials().";
    else if !is_file_extension(file_name, ".mtl") error = tprint("Could not load %. load_materials() reads files that end with .mtl.", file_name);
    else materials, error = load_mtl_materials(file_name);
    if error logging.report_error("%", error);
    return materials, error;
}

#scope_module

MODEL_UNLOADED :: "This model is already unloaded.";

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

MATERIAL_MAPS :: 12;
NO_EDGES :: "This graphics card cannot draw the edges of a model.";

read_model :: (file_name: string) -> Model, error: string {
    if window.handle == null return .{}, "Call init_window() before load_model().";
    if !file_name return .{}, "Provide the file name of a model to load_model().";
    model: Model;
    error: string;
    if is_file_extension(file_name, ".gltf;.glb") model, error = load_gltf(file_name);
    else if is_file_extension(file_name, ".iqm")  model, error = load_iqm(file_name);
    else if is_file_extension(file_name, ".obj")  model, error = load_obj_model(file_name);
    else if is_file_extension(file_name, ".vox;.m3d") error = tprint("Could not load %. mrknlib cannot read .vox and .m3d files yet.", file_name);
    else error = tprint("Could not load %. load_model() reads files that end with .gltf, .glb, .iqm or .obj.", file_name);
    return model, error;
}

read_animations :: (file_name: string) -> [] ModelAnimation, error: string {
    if !file_name return .[], "Provide a file name to load_model_animations().";
    if is_file_extension(file_name, ".iqm") {
        animations, error := load_iqm_animations(file_name);
        return animations, error;
    }
    if is_file_extension(file_name, ".gltf;.glb") {
        animations, error := load_gltf_animations(file_name);
        return animations, error;
    }
    if is_file_extension(file_name, ".m3d") return .[], tprint("Could not load %. mrknlib cannot read .m3d files yet.", file_name);
    return .[], tprint("Could not load %. load_model_animations() reads files that end with .gltf, .glb or .iqm.", file_name);
}

model_with :: (mesh: Mesh) -> Model {
    push_allocator(context.default_allocator);
    model := Model.{meshes = NewArray(1, Mesh), materials = NewArray(1, Material), mesh_material = NewArray(1, s64)};
    model.meshes[0] = mesh;
    model.materials[0] = load_material_default();
    return model;
}

model_without_meshes :: () -> Model {
    model := Model.{materials = NewArray(1, Material, allocator = context.default_allocator)};
    model.materials[0] = load_material_default();
    own_model(*model);
    return model;
}

draw_placed_model :: ($call: string, model: Model, position: Vector3, rotation_axis: Vector3, rotation_angle: float32, scale: Vector3, tint: Color) -> error: string {
    error := view_error(call, tint);
    if !error error = model_error(model);
    #if !D3D12 if !error && frame.draws_edges && model.meshes.count && !backend.can_draw_edges() error = NO_EDGES;
    if error return error;
    for float32.[position.x, position.y, position.z, rotation_axis.x, rotation_axis.y, rotation_axis.z, rotation_angle, scale.x, scale.y, scale.z] {
        if !Math.is_finite(it) return "The position, rotation and scale of a model must be finite.";
    }
    turned := matrix_multiply(matrix_scale(scale.x, scale.y, scale.z), matrix_rotate(rotation_axis, rotation_angle * DEG2RAD));
    placed := matrix_multiply(turned, matrix_translate(position.x, position.y, position.z));
    transform := matrix_multiply(model.transform, placed);

    before := mark_drawings();
    for model.meshes {
        material := model.materials[model.mesh_material[it_index]];
        earlier_setups := frame.shaders.setups.count;
        ok:, error = draw_tinted(it, material, transform, tint);
        if !ok {
            drop_drawings_after(before);
            return error;
        }
        #if !D3D12 if frame.shaders.setups.count > earlier_setups set_bone_matrices_of_last_draw(material.shader, model.bone_matrices);
    }
    #if !D3D12 {
        updated: Shader;
        for model.meshes {
            shader := model.materials[model.mesh_material[it_index]].shader;
            if !shader.id || (shader.id == updated.id && shader.locs.data == updated.locs.data) continue;
            set_bone_matrices(shader, model.bone_matrices);
            updated = shader;
        }
    }
    return "";
}

model_error :: (model: Model) -> error: string {
    if model.id && !ownership.is_live(model.id, .MODEL) return MODEL_UNLOADED;
    if model.mesh_material.count < model.meshes.count return "Model.mesh_material needs one number for each mesh.";
    for 0..model.meshes.count - 1 {
        material := model.mesh_material[it];
        if material < 0 || material >= model.materials.count return "Model.mesh_material names a material that the model does not have.";
        error := material_error(model.materials[material]);
        if error return error;
    }
    return "";
}

draw_tinted :: (mesh: Mesh, material: Material, transform: Matrix, tint: Color) -> bool, error: string {
    maps: [MATERIAL_MAPS] MaterialMap;
    maps[MaterialMapIndex.DIFFUSE].color = WHITE;
    count := min(material.maps.count, MATERIAL_MAPS);
    memcpy(maps.data, material.maps.data, count * size_of(MaterialMap));
    color := *maps[MaterialMapIndex.DIFFUSE].color;
    color.* = color_tint(color.*, tint);
    tinted := material;
    tinted.maps = .{max(count, 1), maps.data};
    ok, error := draw_mesh(mesh, tinted, transform);
    return ok, error;
}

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
