Shader :: struct {
    id: u64;
    locs: [] s32;
}

MaterialMap :: struct {
    texture: Texture2D;
    color: Color;
    value: float32;
}

Material :: struct {
    shader: Shader;
    maps: [] MaterialMap;
    params: [4] float32;
    id: u64;
}

MaterialMapIndex :: enum s32 {
    ALBEDO;
    METALNESS;
    NORMAL;
    ROUGHNESS;
    OCCLUSION;
    EMISSION;
    HEIGHT;
    CUBEMAP;
    IRRADIANCE;
    PREFILTER;
    BRDF;

    DIFFUSE  :: ALBEDO;
    SPECULAR :: METALNESS;
}

load_material_default :: () -> Material {
    MAPS_OF_A_MATERIAL :: 12;
    material: Material;
    material.maps = NewArray(MAPS_OF_A_MATERIAL, MaterialMap, allocator = context.default_allocator);
    for * material.maps it.color = BLANK;
    material.maps[MaterialMapIndex.DIFFUSE].color = WHITE;
    material.maps[MaterialMapIndex.SPECULAR].color = WHITE;
    adopt_material(*material);
    return material;
}

is_material_valid :: (material: Material) -> bool {
    return material.maps.count > 0 && !material_error(material);
}

unload_material :: (material: Material) -> bool, string {
    if !ownership.is_live(material.id, .MATERIAL) {
        return false, "Provide a material that the library made to unload_material(). This one is hand-made or already unloaded.";
    }
    if window.handle != null {
        for material.maps if it.texture.id && it.texture.id == frame.output_id {
            return false, "Call end_texture_mode() before unloading a material that shows the active render texture.";
        }
        for material.maps if it.texture.id unload_texture(it.texture);
        #if !D3D12 if is_shader_valid(material.shader) unload_shader(material.shader);
    }
    ownership.release(material.id, .MATERIAL);
    return true, "";
}

set_material_texture :: (material: *Material, map_type: MaterialMapIndex, texture: Texture2D) -> bool, string {
    if material.id && !ownership.is_live(material.id, .MATERIAL) return false, MATERIAL_UNLOADED;
    if map_type < 0 || cast(s64) map_type >= material.maps.count return false, "This material has no such map. load_material_default() makes all of them.";
    if texture.id && !is_texture_valid(texture) return false, "Load the texture before set_material_texture(). This one is empty or already unloaded.";
    material.maps[map_type].texture = texture;
    return true, "";
}

#scope_module

material_error :: (material: Material) -> string {
    if material.id && !ownership.is_live(material.id, .MATERIAL) return MATERIAL_UNLOADED;
    if !material.shader.id return "";
    #if D3D12 return needs_vulkan("draw_mesh", " with a shader in the material");
    return ifx is_shader_valid(material.shader) then "" else "The shader of this material is already unloaded.";
}

adopt_material :: (material: *Material) -> error: string {
    if material.id return "This material already has an id.";
    material.id = renderer_types.take_ids();
    ownership.own(material.id, .MATERIAL);
    ownership.keep(material.id, material.maps.data);
    return "";
}

#scope_file

MATERIAL_UNLOADED :: "This material is already unloaded.";

ownership :: #import "mrknlib/ownership";
renderer_types :: #import "mrknlib/renderer_types";
#import "Basic";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
