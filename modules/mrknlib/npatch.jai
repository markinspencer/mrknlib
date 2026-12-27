NPatchLayout :: enum s32 {
    NINE_PATCH;
    THREE_PATCH_VERTICAL;
    THREE_PATCH_HORIZONTAL;
}

NPatchInfo :: struct {
    source: Rectangle;
    left, top, right, bottom: s32;
    layout: NPatchLayout;
}

draw_texture_npatch :: (texture: Texture2D, info: NPatchInfo, dest: Rectangle, origin: Vector2, rotation: float32,
                        tint: Color = WHITE) -> bool, string {
    error := draw_2d_scope_error("draw_texture_npatch");
    if error return false, error;
    if info.layout < .NINE_PATCH || info.layout > .THREE_PATCH_HORIZONTAL return false, "Choose one of the NPatchLayout values.";
    if info.left < 0 || info.top < 0 || info.right < 0 || info.bottom < 0 {
        return false, "The borders of an NPatchInfo cannot be negative.";
    }
    columns := stretched_axis(info.source.x, info.source.width, info.left, info.right, dest.width);
    rows := stretched_axis(info.source.y, info.source.height, info.top, info.bottom, dest.height);
    if info.layout == .THREE_PATCH_VERTICAL columns = fixed_axis(info.source.x, info.source.width);
    if info.layout == .THREE_PATCH_HORIZONTAL rows = fixed_axis(info.source.y, info.source.height);
    ok:, error = append_patches(texture, columns, rows, .{dest.x, dest.y, dest.width, dest.height, origin, rotation}, tint);
    return ok, warned_about_repeating(error);
}

#scope_file

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;

fixed_axis :: (start: float32, size: float32) -> Patch_Axis {
    return stretched_axis(start, size, 0, 0, Math.abs(size));
}

stretched_axis :: (start: float32, size: float32, before: s32, after: s32, length: float32) -> Patch_Axis {
    length := ifx length < 1 then cast(float32) 0 else length;
    first, last: float32 = xx before, xx after;
    middle_end := length - last;
    if length <= first + last {
        first = ifx first > 0 then first / (first + last) * length else 0;
        last = length - first;
        middle_end = first;
    }
    end := start + Math.abs(size);
    axis := Patch_Axis.{source = .[start, start + first, end - last, end], placed = .[0, first, middle_end, length]};
    if size < 0 for * axis.placed it.* = length - it.*;
    return axis;
}
