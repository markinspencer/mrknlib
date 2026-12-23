Sprite_Source :: struct {
    x, y, width, height: s32;
}

draw_rectangle :: (x: float32, y: float32, width: float32, height: float32, color: Color) -> bool, string {
    if frame.active frame.rectangle_calls += 1;
    error := draw_2d_scope_error("draw_rectangle");
    if error return false, error;
    if width <= 0 || height <= 0 return true, "";
    if !Math.is_finite(x) || !Math.is_finite(y) || !Math.is_finite(width) || !Math.is_finite(height) return true, "";

    left := max(x, 0.0);
    top := max(y, 0.0);
    right := min(x + width, frame.width);
    bottom := min(y + height, frame.height);
    if right <= left || bottom <= top return true, "";

    append_box(left, top, right, bottom, .{color = color_bytes(color)});
    return true, "";
}

draw_line :: (start: Vec2, end: Vec2, thickness: float32, color: Color) -> bool, string {
    error := draw_2d_scope_error("draw_line");
    if error return false, error;
    if thickness <= 0 || !Math.is_finite(thickness) return true, "";
    if !finite_point(start) || !finite_point(end) return true, "";

    dx := cast(float64) end.x - start.x;
    dy := cast(float64) end.y - start.y;
    length := Math.sqrt(dx * dx + dy * dy);
    if length == 0 return true, "";
    x := dx / length;
    y := dy / length;
    half := cast(float64) thickness * 0.5;
    reach_x := Math.abs(y) * half;
    reach_y := Math.abs(x) * half;
    if max(start.x, end.x) <= -reach_x || min(start.x, end.x) >= frame.width + reach_x return true, "";
    if max(start.y, end.y) <= -reach_y || min(start.y, end.y) >= frame.height + reach_y return true, "";

    offset := (cast(float64) start.y * end.x - cast(float64) start.x * end.y) / length;
    first, last := clip_line_axis(x, y, x * start.x + y * start.y, x * end.x + y * end.y);
    near, far := clip_line_axis(-y, x, offset - half, offset + half);
    if first >= last || near >= far return true, "";

    rgba := color_bytes(color);
    append_quad(0, .[
        line_vertex(x, y, first, near, rgba),
        line_vertex(x, y, last, near, rgba),
        line_vertex(x, y, last, far, rgba),
        line_vertex(x, y, first, far, rgba)
    ]);
    return true, "";
}

draw_circle :: (center: Vec2, radius: float32, color: Color) -> bool, string {
    return draw_round_shape("draw_circle", center, radius, radius, color);
}

draw_circle_outline :: (center: Vec2, radius: float32, thickness: float32, color: Color) -> bool, string {
    return draw_round_shape("draw_circle_outline", center, radius, thickness, color);
}

draw_sprite :: (texture: Texture, position: Vec2, source: Sprite_Source = .{}, origin: Vec2 = .{},
                scale: Vec2 = .{1, 1}, rotation: float32 = 0, tint: Color = .{255, 255, 255, 255}) -> bool, string {
    error := draw_2d_scope_error("draw_sprite");
    if error return false, error;
    if frame.output_id && texture.id == frame.output_id {
        return false, "Cannot sample the active render target. Call end_target() first.";
    }
    if !finite_point(position) || !finite_point(origin) || !finite_point(scale) || !Math.is_finite(rotation) {
        return false, "Sprite position, origin, scale and rotation must be finite.";
    }
    if scale.x <= 0 || scale.y <= 0 return false, "Both sprite scale factors must be positive.";

    width, height, ready := backend.texture_size(texture.id);
    if width == 0 return false, "Sprite texture is invalid or no longer live. Load or create a live texture before drawing.";
    if !ready return false, "Uninitialized render target. Call begin_target() and end_target() first.";
    region := source;
    if source.x == 0 && source.y == 0 && source.width == 0 && source.height == 0 {
        region = .{0, 0, width, height};
    }
    if region.x < 0 || region.y < 0 || region.width <= 0 || region.height <= 0 ||
       region.x > width - region.width || region.y > height - region.height {
        return false, "The sprite source region must have positive size and fit inside the texture.";
    }

    transform := sprite_transform(position, scale, rotation);
    left := cast(float32) region.x;
    top := cast(float32) region.y;
    right := cast(float32) (region.x + region.width);
    bottom := cast(float32) (region.y + region.height);
    corners: [4] backend.Vertex = .[
        .{texel = .[left, top]}, .{texel = .[right, top]},
        .{texel = .[right, bottom]}, .{texel = .[left, bottom]}
    ];
    minimum := Vec2.{frame.width, frame.height};
    maximum := Vec2.{};
    for *corner: corners {
        local := Vec2.{corner.texel[0] - left - origin.x, corner.texel[1] - top - origin.y};
        point := transform_point(transform, local);
        if !finite_point(point) return false, "Transformed sprite coordinates must be finite.";
        minimum.x = min(minimum.x, point.x);
        minimum.y = min(minimum.y, point.y);
        maximum.x = max(maximum.x, point.x);
        maximum.y = max(maximum.y, point.y);
        corner.position = .[point.x / frame.width * 2 - 1, point.y / frame.height * 2 - 1];
        if !Math.is_finite(corner.position[0]) || !Math.is_finite(corner.position[1]) {
            return false, "Transformed sprite coordinates must be finite.";
        }
        corner.color = color_bytes(tint);
        corner.bounds = .[left, top, right - 1, bottom - 1];
    }
    if maximum.x <= 0 || maximum.y <= 0 || minimum.x >= frame.width || minimum.y >= frame.height return true, "";
    backend.queue_texture(texture.id);
    append_quad(texture.id, corners);
    return true, "";
}

#scope_file

#import "Basic";

Math :: #import "Math";

graphics :: #import "mrknlib/render_state"(Color, Vec2, Vec3, Frame_Stats);
using graphics;

draw_round_shape :: (operation: string, center: Vec2, radius: float32, thickness: float32,
                     color: Color) -> bool, string {
    error := draw_2d_scope_error(operation);
    if error return false, error;
    if radius <= 0 || thickness <= 0 return true, "";
    if !finite_point(center) || !Math.is_finite(radius) || !Math.is_finite(thickness) return true, "";

    left := max(center.x - radius, 0.0);
    top := max(center.y - radius, 0.0);
    right := min(center.x + radius, frame.width);
    bottom := min(center.y + radius, frame.height);
    if right <= 0 || bottom <= 0 || left >= frame.width || top >= frame.height return true, "";

    circle := backend.Vertex.{
        color = color_bytes(color),
        texel = .[frame.width, frame.height],
        bounds = .[center.x, center.y, radius, max(radius - thickness, 0.0)]
    };
    append_box(left - 0.5, top - 0.5, right + 0.5, bottom + 0.5, circle);
    return true, "";
}

clip_line_axis :: (x: float64, y: float64, low: float64, high: float64) -> float64, float64 {
    width := x * frame.width;
    height := y * frame.height;
    first := min(width, 0.0) + min(height, 0.0);
    last := max(width, 0.0) + max(height, 0.0);
    return max(low, first), min(high, last);
}

line_vertex :: (x: float64, y: float64, along: float64, across: float64, color: [4] u8) -> backend.Vertex {
    px := cast(float32) ((x * along - y * across) * 2 / frame.width - 1);
    py := cast(float32) ((y * along + x * across) * 2 / frame.height - 1);
    return .{position = .[px, py], color = color};
}

sprite_transform :: (position: Vec2, scale: Vec2, radians: float32) -> Transform2 {
    transform := compose(rotation(radians), scaling(scale));
    transform.offset = position;
    return transform;
}
