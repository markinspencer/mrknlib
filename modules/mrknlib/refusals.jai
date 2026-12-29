#scope_module

draw_2d_scope_error :: ($operation: string) -> string {
    NO_FRAME :: #run tprint("Call begin_drawing() before %().", operation);
    IN_3D    :: #run tprint("Call end_mode_3d() before %().", operation);
    if !frame_accepts_draws() return NO_FRAME;
    if frame.view.active return IN_3D;
    if frame.eyes.turned && !shader_is_active() return FOR_TURNED_EYES;
    return shader_error();
}

#scope_file

FOR_TURNED_EYES :: "2D drawings need eyes that look straight ahead, as from load_vr_stereo_config(). Draw them into a render texture and show it with draw_billboard().";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
#import "Basic";
