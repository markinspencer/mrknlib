#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "renderer_check.jai";

TITLE :: "mrknlib camera views";
WIDTH :: 400;
HEIGHT :: 200;
BACKGROUND :: Color.{17, 24, 39, 255};
HIDDEN :: MAGENTA;
PIXELS_AT_ONE_UNIT_WITH_45_DEGREES : float32 : 241.42136;

DEFAULT_CAMERA :: Camera3D.{position = .{0, 0, 5}};
SIDEWAYS :: Camera3D.{position = .{0, 0, 5}, fovy = 10, projection = .ORTHOGRAPHIC};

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

draw_square :: (center: Vector3, half: float32, color: Color) {
    left, right, bottom, top := center.x - half, center.x + half, center.y - half, center.y + half;
    accept(#code draw_triangle_3d(.{left, bottom, center.z}, .{right, bottom, center.z}, .{right, top, center.z}, color));
    accept(#code draw_triangle_3d(.{left, bottom, center.z}, .{right, top, center.z}, .{left, top, center.z}, color));
}

draw_square_over_pixels :: (x: float32, y: float32, half: float32, distance: float32, color: Color) {
    units := distance / PIXELS_AT_ONE_UNIT_WITH_45_DEGREES;
    draw_square(.{(x - WIDTH / 2) * units, (HEIGHT / 2 - y) * units, 5 - distance}, half * units, color);
}

show :: (directory: string, name: string, expected: (x: s64, y: s64) -> [3] u8) {
    accept(#code end_drawing());
    check(capture.check_image(TITLE, tprint("%/%.bmp", directory, name), WIDTH, HEIGHT, expected), name);
}

covers :: (x: s64, y: s64, center_x: s64, center_y: s64, half: s64) -> bool {
    return x >= center_x - half && x < center_x + half && y >= center_y - half && y < center_y + half;
}

rgb :: (color: Color) -> [3] u8 {
    return .[color.r, color.g, color.b];
}

default_view :: (x: s64, y: s64) -> [3] u8 {
    if covers(x, y, 200, 100, 50) return rgb(BLUE);
    if covers(x, y, 30, 30, 10) return rgb(ORANGE);
    if covers(x, y, 30, 170, 10) return rgb(GREEN);
    return rgb(BACKGROUND);
}

check_default_camera :: (directory: string, name: string) {
    accept(#code begin_drawing());
    clear_background(BACKGROUND);
    accept(#code begin_mode_3d(DEFAULT_CAMERA));
    draw_square(.{}, 1.0355339, BLUE);
    draw_square_over_pixels(30, 30, 10, distance = 0.051, ORANGE);
    draw_square_over_pixels(370, 30, 10, distance = 0.049, HIDDEN);
    draw_square_over_pixels(30, 170, 10, distance = 3990, GREEN);
    draw_square_over_pixels(370, 170, 10, distance = 4010, HIDDEN);
    accept(#code end_mode_3d());
    show(directory, name, default_view);

    corner, in_front := get_world_to_screen(.{1.0355339, 1.0355339, 0}, DEFAULT_CAMERA);
    check(in_front && abs(corner.x - 250) < 0.001 && abs(corner.y - 50) < 0.001, tprint("corner of the blue square at %", corner));
}

clipped_views :: (x: s64, y: s64) -> [3] u8 {
    if covers(x, y, 50, 50, 20) return rgb(ORANGE);
    if covers(x, y, 150, 50, 20) return rgb(GREEN);
    if covers(x, y, 250, 50, 20) return rgb(BLUE);
    return rgb(BACKGROUND);
}

check_clip_planes :: (directory: string) {
    accept(#code begin_drawing());
    clear_background(BACKGROUND);
    accept(#code set_clip_planes(2, 10));
    accept(#code begin_mode_3d(DEFAULT_CAMERA));
    accept(#code set_clip_planes(3, 4));
    draw_square_over_pixels(50, 50, 20, distance = 2.1, ORANGE);
    draw_square_over_pixels(150, 50, 20, distance = 9.9, GREEN);
    draw_square_over_pixels(50, 150, 20, distance = 1.9, HIDDEN);
    draw_square_over_pixels(150, 150, 20, distance = 10.1, HIDDEN);
    accept(#code end_mode_3d());
    accept(#code begin_mode_3d(DEFAULT_CAMERA));
    draw_square_over_pixels(250, 50, 20, distance = 3.5, BLUE);
    draw_square_over_pixels(250, 150, 20, distance = 2.9, HIDDEN);
    draw_square_over_pixels(350, 150, 20, distance = 4.1, HIDDEN);
    accept(#code end_mode_3d());
    show(directory, "clip-planes", clipped_views);
    accept(#code set_clip_planes(0.05, 4000));
}

orthographic_view :: (x: s64, y: s64) -> [3] u8 {
    if covers(x, y, 60, 100, 20) return rgb(GREEN);
    if covers(x, y, 340, 100, 20) return rgb(ORANGE);
    if covers(x, y, 200, 100, 20) return rgb(BLUE);
    if covers(x, y, 200, 100, 40) return rgb(RED);
    if covers(x, y, 60, 160, 20) || covers(x, y, 400, 40, 20) return rgb(GOLD);
    return rgb(BACKGROUND);
}

check_orthographic_camera :: (directory: string, quad: Mesh) {
    accept(#code begin_drawing());
    clear_background(BACKGROUND);
    accept(#code begin_mode_3d(SIDEWAYS));
    draw_square(.{-7, 0, 0}, 1, GREEN);
    draw_square(.{7, 0, -90}, 1, ORANGE);
    draw_square(.{0, 0, 0}, 1, BLUE);
    draw_square(.{0, 0, -10}, 2, RED);
    accept(#code draw_mesh_instances_in_view(quad, Mesh_Instance.[
        .{transform = .{offset = .{-7, -3, -40}}, tint = GOLD}, .{transform = .{offset = .{10, 3, 2}}, tint = GOLD},
        .{transform = .{offset = .{-12, 3, 0}}, tint = HIDDEN}, .{transform = .{offset = .{0, 3, 6}}, tint = HIDDEN}
    ]));
    accept(#code end_mode_3d());
    show(directory, "orthographic", orthographic_view);

    middle, in_front := get_world_to_screen(.{7, 0, -90}, SIDEWAYS);
    check(in_front && middle.x == 340 && middle.y == 100, tprint("middle of the orange square at %", middle));
    ray, ok := get_screen_to_world_ray(.{60, 160}, SIDEWAYS);
    check(ok && distance(ray.position, .{-7, -3, 4.95}) < 0.00001 && distance(ray.direction, .{0, 0, -1}) < 0.00001,
          tprint("ray through the gold square %", ray));
}

expect_near_plane :: (name: string, distance: float32) {
    ray, ok := get_screen_to_world_ray(.{0, 0}, SIDEWAYS, WIDTH, HEIGHT);
    check(ok && abs(ray.position.z - (5 - distance)) < 0.00001, tprint("%: the ray starts at %", name, ray.position));
}

expect_no_window :: (width: int, reason: string) {
    ok, error := init_window(xx width, HEIGHT, TITLE);
    check(!ok && error == reason, tprint("init_window gave %, %", ok, error));
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: camera_views.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code set_clip_planes(2, 6));
    expect_no_window(0, "Window width and height must be positive.");
    expect_near_plane("a window that did not open keeps the planes", 2);
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    expect_near_plane("the first window has the default planes", 0.05);
    quad, error := create_mesh(Mesh_Vertex.[.{position = .{-1, -1, 0}}, .{position = .{1, -1, 0}},
                                            .{position = .{1, 1, 0}}, .{position = .{-1, 1, 0}}], u32.[0, 1, 2, 0, 2, 3]);
    check(!error, error);

    check_default_camera(args[1], "default");
    check_clip_planes(args[1]);
    check_orthographic_camera(args[1], quad);
    check_renderer(DRAWING_RENDERER, renderer_info());

    accept(#code set_clip_planes(2, 10));
    expect_no_window(WIDTH, "Close the current window before opening another.");
    expect_near_plane("a second window that did not open keeps the planes", 2);
    close_window();
    expect_near_plane("closing the window restores the planes", 0.05);

    accept(#code set_clip_planes(1, 2));
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_default_camera(args[1], "default-in-second-window");
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    print("PASS camera views\n");
}
