BACKGROUND :: Color.{17, 24, 39, 255};
HIDDEN :: MAGENTA;
FAR_AWAY :: 500;

Picture :: struct {
    width, height: s64;
    pixels: [..] Color;
}

expected: Picture;
output: string;
round: string;

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

refuse :: (reason: string, action: Code) #expand {
    ok, error := #insert action;
    check(!ok && error == reason, tprint("expected the error '%', got % '%'", reason, ok, error));
}

new_target :: (width: s32, height: s32) -> RenderTexture2D {
    target, error := load_render_texture(width, height);
    check(!error, error);
    return target;
}

start_picture :: (picture: *Picture, width: s64, height: s64, color: Color) {
    picture.width, picture.height = width, height;
    array_resize(*picture.pixels, width * height, initialize = false);
    for * picture.pixels it.* = color;
}

paint :: (picture: *Picture, x: s64, y: s64, width: s64, height: s64, color: Color) {
    for row: max(y, 0)..min(y + height, picture.height) - 1 for column: max(x, 0)..min(x + width, picture.width) - 1 {
        picture.pixels[row * picture.width + column] = color;
    }
}

copy_picture :: (picture: *Picture, source: Picture, x: s64, y: s64) {
    for source.pixels paint(picture, x + it_index % source.width, y + it_index / source.width, 1, 1, it);
}

expected_rgb :: (x: s64, y: s64) -> [3] u8 {
    color := expected.pixels[y * expected.width + x];
    return .[color.r, color.g, color.b];
}

start_frame :: () {
    accept(#code begin_drawing());
    accept(#code clear_background(BACKGROUND));
    start_picture(*expected, get_screen_width(), get_screen_height(), BACKGROUND);
}

show :: (name: string) {
    accept(#code end_drawing());
    width, height := get_screen_width(), get_screen_height();
    check(capture.check_image(TITLE, tprint("%/%-%.bmp", output, round, name), width, height, expected_rgb), name);
}

pixel_camera :: (width: float32, height: float32) -> Camera3D {
    middle := Vector3.{width / 2, -height / 2, 0};
    return .{position = .{middle.x, middle.y, FAR_AWAY}, target = middle, fovy = height, projection = .ORTHOGRAPHIC};
}

window_camera :: () -> Camera3D {
    return pixel_camera(xx get_screen_width(), xx get_screen_height());
}

at :: (x: float32, y: float32, distance: float32) -> Vector3 {
    return .{x, -y, FAR_AWAY - distance};
}

box :: (x: float32, y: float32, width: float32, height: float32, distance: float32) -> Matrix {
    corner := at(x, y + height, distance);
    return matrix_multiply(matrix_scale(width, height, 1), matrix_translate(corner.x, corner.y, corner.z));
}

draw_box :: (x: float32, y: float32, width: float32, height: float32, distance: float32, color: Color) {
    top_left, bottom_left := at(x, y, distance), at(x, y + height, distance);
    top_right, bottom_right := at(x + width, y, distance), at(x + width, y + height, distance);
    accept(#code draw_triangle_3d(top_left, bottom_left, bottom_right, color));
    accept(#code draw_triangle_3d(top_left, bottom_right, top_right, color));
}

begin_view :: () {
    accept(#code begin_mode_3d(window_camera()));
}

end_view :: () {
    accept(#code end_mode_3d());
}

begin_target :: (target: RenderTexture2D, color: Color) {
    accept(#code begin_texture_mode(target));
    accept(#code clear_background(color));
}

begin_target_view :: (target: RenderTexture2D) {
    accept(#code begin_mode_3d(pixel_camera(xx target.texture.width, xx target.texture.height)));
}

#scope_file

capture :: #import,dir "capture";
#import "Basic";
#import "mrknlib";
