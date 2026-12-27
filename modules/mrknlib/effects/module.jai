begin_effect :: (parameters: [4] float32) -> bool, string {
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_effect().";
    if frame.view.active return false, "Call end_mode_3d() before begin_effect().";
    if frame.effect.active return false, "Call end_effect() before starting another effect.";
    if shader_is_active() return false, "Call end_shader_mode() before begin_effect().";
    for parameters if !Math.is_finite(it) return false, "Effect parameters must be finite.";
    frame.effect = .{active = true, parameters = parameters};
    return true, "";
}

end_effect :: () -> bool, string {
    if !frame.effect.active return false, "Call begin_effect() before end_effect().";
    frame.effect = .{};
    return true, "";
}

#scope_file

Math :: #import "Math";
mrknlib :: #import "mrknlib";

graphics :: #import "mrknlib/render_state"(mrknlib.Color, mrknlib.Texture2D, mrknlib.FrameStats);
using graphics;
