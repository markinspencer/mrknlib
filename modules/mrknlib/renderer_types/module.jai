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

renderer_description :: (info: RendererInfo) -> string {
    name := ifx info.backend == .VULKAN then "Vulkan" else "Direct3D 12";
    if !info.active return tprint("% (no active swapchain)", name);
    return tprint("% % % %x%", name, info.device_name, info.format, info.width, info.height);
}

#scope_file

#import "Basic";
