Renderer_Backend :: enum {
    VULKAN;
    D3D12;
}

Texture_Filter :: enum u8 {
    NEAREST;
    LINEAR;
    TRILINEAR;
}

Swapchain_Format :: enum {
    NONE;
    RGBA8_UNORM;
    BGRA8_UNORM;
}

Renderer_Info :: struct {
    backend: Renderer_Backend;
    active: bool;
    format: Swapchain_Format;
    device_name: string;
    width, height: u32;
}

renderer_description :: (info: Renderer_Info) -> string {
    name := ifx info.backend == .VULKAN then "Vulkan" else "Direct3D 12";
    if !info.active return tprint("% (no active swapchain)", name);
    return tprint("% % % %x%", name, info.device_name, info.format, info.width, info.height);
}

#scope_file

#import "Basic";
