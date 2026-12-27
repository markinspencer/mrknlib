#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
effects :: #import "mrknlib/effects";
#load "renderer_check.jai";

TITLE :: "mrknlib 3D views";
WIDTH :: 400;
HEIGHT :: 200;
VULKAN :: #run DRAWING_RENDERER != .D3D12;
BACKGROUND :: Color.{17, 24, 39, 255};
HIDDEN :: MAGENTA;
SHEER_RED :: Color.{255, 0, 0, 128};
SHEER_GREEN :: Color.{0, 255, 0, 128};
FAR_AWAY :: 500;
ROOT_HALF :: 0.70710678118;
ROOT_THIRD :: 0.57735026919;
ROOT_TWO_THIRDS :: 0.81649658093;
NOT_FINITE :: float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY];
QUAD_INDICES :: u32.[0, 1, 2, 0, 2, 3];

Picture :: struct {
    width, height: s64;
    pixels: [..] Color;
}

expected: Picture;
quad: Mesh;
lit_quad: Lit_Mesh;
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

new_quad :: () -> Mesh {
    mesh, error := create_mesh(QUAD_CORNERS, QUAD_INDICES);
    check(!error, error);
    return mesh;
}

new_lit_quad :: () -> Lit_Mesh {
    corners: [4] Lit_Mesh_Vertex;
    for QUAD_CORNERS corners[it_index] = .{it.position, it.uv, .{0, 0, 1}};
    mesh, error := create_lit_mesh(corners, QUAD_INDICES);
    check(!error, error);
    return mesh;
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

draw_box :: (x: float32, y: float32, width: float32, height: float32, distance: float32, color: Color) {
    top_left, bottom_left := at(x, y, distance), at(x, y + height, distance);
    top_right, bottom_right := at(x + width, y, distance), at(x + width, y + height, distance);
    accept(#code draw_triangle_3d(top_left, bottom_left, bottom_right, color));
    accept(#code draw_triangle_3d(top_left, bottom_right, top_right, color));
}

box_transform :: (x: float32, y: float32, width: float32, height: float32, distance: float32) -> Transform3 {
    return .{x_axis = .{width, 0, 0}, y_axis = .{0, height, 0}, offset = at(x, y + height, distance)};
}

begin_view :: () {
    accept(#code begin_mode_3d(window_camera()));
}

end_view :: () {
    accept(#code end_mode_3d());
}

check_shared_depth :: () {
    start_frame();
    begin_view();
    draw_box(20, 20, 60, 60, 100, BLUE);
    end_view();
    accept(#code draw_rectangle(10, 40, 40, 20, GRAY));
    begin_view();
    draw_box(50, 50, 60, 60, 200, RED);
    draw_box(5, 45, 90, 5, 99, GOLD);
    draw_box(20, 40, 60, 5, 101, HIDDEN);
    end_view();
    paint(*expected, 50, 50, 60, 60, RED);
    paint(*expected, 20, 20, 60, 60, BLUE);
    paint(*expected, 10, 40, 40, 20, GRAY);
    paint(*expected, 5, 45, 90, 5, GOLD);

    begin_view();
    draw_box(120, 20, 40, 40, 100, HIDDEN);
    draw_box(120, 20, 20, 40, 100, ORANGE);
    draw_box(140, 20, 20, 40, 100, GREEN);
    paint(*expected, 120, 20, 20, 40, ORANGE);
    paint(*expected, 140, 20, 20, 40, GREEN);

    accept(#code draw_mesh(quad, transform = box_transform(180, 20, 40, 40, 100), tint = HIDDEN));
    accept(#code draw_mesh(quad, transform = box_transform(180, 20, 40, 40, 100), tint = LIME));
    accept(#code draw_mesh_instances(quad, Mesh_Instance.[.{box_transform(240, 20, 40, 40, 100), HIDDEN}, .{box_transform(240, 20, 40, 40, 100), VIOLET}]));
    accept(#code draw_mesh(quad, transform = box_transform(190, 30, 20, 20, 101), tint = HIDDEN));
    paint(*expected, 180, 20, 40, 40, LIME);
    paint(*expected, 240, 20, 40, 40, VIOLET);
    end_view();

    begin_view();
    accept(#code draw_triangle_3d(at(120, 80, 50), at(160, 80, 50), at(160, 120, 50), HIDDEN));
    accept(#code draw_triangle_3d(at(120, 80, 50), at(140, 100, 50), at(160, 120, 50), HIDDEN));
    accept(#code draw_triangle_3d(at(120, 80, 50), at(120, 80, 50), at(120, 80, 50), HIDDEN));
    end_view();
    show("shared-depth");
}

draw_slope :: (left: float32, right: float32, near: float32, far: float32, color: Color) {
    top_left, bottom_left := at(left, 115, near), at(left, 145, near);
    top_right, bottom_right := at(right, 115, far), at(right, 145, far);
    accept(#code draw_triangle_3d(top_left, bottom_left, bottom_right, color));
    accept(#code draw_triangle_3d(top_left, bottom_right, top_right, color));
}

draw_lines_beside_slopes :: () {
    IN_FRONT :: 0.1;
    draw_slope(20.75, 60.75, 1 + IN_FRONT, 41 + IN_FRONT, BLUE);
    accept(#code draw_line_3d(at(20.75, 120.5, 1), at(60.75, 120.5, 41), GOLD));
    accept(#code draw_line_3d(at(60.75, 130.5, 41), at(20.75, 130.5, 1), GOLD));
    accept(#code draw_line_3d(at(25.75, 140.5, 6.2), at(55.75, 140.5, 36.2), HIDDEN));
    paint(*expected, 21, 115, 40, 30, BLUE);
    paint(*expected, 20, 120, 40, 1, GOLD);
    paint(*expected, 21, 130, 40, 1, GOLD);

    draw_slope(100.25, 140.25, 61 + IN_FRONT, 101 + IN_FRONT, GREEN);
    accept(#code draw_line_3d(at(100.25, 120.5, 61), at(140.25, 120.5, 101), PINK));
    accept(#code draw_line_3d(at(140.25, 130.5, 101), at(100.25, 130.5, 61), PINK));
    paint(*expected, 100, 115, 40, 30, GREEN);
    paint(*expected, 100, 120, 40, 1, PINK);
    paint(*expected, 101, 130, 40, 1, PINK);

    draw_slope(180.25, 220.25, 50 + IN_FRONT, 90 + IN_FRONT, MAROON);
    accept(#code draw_line_3d(at(180.25, 120.5, 50), at(220.25, 120.5, 90), WHITE));
    accept(#code draw_line_3d(at(220.25, 130.5, 90), at(180.25, 130.5, 50), WHITE));
    paint(*expected, 180, 115, 40, 30, MAROON);
    paint(*expected, 180, 120, 40, 1, WHITE);
    paint(*expected, 181, 130, 40, 1, WHITE);
}

check_edges_of_depth :: () {
    accept(#code set_clip_planes(1, 101));
    start_frame();
    begin_view();
    draw_box(20, 20, 20, 20, 101, SKYBLUE);
    draw_box(60, 20, 20, 20, 101.001, HIDDEN);
    draw_box(100, 20, 20, 20, 1, PINK);
    draw_box(140, 20, 20, 20, 0.999, HIDDEN);
    accept(#code draw_line_3d(at(20, 60.5, 101), at(40, 60.5, 101), GOLD));
    accept(#code draw_line_3d(at(60, 60.5, 101.001), at(80, 60.5, 101.001), HIDDEN));
    accept(#code draw_line_3d(at(100, 60.5, 1), at(120, 60.5, 1), LIME));
    accept(#code draw_line_3d(at(140, 60.5, 0.999), at(160, 60.5, 0.999), HIDDEN));
    accept(#code draw_line_3d(at(200, 60.5, 51), at(300, 60.5, 151), ORANGE));
    accept(#code draw_line_3d(at(300, 60.5, -99), at(400, 60.5, 101), VIOLET));
    accept(#code draw_line_3d(at(20.75, 100.5, 1), at(60.75, 100.5, 41), GOLD));
    accept(#code draw_line_3d(at(140.25, 100.5, 101), at(100.25, 100.5, 61), LIME));
    accept(#code draw_line_3d(at(220.25, 100.5, 121), at(180.25, 100.5, 81), SKYBLUE));
    accept(#code draw_line_3d(at(250.4375, 100.6875, 90), at(250.5, 100.8125, 1), HIDDEN));
    draw_lines_beside_slopes();
    end_view();
    paint(*expected, 20, 20, 20, 20, SKYBLUE);
    paint(*expected, 100, 20, 20, 20, PINK);
    paint(*expected, 20, 60, 20, 1, GOLD);
    paint(*expected, 100, 60, 20, 1, LIME);
    paint(*expected, 200, 60, 50, 1, ORANGE);
    paint(*expected, 350, 60, 50, 1, VIOLET);
    paint(*expected, 20, 100, 40, 1, GOLD);
    paint(*expected, 101, 100, 40, 1, LIME);
    paint(*expected, 181, 100, 20, 1, SKYBLUE);
    show("edges-of-depth");
    accept(#code set_clip_planes(0.05, 4000));
}

check_clearing :: () {
    start_frame();
    begin_view();
    draw_box(0, 0, xx expected.width, xx expected.height, 10, HIDDEN);
    end_view();
    accept(#code clear_background(DARKGRAY));
    paint(*expected, 0, 0, expected.width, expected.height, DARKGRAY);
    begin_view();
    draw_box(20, 20, 60, 60, 300, GREEN);
    paint(*expected, 20, 20, 60, 60, GREEN);
    draw_box(100, 0, 200, 100, 10, BLUE);
    paint(*expected, 100, 0, 200, 100, BLUE);
    end_view();
    if VULKAN {
        accept(#code begin_scissor_mode(100, 0, 100, 100));
        accept(#code clear_background(MAROON));
        accept(#code end_scissor_mode());
        paint(*expected, 100, 0, 100, 100, MAROON);
    }
    begin_view();
    draw_box(150, 20, 100, 20, 300, YELLOW);
    if VULKAN paint(*expected, 150, 20, 50, 20, YELLOW);
    end_view();
    show("clearing");
}

check_clearing_in_an_open_clip :: () {
    start_frame();
    begin_view();
    draw_box(0, 0, 400, 100, 10, BLUE);
    end_view();
    paint(*expected, 0, 0, 400, 100, BLUE);

    accept(#code begin_scissor_mode(20, 20, 60, 60));
    accept(#code clear_background(MAROON));
    begin_view();
    draw_box(10, 40, 50, 20, 300, GREEN);
    end_view();
    accept(#code end_scissor_mode());
    paint(*expected, 20, 20, 60, 60, MAROON);
    paint(*expected, 20, 40, 40, 20, GREEN);

    accept(#code begin_scissor_mode(120, 20, 60, 60));
    accept(#code clear_background(HIDDEN));
    begin_view();
    draw_box(120, 20, 60, 60, 300, HIDDEN);
    end_view();
    accept(#code clear_background(DARKGRAY));
    begin_view();
    accept(#code draw_line_3d(at(100, 50.5, 400), at(200, 50.5, 400), GOLD));
    end_view();
    accept(#code end_scissor_mode());
    paint(*expected, 120, 20, 60, 60, DARKGRAY);
    paint(*expected, 120, 50, 60, 1, GOLD);

    accept(#code begin_scissor_mode(220, 20, 60, 60));
    accept(#code clear_background(PINK));
    accept(#code end_scissor_mode());
    begin_view();
    accept(#code begin_scissor_mode(220, 20, 60, 60));
    draw_box(260, 40, 50, 20, 300, ORANGE);
    accept(#code end_scissor_mode());
    end_view();
    paint(*expected, 220, 20, 60, 60, PINK);
    paint(*expected, 260, 40, 20, 20, ORANGE);
    show("clearing-in-an-open-clip");
}

draw_solid_and_lines :: () {
    draw_box(30, 30, 40, 40, 100, BLUE);
    accept(#code draw_line_3d(at(10, 40.5, 99), at(90, 40.5, 99), GOLD));
    accept(#code draw_line_3d(at(10, 50.5, 101), at(90, 50.5, 101), RED));
    accept(#code draw_line_3d(at(40.5, 90, 99), at(40.5, 10, 99), GREEN));
    accept(#code draw_line_3d(at(50.5, 10, 101), at(50.5, 90, 101), PINK));
}

paint_solid_and_lines :: (picture: *Picture) {
    paint(picture, 10, 50, 80, 1, RED);
    paint(picture, 50, 9, 1, 80, PINK);
    paint(picture, 30, 30, 40, 40, BLUE);
    paint(picture, 10, 40, 80, 1, GOLD);
    paint(picture, 40, 10, 1, 80, GREEN);
}

draw_short_and_exact_diagonals :: () {
    accept(#code draw_line_3d(at(20.125, 170.625, 50), at(19.9375, 170.4375, 50), HIDDEN));
    accept(#code draw_line_3d(at(29.9375, 170.4375, 50), at(30.125, 170.625, 50), HIDDEN));
    accept(#code draw_line_3d(at(40.875, 170.625, 50), at(41.25, 170.25, 50), HIDDEN));
    accept(#code draw_line_3d(at(51.25, 170.25, 50), at(50.875, 170.625, 50), HIDDEN));
    accept(#code draw_line_3d(at(60.25, 170.75, 50), at(59.6875, 170.1875, 50), GOLD));
    accept(#code draw_line_3d(at(69.6875, 170.1875, 50), at(70.25, 170.75, 50), HIDDEN));
    paint(*expected, 60, 171, 1, 1, GOLD);

    accept(#code draw_line_3d(at(84.375, 174.87109375, 50), at(80.078125, 170.57421875, 50), LIME));
    accept(#code draw_line_3d(at(90.078125, 170.57421875, 50), at(94.375, 174.87109375, 50), LIME));
    for 1..4 {
        paint(*expected, 80 + it, 170 + it, 1, 1, LIME);
        paint(*expected, 89 + it, 169 + it, 1, 1, LIME);
    }
}

check_lines :: () {
    start_frame();
    begin_view();
    draw_solid_and_lines();
    paint_solid_and_lines(*expected);

    accept(#code draw_line_3d(at(120.5, 20.5, 50), at(180.5, 80.5, 50), ORANGE));
    accept(#code draw_line_3d(at(180.5, 100.5, 50), at(120.5, 120.5, 50), SKYBLUE));
    accept(#code draw_line_3d(at(200.5, 20.5, 50), at(220.5, 80.5, 50), LIME));
    accept(#code draw_line_3d(at(240.5, 130, 50), at(280, 90.5, 50), RED));
    accept(#code draw_line_3d(at(345.5, 90, 50), at(385, 129.5, 50), PINK));
    for 0..39 {
        paint(*expected, 240 + it, 130 - it, 1, 1, RED);
        paint(*expected, 345 + it, 90 + it, 1, 1, PINK);
    }
    for 0..59 {
        paint(*expected, 120 + it, 20 + it, 1, 1, ORANGE);
        paint(*expected, 121 + it, 100 + (60 - it) / 3, 1, 1, SKYBLUE);
        paint(*expected, 200 + (it + 1) / 3, 20 + it, 1, 1, LIME);
    }
    draw_short_and_exact_diagonals();
    accept(#code draw_line_3d(at(300, 20.5, 50), at(300, 60.5, 50), MAROON));
    accept(#code draw_line_3d(at(320, 60.5, 50), at(320, 20.5, 50), MAROON));
    accept(#code draw_line_3d(at(300.5, 80, 50), at(340.5, 80, 50), DARKBLUE));
    accept(#code draw_line_3d(at(340.5, 90, 50), at(300.5, 90, 50), DARKBLUE));
    paint(*expected, 299, 20, 1, 40, MAROON);
    paint(*expected, 319, 21, 1, 40, MAROON);
    paint(*expected, 300, 80, 40, 1, DARKBLUE);
    paint(*expected, 301, 90, 40, 1, DARKBLUE);
    accept(#code draw_line_3d(at(-10000, 150.5, 50), at(10000, 150.5, 50), WHITE));
    accept(#code draw_line_3d(at(250.5, 50.5, 50), at(250.5, 50.5, 50), HIDDEN));
    accept(#code draw_line_3d(at(250, 50, 50), at(250, 50, 90), HIDDEN));
    accept(#code draw_line_3d(at(-90, 20, 50), at(-10, 60, 50), HIDDEN));
    end_view();

    middle := cast(float32) expected.height / 2;
    accept(#code begin_mode_3d(.{position = .{0, 1, 0}, target = .{0, 1, -1}, fovy = 90}));
    accept(#code draw_line_3d(.{0, 0, 10}, .{0, 0, -4}, VIOLET));
    accept(#code draw_line_3d(.{0, 1, 8}, .{0, 1, -8}, HIDDEN));
    end_view();
    first_row := cast(s64) (middle + middle / 4);
    paint(*expected, expected.width / 2 - 1, first_row, 1, expected.height - first_row, VIOLET);
    paint(*expected, 0, 150, expected.width, 1, WHITE);
    show("lines");
}

draw_sheer_scene :: () {
    draw_box(10, 10, 40, 40, 100, BLUE_255);
    draw_box(30, 30, 40, 40, 90, SHEER_RED);
    draw_box(10, 80, 40, 40, 90, SHEER_RED);
    draw_box(30, 90, 40, 40, 100, SHEER_GREEN);
    draw_box(90, 80, 40, 40, 100, SHEER_GREEN);
    draw_box(110, 90, 40, 40, 90, SHEER_RED);
    accept(#code draw_line_3d(at(10, 20.5, 90), at(50, 20.5, 90), SHEER_RED));
}

BLUE_255 :: Color.{0, 0, 255, 255};
RED_OVER_BLUE :: Color.{128, 0, 127, 255};
RED_OVER_BACKGROUND :: Color.{136, 12, 19, 255};
GREEN_OVER_BACKGROUND :: Color.{8, 140, 19, 255};
RED_OVER_GREEN :: Color.{132, 70, 9, 255};

paint_sheer_scene :: (picture: *Picture) {
    paint(picture, 30, 30, 40, 40, RED_OVER_BACKGROUND);
    paint(picture, 10, 10, 40, 40, BLUE_255);
    paint(picture, 30, 30, 20, 20, RED_OVER_BLUE);
    paint(picture, 30, 90, 40, 40, GREEN_OVER_BACKGROUND);
    paint(picture, 10, 80, 40, 40, RED_OVER_BACKGROUND);
    paint(picture, 110, 90, 40, 40, RED_OVER_BACKGROUND);
    paint(picture, 90, 80, 40, 40, GREEN_OVER_BACKGROUND);
    paint(picture, 110, 90, 20, 30, RED_OVER_GREEN);
    paint(picture, 10, 20, 40, 1, RED_OVER_BLUE);
}

BASE :: Color.{100, 50, 20, 255};
LAMP :: Color.{50, 100, 60, 255};
SUM :: Color.{150, 150, 80, 255};

check_blending :: () {
    start_frame();
    begin_view();
    draw_sheer_scene();
    paint_sheer_scene(*expected);

    draw_box(170, 10, 100, 80, 100, BASE);
    paint(*expected, 170, 10, 100, 80, BASE);
    accept(#code begin_blend_mode(.ADDITIVE));
    draw_box(180, 20, 20, 20, 90, LAMP);
    accept(#code draw_mesh(quad, transform = box_transform(210, 20, 20, 20, 90), tint = LAMP));
    accept(#code draw_mesh_instances(quad, Mesh_Instance.[.{box_transform(240, 20, 20, 20, 90), LAMP}]));
    accept(#code end_blend_mode());
    draw_box(180, 60, 20, 20, 90, LAMP);
    end_view();

    accept(#code begin_blend_mode(.ADDITIVE));
    begin_view();
    draw_box(210, 60, 20, 20, 90, LAMP);
    accept(#code draw_lit_mesh(lit_quad, lighting = .{ambient = 1, intensity = 0}, transform = box_transform(240, 60, 20, 20, 90), tint = LAMP));
    draw_box(170, 85, 100, 2, 110, HIDDEN);
    end_view();
    accept(#code end_blend_mode());
    for s64.[180, 210, 240] paint(*expected, it, 20, 20, 20, SUM);
    paint(*expected, 180, 60, 20, 20, LAMP);
    for s64.[210, 240] paint(*expected, it, 60, 20, 20, SUM);
    show("blending");
}

check_clipping :: () {
    start_frame();
    accept(#code begin_scissor_mode(20, 20, 50, 50));
    begin_view();
    draw_box(0, 0, 45, 45, 100, BLUE);
    accept(#code draw_mesh(quad, transform = box_transform(45, 45, 45, 45, 100), tint = GREEN));
    accept(#code draw_line_3d(at(0, 30.5, 90), at(100, 30.5, 90), GOLD));
    end_view();
    accept(#code end_scissor_mode());
    paint(*expected, 20, 20, 25, 25, BLUE);
    paint(*expected, 45, 45, 25, 25, GREEN);
    paint(*expected, 20, 30, 50, 1, GOLD);

    begin_view();
    accept(#code begin_scissor_mode(120, 20, 30, 30));
    draw_box(100, 0, 100, 100, 100, RED);
    accept(#code end_scissor_mode());
    accept(#code draw_mesh_instances(quad, Mesh_Instance.[.{box_transform(100, 40, 100, 20, 110), LIME}]));
    accept(#code begin_scissor_mode(160, 20, 30, 30));
    accept(#code draw_mesh_instances(quad, Mesh_Instance.[.{box_transform(100, 0, 100, 100, 90), VIOLET}]));
    accept(#code end_scissor_mode());
    end_view();
    paint(*expected, 100, 40, 100, 20, LIME);
    paint(*expected, 120, 20, 30, 30, RED);
    paint(*expected, 160, 20, 30, 30, VIOLET);
    show("clipping");
}

begin_target :: (target: RenderTexture2D, color: Color) {
    accept(#code begin_texture_mode(target));
    accept(#code clear_background(color));
}

begin_target_view :: (target: RenderTexture2D) {
    accept(#code begin_mode_3d(pixel_camera(xx target.texture.width, xx target.texture.height)));
}

draw_mixed_scene :: () {
    draw_sheer_scene();
    accept(#code draw_mesh(quad, transform = box_transform(80, 10, 30, 30, 100), tint = ORANGE));
    accept(#code draw_mesh_instances(quad, Mesh_Instance.[.{box_transform(100, 20, 30, 30, 110), LIME}, .{box_transform(120, 30, 30, 30, 95), VIOLET}]));
    accept(#code draw_lit_mesh(lit_quad, lighting = .{ambient = 1, intensity = 0}, transform = box_transform(90, 20, 10, 10, 90), tint = SKYBLUE));
}

paint_mixed_scene :: (picture: *Picture) {
    paint_sheer_scene(picture);
    paint(picture, 100, 20, 30, 30, LIME);
    paint(picture, 80, 10, 30, 30, ORANGE);
    paint(picture, 120, 30, 30, 30, VIOLET);
    paint(picture, 90, 20, 10, 10, SKYBLUE);
}

check_target_and_window :: () {
    SIDE :: 160;
    target := new_target(SIDE, SIDE);
    start_frame();
    begin_view();
    draw_mixed_scene();
    end_view();
    begin_target(target, BACKGROUND);
    begin_target_view(target);
    draw_mixed_scene();
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 160, 0));

    paint_mixed_scene(*expected);
    copy: Picture;
    defer array_free(copy.pixels);
    start_picture(*copy, SIDE, SIDE, BACKGROUND);
    paint_mixed_scene(*copy);
    copy_picture(*expected, copy, 160, 0);
    show("target-and-window");
    accept(#code unload_render_texture(target));
}

check_tall_target :: () {
    accept(#code set_clip_planes(1, 101));
    target := new_target(50, 150);
    start_frame();
    accept(#code draw_texture(target.depth, 10, 10));
    paint(*expected, 10, 10, 50, 150, Color.{255, 0, 0, 255});

    begin_target(target, GRAY);
    begin_target_view(target);
    draw_box(5, 10, 40, 40, 1, BLUE);
    draw_box(5, 60, 40, 40, 21, GREEN);
    draw_box(5, 110, 40, 30, 101, GOLD);
    refuse("A render texture cannot be drawn into itself. Call end_texture_mode() first.", #code draw_mesh(quad, target.texture));
    refuse("A render texture cannot be drawn into itself. Call end_texture_mode() first.", #code draw_mesh(quad, target.depth));
    refuse("Call end_mode_3d() before end_texture_mode().", #code end_texture_mode());
    accept(#code end_mode_3d());
    refuse("A render texture cannot be drawn into itself. Call end_texture_mode() first.", #code draw_texture(target.depth, 0, 0));
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 70, 10));
    accept(#code draw_texture(target.depth, 130, 10));
    paint(*expected, 70, 10, 50, 150, GRAY);
    paint(*expected, 75, 20, 40, 40, BLUE);
    paint(*expected, 75, 70, 40, 40, GREEN);
    paint(*expected, 75, 120, 40, 30, GOLD);
    paint(*expected, 130, 10, 50, 150, Color.{255, 0, 0, 255});
    paint(*expected, 135, 20, 40, 40, BLACK);
    paint(*expected, 135, 70, 40, 40, Color.{51, 0, 0, 255});

    begin_view();
    accept(#code draw_mesh(quad, target.depth, transform = box_transform(190, 10, 50, 150, 50)));
    end_view();
    paint(*expected, 190, 10, 50, 150, Color.{255, 0, 0, 255});
    paint(*expected, 195, 20, 40, 40, BLACK);
    paint(*expected, 195, 70, 40, 40, Color.{51, 0, 0, 255});
    show("tall-target");
    accept(#code set_clip_planes(0.05, 4000));
    accept(#code unload_render_texture(target));
}

check_kept_depth :: () {
    target := new_target(60, 60);
    start_frame();
    begin_target(target, GRAY);
    begin_target_view(target);
    draw_box(0, 0, 40, 40, 100, BLUE);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    show("empty-window");

    start_frame();
    accept(#code begin_texture_mode(target));
    begin_target_view(target);
    draw_box(20, 20, 40, 40, 200, RED);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 10, 10));
    paint(*expected, 10, 10, 60, 60, GRAY);
    paint(*expected, 30, 30, 40, 40, RED);
    paint(*expected, 10, 10, 40, 40, BLUE);

    begin_target(target, LIME);
    begin_target_view(target);
    draw_box(20, 20, 40, 40, 200, RED);
    accept(#code end_mode_3d());
    accept(#code begin_scissor_mode(0, 0, 30, 60));
    accept(#code clear_background(PINK));
    accept(#code end_scissor_mode());
    begin_target_view(target);
    draw_box(0, 40, 60, 10, 300, GOLD);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 90, 10));
    paint(*expected, 90, 10, 60, 60, LIME);
    paint(*expected, 90, 50, 60, 10, GOLD);
    paint(*expected, 120, 30, 30, 40, RED);
    paint(*expected, 90, 10, 30, 60, PINK);
    paint(*expected, 90, 50, 30, 10, GOLD);

    small, error := resize_render_texture(target, 30, 30);
    check(!error, error);
    check(!is_texture_valid(target.depth) && is_texture_valid(small.depth), "a resize gives a new depth");
    accept(#code draw_texture(small.depth, 170, 10));
    paint(*expected, 170, 10, 30, 30, Color.{255, 0, 0, 255});
    begin_target(small, GRAY);
    begin_target_view(small);
    draw_box(0, 0, 20, 20, 300, ORANGE);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(small.texture, 210, 10));
    paint(*expected, 210, 10, 30, 30, GRAY);
    paint(*expected, 210, 10, 20, 20, ORANGE);
    refuse("The depth belongs to its render texture. unload_render_texture() frees both.", #code unload_texture(small.depth));
    show("kept-depth");
    accept(#code unload_render_texture(small));
    check(!is_texture_valid(small.depth), "unload_render_texture must release the depth");
}

expect_pixel :: (image: Image, x: s64, y: s64, color: Color) {
    offset := (y * image.width + x) * 4;
    bytes := array_view(image.data, offset, 4);
    check(bytes[0] == color.r && bytes[1] == color.g && bytes[2] == color.b && bytes[3] == color.a,
          tprint("pixel %, % is %, expected %", x, y, bytes, color));
}

new_target_with_first_view :: () -> RenderTexture2D {
    target := new_target(60, 60);
    begin_target(target, GRAY);
    begin_target_view(target);
    draw_box(10, 10, 20, 20, 300, GOLD);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    return target;
}

unload_twice :: (target: RenderTexture2D) {
    accept(#code unload_render_texture(target));
    refuse("Provide a live render texture. This one is empty, already unloaded or an ordinary texture.", #code unload_render_texture(target));
    check(!is_texture_valid(target.texture) && !is_texture_valid(target.depth), "an unloaded target has no textures");
}

draw_and_unload_targets :: () {
    unload_twice(new_target_with_first_view());

    resized, error := resize_render_texture(new_target_with_first_view(), 30, 30);
    check(!error, error);
    begin_target(resized, LIME);
    begin_target_view(resized);
    draw_box(0, 0, 20, 20, 300, ORANGE);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(resized.texture, 10, 10));
    unload_twice(resized);

    prepared := new_target(60, 60);
    begin_target(prepared, HIDDEN);
    accept(#code end_texture_mode());
    accept(#code set_texture_wrap(prepared.depth, .CLAMP));
    unload_twice(prepared);
}

check_unloading_before_the_frame_ends :: () {
    start_frame();
    draw_and_unload_targets();
    paint(*expected, 10, 10, 30, 30, LIME);
    paint(*expected, 10, 10, 20, 20, ORANGE);
    show("unloaded-targets");

    start_frame();
    draw_and_unload_targets();
    begin_view();
    refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());

    start_frame();
    target := new_target_with_first_view();
    accept(#code draw_texture(target.texture, 10, 10));
    paint(*expected, 10, 10, 60, 60, GRAY);
    paint(*expected, 20, 20, 20, 20, GOLD);
    show("after-unloaded-targets");
    accept(#code unload_render_texture(target));
}

check_reading_with_waiting_draws :: () {
    SIDE :: 160;
    target := new_target(SIDE, SIDE);
    waiting := new_quad();
    start_frame();
    begin_target(target, BACKGROUND);
    begin_target_view(target);
    draw_mixed_scene();
    accept(#code draw_mesh(waiting, transform = box_transform(10, 140, 20, 10, 50), tint = GOLD));
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    begin_view();
    draw_mixed_scene();
    accept(#code draw_mesh(waiting, transform = box_transform(10, 140, 20, 10, 50), tint = GOLD));
    end_view();
    check(release_mesh(waiting), "release a mesh that waits to be drawn");

    begin_view();
    draw_box(80, 10, 30, 10, 105, HIDDEN);
    image, error := load_image_from_texture(target.texture);
    check(!error, error);
    defer unload_image(image);
    check(image.width == SIDE && image.height == SIDE && image.format == .UNCOMPRESSED_R8G8B8A8, "size of the image");
    expect_pixel(image, 40, 15, BLUE_255);
    expect_pixel(image, 85, 15, ORANGE);
    expect_pixel(image, 125, 25, LIME);
    expect_pixel(image, 140, 45, VIOLET);
    expect_pixel(image, 95, 25, SKYBLUE);
    expect_pixel(image, 15, 145, GOLD);
    no_image:, error = load_image_from_texture(target.depth);
    check(!no_image.data.data && error == "This is the depth of a render texture. It can be drawn, but not changed or loaded as an image.", error);

    accept(#code gen_texture_mipmaps(*target.texture));
    draw_box(80, 10, 30, 10, 99, MAROON);
    end_view();
    accept(#code begin_texture_mode(target));
    begin_target_view(target);
    draw_box(80, 10, 30, 10, 105, HIDDEN);
    draw_box(80, 10, 30, 10, 99, MAROON);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 160, 0));

    copy: Picture;
    defer array_free(copy.pixels);
    start_picture(*copy, SIDE, SIDE, BACKGROUND);
    for picture: *Picture.[*expected, *copy] {
        paint_mixed_scene(picture);
        paint(picture, 10, 140, 20, 10, GOLD);
        paint(picture, 80, 10, 30, 10, MAROON);
    }
    copy_picture(*expected, copy, 160, 0);
    show("reading");
    accept(#code unload_render_texture(target));
}

check_colors_above_white :: () {
    target, error := load_render_texture(40, 40, .UNCOMPRESSED_R16G16B16A16);
    check(!error, error);
    BRIGHT, FIFTH :: Color.{200, 100, 0, 255}, Color.{51, 51, 51, 255};
    begin_target(target, BLACK);
    accept(#code begin_blend_mode(.ADDITIVE));
    begin_target_view(target);
    for 1..3 draw_box(10, 10, 20, 20, 100, BRIGHT);
    accept(#code end_mode_3d());
    accept(#code end_blend_mode());
    accept(#code end_texture_mode());
    start_frame();
    accept(#code draw_texture(target.texture, 10, 10, FIFTH));
    paint(*expected, 10, 10, 40, 40, BLACK);
    paint(*expected, 20, 20, 20, 20, Color.{120, 60, 0, 255});
    show("colors-above-white");
    accept(#code unload_render_texture(target));
}

cube_corner :: (index: int, edge: float32) -> Vector3 {
    half := edge / 2;
    return .{ifx index & 1 then half else -half, ifx index & 2 then half else -half, ifx index & 4 then half else -half};
}

check_isometric_cube :: () {
    EDGE : float32 : 78.4;
    camera := Camera3D.{position = .{200, 200, 200}, fovy = xx get_screen_height(), projection = .ORTHOGRAPHIC};
    TOP, LEFT, RIGHT :: Color.{252, 216, 72, 255}, Color.{243, 81, 54, 255}, Color.{56, 120, 248, 255};
    Face :: struct { corners: [4] int; color: Color; }

    start_frame();
    accept(#code begin_mode_3d(camera));
    for face: Face.[.{.[6, 7, 3, 2], TOP}, .{.[4, 5, 7, 6], LEFT}, .{.[5, 1, 3, 7], RIGHT},
              .{.[0, 1, 5, 4], HIDDEN}, .{.[1, 0, 2, 3], HIDDEN}, .{.[0, 4, 6, 2], HIDDEN}] {
        corners: [4] Vector3;
        for * corners it.* = cube_corner(face.corners[it_index], EDGE);
        accept(#code draw_triangle_3d(corners[0], corners[1], corners[2], face.color));
        accept(#code draw_triangle_3d(corners[0], corners[2], corners[3], face.color));
    }
    end_view();

    middle_x, middle_y := expected.width / 2, expected.height / 2;
    for * expected.pixels {
        right := it_index % expected.width - middle_x + 0.5;
        up := middle_y - it_index / expected.width - 0.5;
        aside := abs(right);
        if aside > EDGE * ROOT_HALF || abs(up) > EDGE * ROOT_TWO_THIRDS - aside * ROOT_THIRD continue;
        it.* = ifx up > aside * ROOT_THIRD then TOP else ifx right < 0 then LEFT else RIGHT;
    }
    show("isometric-cube");

    for pair: [2] int.[.[6, 7], .[7, 3], .[3, 2], .[2, 6], .[4, 5], .[5, 7], .[6, 4], .[5, 1], .[1, 3]] {
        from := get_world_to_screen(cube_corner(pair[0], EDGE), camera);
        to := get_world_to_screen(cube_corner(pair[1], EDGE), camera);
        length := distance(from, to);
        check(abs(length - EDGE * ROOT_TWO_THIRDS) < 0.001, tprint("edge % is % pixels long", pair, length));
    }
}

check_refusals :: () {
    LINE_START, LINE_END :: Vector3.{10, -10, 0}, Vector3.{50, -10, 0};
    CORNER :: Vector3.{50, -50, 0};
    target := new_target(20, 20);
    start_frame();
    refuse("Call begin_mode_3d() before draw_line_3d().", #code draw_line_3d(LINE_START, LINE_END, HIDDEN));
    refuse("Call begin_mode_3d() before draw_triangle_3d().", #code draw_triangle_3d(LINE_END, LINE_START, CORNER, HIDDEN));
    refuse("Call begin_mode_3d() before end_mode_3d().", #code end_mode_3d());
    begin_view();
    draw_box(10, 10, 40, 40, 100, BLUE);
    paint(*expected, 10, 10, 40, 40, BLUE);
    for bad: NOT_FINITE for axis: 0..2 {
        broken := Vector3.{20, -20, 450};
        (*broken.x)[axis] = bad;
        OUT_OF_RANGE :: "A 3D position must be finite and not too far away to calculate with.";
        refuse(OUT_OF_RANGE, #code draw_line_3d(broken, LINE_END, HIDDEN));
        refuse(OUT_OF_RANGE, #code draw_line_3d(LINE_START, broken, HIDDEN));
        refuse(OUT_OF_RANGE, #code draw_triangle_3d(broken, LINE_START, CORNER, HIDDEN));
        refuse(OUT_OF_RANGE, #code draw_triangle_3d(LINE_END, broken, CORNER, HIDDEN));
        refuse(OUT_OF_RANGE, #code draw_triangle_3d(LINE_END, LINE_START, broken, HIDDEN));
    }
    refuse("Call end_mode_3d() before starting another 3D view.", #code begin_mode_3d(window_camera()));
    refuse("Call end_mode_3d() before clear_background().", #code clear_background(HIDDEN));
    refuse("Call end_mode_3d() before begin_texture_mode().", #code begin_texture_mode(target));
    refuse("Call end_mode_3d() before begin_mode_2d().", #code begin_mode_2d(.{}));
    refuse("Call end_mode_3d() before begin_effect().", #code effects.begin_effect(.[1, 1, 1, 1]));
    refuse("Call end_mode_3d() before draw_rectangle().", #code draw_rectangle(0, 0, 400, 200, HIDDEN));
    draw_box(60, 10, 40, 40, 100, GREEN);
    paint(*expected, 60, 10, 40, 40, GREEN);
    end_view();

    accept(#code begin_mode_2d(.{zoom = 2}));
    refuse("Call end_mode_2d() before begin_mode_3d().", #code begin_mode_3d(window_camera()));
    accept(#code end_mode_2d());
    accept(#code effects.begin_effect(.[1, 1, 1, 1]));
    refuse("Call end_effect() before begin_mode_3d().", #code begin_mode_3d(window_camera()));
    accept(#code effects.end_effect());
    show("refusals");
    accept(#code unload_render_texture(target));
}

warnings: [..] string;

collect_warning :: (level: TraceLogLevel, message: string) {
    if level == .WARNING array_add(*warnings, copy_string(message));
}

NEED_VULKAN :: string.[
    "draw_triangle_3d() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "draw_line_3d() with a transparent color needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "The depth of a render texture needs the Vulkan renderer. Direct3D 12 does not support it yet.",
    "begin_mode_3d() in a render texture needs the Vulkan renderer. Direct3D 12 does not support it yet.",
];

check_refusals_on_direct3d12 :: (first_in_window: bool) {
    set_trace_log_callback(collect_warning);
    start_frame();
    target := new_target(20, 20);
    for 1..2 {
        begin_view();
        refuse(NEED_VULKAN[0], #code draw_triangle_3d(at(10, 10, 50), at(10, 50, 50), at(50, 50, 50), SHEER_RED));
        refuse(NEED_VULKAN[1], #code draw_line_3d(at(10, 10, 50), at(10, 50, 50), SHEER_RED));
        refuse(NEED_VULKAN[2], #code draw_mesh(quad, target.depth));
        end_view();
        begin_target(target, GRAY);
        refuse(NEED_VULKAN[3], #code begin_mode_3d(pixel_camera(20, 20)));
        accept(#code end_texture_mode());
        refuse(NEED_VULKAN[2], #code draw_texture(target.depth, 0, 0));
    }
    set_trace_log_callback(null);
    count := ifx first_in_window then NEED_VULKAN.count else 0;
    check(warnings.count == count, tprint("% warnings instead of %: %", warnings.count, count, warnings));
    for warnings {
        check(it == NEED_VULKAN[it_index], tprint("warning % is '%'", it_index, it));
        free(it);
    }
    warnings.count = 0;
    accept(#code draw_texture(target.texture, 10, 10));
    paint(*expected, 10, 10, 20, 20, GRAY);
    show("refusals-on-direct3d12");
    accept(#code unload_render_texture(target));
}

check_canceled_frames :: () {
    start_frame();
    begin_view();
    draw_box(0, 0, 200, 200, 1, HIDDEN);
    refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());
    if VULKAN {
        target := new_target(60, 60);
        start_frame();
        begin_target(target, HIDDEN);
        begin_target_view(target);
        draw_box(0, 0, 60, 60, 1, HIDDEN);
        refuse("Frame discarded. Call end_mode_3d() before the frame ends.", #code end_drawing());

        start_frame();
        accept(#code draw_texture(target.depth, 100, 10));
        paint(*expected, 100, 10, 60, 60, Color.{255, 0, 0, 255});
        begin_target(target, GRAY);
        begin_target_view(target);
        draw_box(10, 10, 20, 20, 300, GOLD);
        accept(#code end_mode_3d());
        accept(#code end_texture_mode());
        accept(#code draw_texture(target.texture, 10, 10));
        paint(*expected, 10, 10, 60, 60, GRAY);
        paint(*expected, 20, 20, 20, 20, GOLD);
        show("after-canceled-target");
        accept(#code unload_render_texture(target));
    }
    start_frame();
    begin_view();
    draw_box(20, 20, 60, 60, 300, GREEN);
    end_view();
    paint(*expected, 20, 20, 60, 60, GREEN);
    show("after-canceled-view");
}

QUAD_CORNERS :: Mesh_Vertex.[.{.{0, 0, 0}, .{0, 1}}, .{.{1, 0, 0}, .{1, 1}}, .{.{1, 1, 0}, .{1, 0}}, .{.{0, 1, 0}, .{0, 0}}];

check_all :: (name: string) {
    round = name;
    quad = new_quad();
    lit_quad = new_lit_quad();

    check_shared_depth();
    check_edges_of_depth();
    check_clearing();
    check_lines();
    check_isometric_cube();
    check_refusals();
    if VULKAN {
        check_clearing_in_an_open_clip();
        check_blending();
        check_clipping();
        check_target_and_window();
        check_tall_target();
        check_kept_depth();
        check_unloading_before_the_frame_ends();
        check_reading_with_waiting_draws();
        check_colors_above_white();
    } else check_refusals_on_direct3d12(first_in_window = name != "resized");
    check_canceled_frames();
    check(release_mesh(quad) && release_lit_mesh(lit_quad), "release the meshes");
    reset_temporary_storage();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: views_3d.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("first");
    accept(#code set_window_size(420, 240));
    poll_input_events();
    check(get_screen_width() == 420 && get_screen_height() == 240, "the window did not take the new size");
    check_all("resized");
    check_renderer(DRAWING_RENDERER, renderer_info());
    if VULKAN {
        start_frame();
        draw_and_unload_targets();
        accept(#code end_drawing());
    }
    close_window();
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("reopened");
    if VULKAN {
        start_frame();
        draw_and_unload_targets();
    }
    close_window();
    array_free(expected.pixels);
    array_free(warnings);
    print("PASS 3D views\n");
}
