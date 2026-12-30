#scope_module

draw_2d_scope_error :: ($operation: string) -> string {
    NO_FRAME :: #run tprint("Call begin_drawing() before %().", operation);
    IN_3D    :: #run tprint("Call end_mode_3d() before %().", operation);
    if !frame_accepts_draws() return NO_FRAME;
    if frame.view.active return IN_3D;
    return ifx frame.modes then mode_error() else "";
}

#scope_file

FOR_TURNED_EYES :: "2D drawings need eyes that look straight ahead, as from load_vr_stereo_config(). Draw them into a render texture and show it with draw_billboard().";

mode_error :: no_inline () -> string {
    if shader_is_active() return active_shader_error();
    return ifx frame.modes & .TURNED_EYES then FOR_TURNED_EYES else "";
}

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
#import "Basic";
