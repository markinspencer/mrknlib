BlendMode :: enum s32 {
    ALPHA;
    ADDITIVE;
    MULTIPLIED;
    ADD_COLORS;
    SUBTRACT_COLORS;
    ALPHA_PREMULTIPLY;
    CUSTOM;
    CUSTOM_SEPARATE;
}

BlendFactor :: renderer_types.BlendFactor;
BlendEquation :: renderer_types.BlendEquation;

begin_blend_mode :: (mode: BlendMode) -> bool, string {
    if D3D12 return false, refused_without_vulkan("begin_blend_mode");
    if !frame_accepts_draws() return false, "Call begin_drawing() before begin_blend_mode().";
    if frame.view.active return false, "Call end_3d() before begin_blend_mode().";
    if frame.blending return false, "Call end_blend_mode() before starting another blend mode.";
    blend, error := blend_of(mode);
    if error return false, error;
    frame.blending = true;
    frame.blend = blend;
    return true, "";
}

end_blend_mode :: () -> bool, string {
    if D3D12 return false, needs_vulkan("end_blend_mode");
    if !frame.blending return false, "Call begin_blend_mode() before end_blend_mode().";
    frame.blending = false;
    frame.blend = .{};
    return true, "";
}

set_blend_factors :: (source: BlendFactor, destination: BlendFactor, equation: BlendEquation) -> bool, string {
    if D3D12 return false, refused_without_vulkan("set_blend_factors");
    rule := backend.Blend_Rule.{source, destination, equation};
    if !is_known(rule) return false, UNKNOWN_FACTOR;
    frame.custom_blend = .{chosen = true, blend = .{rule, rule}};
    return true, "";
}

set_blend_factors_separate :: (source_rgb: BlendFactor, destination_rgb: BlendFactor,
                               source_alpha: BlendFactor, destination_alpha: BlendFactor,
                               equation_rgb: BlendEquation, equation_alpha: BlendEquation) -> bool, string {
    if D3D12 return false, refused_without_vulkan("set_blend_factors_separate");
    color := backend.Blend_Rule.{source_rgb, destination_rgb, equation_rgb};
    alpha := backend.Blend_Rule.{source_alpha, destination_alpha, equation_alpha};
    if !is_known(color) || !is_known(alpha) return false, UNKNOWN_FACTOR;
    frame.separate_blend = .{chosen = true, blend = .{color, alpha}};
    return true, "";
}

#scope_file

#import "Basic";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
renderer_types :: #import "mrknlib/renderer_types";

UNKNOWN_FACTOR :: "Use the values of BlendFactor and BlendEquation.";

OVER  :: backend.Blend_Rule.{.ONE, .ONE_MINUS_SRC_ALPHA, .ADD};
SUM   :: backend.Blend_Rule.{.ONE, .ONE, .ADD};
KEEP  :: backend.Blend_Rule.{.ZERO, .ONE, .ADD};

blend_of :: (mode: BlendMode) -> backend.Blend, error: string {
    if mode == {
        case .ALPHA;             return .{}, "";
        case .ADDITIVE;          return .{color = .{.SRC_ALPHA, .ONE, .ADD}, alpha = SUM}, "";
        case .MULTIPLIED;        return .{color = .{.DST_COLOR, .ONE_MINUS_SRC_ALPHA, .ADD}, alpha = KEEP}, "";
        case .ADD_COLORS;        return .{color = SUM, alpha = SUM}, "";
        case .SUBTRACT_COLORS;   return .{color = .{.ONE, .ONE, .SUBTRACT}, alpha = KEEP}, "";
        case .ALPHA_PREMULTIPLY; return .{color = OVER, alpha = OVER}, "";
        case .CUSTOM;
            if frame.custom_blend.chosen return frame.custom_blend.blend, "";
            return .{}, "Call set_blend_factors() before begin_blend_mode(.CUSTOM).";
        case .CUSTOM_SEPARATE;
            if frame.separate_blend.chosen return frame.separate_blend.blend, "";
            return .{}, "Call set_blend_factors_separate() before begin_blend_mode(.CUSTOM_SEPARATE).";
    }
    return .{}, "Use the values of BlendMode.";
}

is_known :: (rule: backend.Blend_Rule) -> bool {
    return enum_has(rule.source) && enum_has(rule.destination) && enum_has(rule.equation);

    enum_has :: (value: $T) -> bool {
        for enum_values_as_enum(T) if it == value return true;
        return false;
    }
}
