RendererBackend :: enum {
    VULKAN;
    D3D12;
}

TextureFilter :: enum u8 {
    POINT;
    BILINEAR;
    TRILINEAR;
    ANISOTROPIC_4X;
    ANISOTROPIC_8X;
    ANISOTROPIC_16X;
}

TextureWrap :: enum u8 {
    REPEAT;
    CLAMP;
    MIRROR_REPEAT;
    MIRROR_CLAMP;
}

BlendFactor :: enum s32 {
    ZERO                     :: 0;
    ONE                      :: 1;
    SRC_COLOR                :: 0x0300;
    ONE_MINUS_SRC_COLOR;
    SRC_ALPHA;
    ONE_MINUS_SRC_ALPHA;
    DST_ALPHA;
    ONE_MINUS_DST_ALPHA;
    DST_COLOR;
    ONE_MINUS_DST_COLOR;
    SRC_ALPHA_SATURATE;
    CONSTANT_COLOR           :: 0x8001;
    ONE_MINUS_CONSTANT_COLOR;
    CONSTANT_ALPHA;
    ONE_MINUS_CONSTANT_ALPHA;
}

BlendEquation :: enum s32 {
    ADD              :: 0x8006;
    MIN;
    MAX;
    SUBTRACT         :: 0x800A;
    REVERSE_SUBTRACT;
}

MeshBuffer :: enum s32 {
    POSITION;
    TEXCOORD;
    NORMAL;
    COLOR;
    TANGENT;
    TEXCOORD2;
    INDICES;
    BONEINDICES;
    BONEWEIGHTS;
}

MESH_BUFFERS :: 9;

SwapchainFormat :: enum {
    NONE;
    RGBA8_UNORM;
    BGRA8_UNORM;
}

RendererInfo :: struct {
    backend: RendererBackend;
    active: bool;
    format: SwapchainFormat;
    device_name: string;
    width, height: u32;
}

take_ids :: (count: u64 = 1) -> first: u64 {
    first := last_id + 1;
    last_id += count;
    return first;
}

lose_textures :: () {
    last_lost_id = last_id;
}

is_lost :: (texture_id: u64) -> bool {
    return texture_id <= last_lost_id;
}

depth_id :: (render_target_id: u64) -> u64 {
    return render_target_id + 1;
}

renderer_description :: (info: RendererInfo) -> string {
    name := ifx info.backend == .VULKAN then "Vulkan" else "Direct3D 12";
    if !info.active return tprint("% (no active swapchain)", name);
    return tprint("% % % %x%", name, info.device_name, info.format, info.width, info.height);
}

#scope_file

last_id, last_lost_id: u64;

#import "Basic";
