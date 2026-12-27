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
        if !Math.is_finite(it) return false, "The source, position, size and rotation of a billboard must be finite.";
    }
    axes:, error = camera_axes(camera);
    if error return false, error;
    part := part_of_picture(texture, source, mirrored = size.x < 0, upside_down = size.y < 0);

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
    square:, error = square_with(part);
    if error return false, error;
    maps := MaterialMap.[.{texture = texture, color = tint}];
    ok:, error = draw_mesh(square, .{maps = maps}, placed);
    return ok, error;
}

#scope_file

SQUARE :: Vector3.[.{0, 0, 0}, .{1, 0, 0}, .{1, 1, 0}, .{0, 1, 0}];

Picture_Part :: struct {
    left, top, right, bottom: float32;
}

Kept_Square :: struct {
    part: Picture_Part;
    id: u64;
}

kept_squares: [64] Kept_Square;
oldest_square: s64;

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

square_with :: (part: Picture_Part) -> Mesh, error: string {
    TRIANGLES :: 2;
    for kept_squares if same_part(it.part, part) && backend.mesh_facts(it.id) return .{triangle_count = TRIANGLES, id = it.id}, "";
    corners, texcoords := SQUARE, texcoords_of(part);
    indices := u32.[0, 1, 2,  0, 2, 3];
    square := Mesh.{vertex_count = 4, triangle_count = TRIANGLES, vertices = .{12, xx corners.data}, texcoords = .{8, xx texcoords.data}, indices = indices};
    ok, error := upload_mesh(*square, dynamic = false);
    if !ok return .{}, error;
    kept := *kept_squares[oldest_square];
    release_mesh(kept.id);
    kept.* = .{part, square.id};
    oldest_square = (oldest_square + 1) % kept_squares.count;
    return .{triangle_count = TRIANGLES, id = square.id}, "";
}

texcoords_of :: (using part: Picture_Part) -> [4] [2] float32 {
    return .[.[left, bottom], .[right, bottom], .[right, top], .[left, top]];
}

same_part :: (a: Picture_Part, b: Picture_Part) -> bool {
    return a.left == b.left && a.top == b.top && a.right == b.right && a.bottom == b.bottom;
}

#import "Basic";
Math :: #import "Math";
graphics :: #import "mrknlib/render_state"(Color, Texture2D, FrameStats);
using graphics;
platform :: #import "mrknlib/platform";
using platform;
