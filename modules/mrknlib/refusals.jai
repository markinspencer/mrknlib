#scope_module

draw_2d_scope_error :: ($operation: string) -> string {
    NO_FRAME :: #run tprint("Call begin_drawing() before %().", operation);
    IN_3D    :: #run tprint("Call end_mode_3d() before %().", operation);
    if !frame_accepts_draws() return NO_FRAME;
    if frame.view.active return IN_3D;
    if frame.uncleared return warned_once(UNCLEARED);
    return shader_error();
}

refused_without_vulkan :: ($operation: string, $circumstance := "") -> string {
    return warned_once(needs_vulkan(operation, circumstance));
}

warned_about_texture :: (error: string) -> string {
    return ifx error == CANNOT_REPEAT || error == DEPTH_NEEDS_VULKAN then warned_once(error) else error;
}

#if D3D12 {
    warn_about_filtered_pictures :: () {
        warned_once("On Direct3D 12 set_texture_filter() changes meshes only. Pictures keep .POINT.");
    }
}

#scope_file

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
#import "Basic";

UNCLEARED :: "Call clear_background() after begin_texture_mode(). Keeping the earlier contents needs the Vulkan renderer.";

warned_once :: (error: string) -> string {
    if !is_window_ready() return error;
    for frame.given_warnings if it == error return error;
    if !frame.given_warnings.data frame.given_warnings.allocator = context.default_allocator;
    array_add(*frame.given_warnings, error);
    trace_log(.WARNING, "%", error);
    return error;
}
