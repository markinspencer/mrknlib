#load "renderer_check.jai";

#if DRAWING_RENDERER == .D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}
