draw_billboard :: (camera: Camera3D, texture: Texture2D, position: Vector3, scale: float32, tint: Color = WHITE) -> bool, string {
    source := Rectangle.{0, 0, xx texture.width, xx texture.height};
    proportions := ifx texture.height then source.width / source.height else 1.0;
    ok, error := draw_billboard(camera, texture, source, position, .{scale * proportions, scale}, tint);
    return ok, error;
}

draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, size: Vector2, tint: Color = WHITE) -> bool, string {
    UP :: Vector3.{0, 1, 0};
    ok, error := draw_billboard(camera, texture, source, position, UP, size, size * 0.5, 0, tint);
    return ok, error;
}

draw_billboard :: (camera: Camera3D, texture: Texture2D, source: Rectangle, position: Vector3, up: Vector3, size: Vector2, origin: Vector2, rotation: float32, tint: Color = WHITE) -> bool, string {
    error := draw_3d_error("draw_billboard", tint);
    if !error error = picture_error(texture);
    if error return false, error;
    for float32.[source.x, source.y, source.width, source.height, position.x, position.y, position.z, up.x, up.y, up.z, size.x, size.y, origin.x, origin.y, rotation] {
        if !Math.is_finite(it) return false, NOT_FINITE;
    }
    axes:, error = camera_axes(camera);
    if error return false, error;
    part := part_of_picture(texture, source, mirrored = size.x < 0, upside_down = size.y < 0);
    for float32.[part.left, part.top, part.right, part.bottom] if !Math.is_finite(it) return false, NOT_FINITE;

    right := Vector3.{xx axes.right.x, xx axes.right.y, xx axes.right.z};
    upright := ifx length(up) > 0 then normalize(up) else up;
    across, along := right * Math.abs(size.x), up * Math.abs(size.y);
    corner := right * (ifx size.x < 0 then origin.x else -origin.x) + upright * (ifx size.y < 0 then origin.y else -origin.y);
    flat := Matrix.{
        across.x, along.x, 0, corner.x,
        across.y, along.y, 0, corner.y,
        across.z, along.z, 0, corner.z,
        0, 0, 0, 1
    };
    turned := matrix_multiply(flat, matrix_rotate(cross(right, up), rotation * DEG2RAD));
    placed := matrix_multiply(turned, matrix_translate(position.x, position.y, position.z));
    if shader_is_active() {
        corners: [4] Vector3;
        for SQUARE corners[it_index] = vector3_transform(it, placed);
        error = append_shaded_picture_3d(texture, corners, texcoords_of(part), tint);
        return !error, error;
    }
    error = prepare_square();
    if !error error = append_picture_3d(square, texture, SQUARE, texcoords_of(part), tint, placed, "draw_billboard");
    return !error, error;
}

#scope_file

NOT_FINITE :: "The source, position, size and rotation of a billboard must be finite.";

SQUARE :: Vector3.[.{0, 0, 0}, .{1, 0, 0}, .{1, 1, 0}, .{0, 1, 0}];

Picture_Part :: struct {
    left, top, right, bottom: float32;
}

square: Mesh;

picture_error :: (texture: Texture2D) -> string {
    if !is_texture_valid(texture) return "Provide a live texture. This one is empty or already unloaded.";
    #if D3D12 if !backend.is_opaque_texture(texture.id) return refused_without_vulkan("draw_billboard", " with a transparent picture");
    return "";
}

part_of_picture :: (texture: Texture2D, source: Rectangle, mirrored: bool, upside_down: bool) -> Picture_Part {
    repeats := backend.texture_sampling(texture.id).wrap == .REPEAT;
    left, right := places_in(source.x, source.width, xx texture.width, repeats);
    top, bottom := places_in(source.y, source.height, xx texture.height, repeats);
    if mirrored swap(*left, *right);
    if upside_down swap(*top, *bottom);
    return .{left, top, right, bottom};
}

places_in :: (start: float32, length: float32, size: float32, repeats: bool) -> float32, float32 {
    first, last := start / size, (start + length) / size;
    if !repeats return first, last;
    whole := Math.floor(min(first, last));
    return first - whole, last - whole;
}

prepare_square :: () -> error: string {
    if backend.mesh_facts(square.id) return "";
    corners := SQUARE;
    square = .{vertex_count = 4, triangle_count = 2, vertices = .{12, xx corners.data}, indices = u32.[0, 1, 2,  0, 2, 3]};
    _, error := upload_mesh(*square, dynamic = false);
    square.vertices, square.indices = .[], .[];
    return error;
}

texcoords_of :: (using part: Picture_Part) -> [4] [2] float32 {
    return .[.[left, bottom], .[right, bottom], .[right, top], .[left, top]];
}

#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
