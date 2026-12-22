#load "renderer_check.jai";

#if DRAWING_RENDERER == "Direct3D 12" {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}
