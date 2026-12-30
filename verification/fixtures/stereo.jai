#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
#load "mesh_shared.jai";

TITLE :: "mrknlib stereo mode";
WIDTH :: 400;
HEIGHT :: 200;
NEAREST :: 0.05;
FARTHEST :: 4000;
ROOT_OF_TWO : float32 : 1.4142135;
SHEER_GREEN :: Color.{0, 255, 0, 128};
OVER_BLUE :: Color.{0, 128, 127, 255};

Eye_Shift :: struct {
    offset, down: s64;
}

EYES :: Eye_Shift.[.{3, 0}, .{-5, 4}];

quad: Mesh;
flat_shader, own_matrices_shader, instance_shader: Shader;
tiles: Texture2D;

FLAT :: #string GLSL
#version 330
uniform vec4 colDiffuse;
in vec4 fragColor;
out vec4 finalColor;
void main() { finalColor = colDiffuse * fragColor; }
GLSL

FROM_VIEW_AND_PROJECTION :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec4 vertexColor;
uniform mat4 matView;
uniform mat4 matProjection;
uniform mat4 matModel;
out vec4 fragColor;
void main() {
    fragColor = vertexColor;
    gl_Position = matProjection * matView * matModel * vec4(vertexPosition, 1.0);
}
GLSL

INSTANCED :: #string GLSL
#version 330
in vec3 vertexPosition;
in mat4 instanceTransform;
uniform mat4 mvp;
out vec4 fragColor;
void main() {
    fragColor = vec4(1.0);
    gl_Position = mvp * instanceTransform * vec4(vertexPosition, 1.0);
}
GLSL

shader_from :: (vertex: string) -> Shader {
    shader, error := load_shader_from_memory(vertex, FLAT);
    check(!error, error);
    return shader;
}

shaded :: (shader: Shader, color: Color) -> Material {
    material := colored(color);
    material.shader = shader;
    return material;
}

half_of :: (width: s64) -> s64 {
    return width / 2;
}

pixel_config :: (width: s64, height: s64) -> VrStereoConfig {
    right, top := cast(float64) half_of(width) / 2, cast(float64) height / 2;
    config: VrStereoConfig;
    for EYES {
        config.view_offset[it_index] = matrix_translate(xx it.offset, 0, 0);
        config.projection[it_index] = matrix_ortho(-right, right, it.down - top, it.down + top, NEAREST, FARTHEST);
    }
    return config;
}

begin_eyes :: (width: s64, height: s64) {
    accept(#code begin_vr_stereo_mode(pixel_config(width, height)));
}

begin_eyes_in_window :: () {
    begin_eyes(get_screen_width(), get_screen_height());
}

begin_eye_view :: (width: s64, height: s64) {
    accept(#code begin_mode_3d(pixel_camera(xx half_of(width), xx height)));
}

begin_eye_view_in_window :: () {
    begin_eye_view(get_screen_width(), get_screen_height());
}

paint_seen :: (picture: *Picture, x: s64, y: s64, width: s64, height: s64, color: Color) {
    half := half_of(picture.width);
    for EYES {
        left, right := max(x + it.offset, 0), min(x + it.offset + width, half);
        paint(picture, it_index * half + left, y + it.down, right - left, height, color);
    }
}

seen :: (x: s64, y: s64, width: s64, height: s64, color: Color) {
    paint_seen(*expected, x, y, width, height, color);
}

seen_flat :: (x: s64, y: s64, width: s64, height: s64, color: Color) {
    seen(half_of(expected.width) / 2 + x, expected.height / 2 - y - height, width, height, color);
}

draw_solid_scene :: () {
    draw_box(10, 10, 30, 30, 200, HIDDEN);
    draw_box(10, 10, 30, 30, 100, BLUE);
    accept(#code draw_mesh(quad, colored(RED), box(25, 25, 30, 30, 150)));
    accept(#code draw_mesh(quad, colored(GOLD), box(45, 10, 20, 20, 50)));
    accept(#code draw_mesh_instanced(quad, colored(WHITE), .[box(70, 10, 20, 20, 60), box(70, 40, 20, 20, 60)], .[LIME, VIOLET], cull = true));
    accept(#code draw_line_3d(at(10.5, 80.5, 70), at(60.5, 80.5, 70), GREEN));
    accept(#code draw_line_3d(at(80.5, 70.5, 70), at(80.5, 90.5, 70), ORANGE));
    draw_box(-50, 100, 1000, 10, 80, SKYBLUE);
    accept(#code draw_mesh(quad, colored(PINK), box(190, 120, 50, 20, 40)));
}

paint_solid_scene :: (picture: *Picture) {
    paint_seen(picture, 25, 25, 30, 30, RED);
    paint_seen(picture, 10, 10, 30, 30, BLUE);
    paint_seen(picture, 45, 10, 20, 20, GOLD);
    paint_seen(picture, 70, 10, 20, 20, LIME);
    paint_seen(picture, 70, 40, 20, 20, VIOLET);
    paint_seen(picture, 10, 80, 50, 1, GREEN);
    paint_seen(picture, 80, 70, 1, 20, ORANGE);
    paint_seen(picture, -50, 100, 1000, 10, SKYBLUE);
    paint_seen(picture, 190, 120, 50, 20, PINK);
}

check_solids :: () {
    start_frame();
    accept(#code draw_rectangle(0, 0, 40, 40, GRAY));
    begin_view();
    draw_box(0, 150, 400, 10, 300, MAROON);
    end_view();
    paint(*expected, 0, 0, 40, 40, GRAY);
    paint(*expected, 0, 150, 400, 10, MAROON);

    begin_eyes_in_window();
    begin_eye_view_in_window();
    draw_solid_scene();
    draw_box(20, 145, 10, 20, 299, LIME);
    draw_box(40, 145, 10, 20, 301, BEIGE);
    end_view();
    accept(#code end_vr_stereo_mode());
    paint_solid_scene(*expected);
    seen(20, 145, 10, 20, LIME);
    seen(40, 145, 10, 20, BEIGE);
    for EYES paint(*expected, it_index * half_of(expected.width) + 40 + it.offset, 150, 10, 10, MAROON);

    accept(#code draw_rectangle(180, 60, 40, 10, WHITE));
    begin_view();
    draw_box(170, 180, 60, 10, 100, DARKGREEN);
    end_view();
    paint(*expected, 180, 60, 40, 10, WHITE);
    paint(*expected, 170, 180, 60, 10, DARKGREEN);
    show("solids");
}

check_own_shaders :: () {
    start_frame();
    begin_eyes_in_window();
    begin_eye_view_in_window();
    accept(#code draw_mesh(quad, shaded(flat_shader, RED), box(10, 10, 30, 30, 100)));
    accept(#code draw_mesh(quad, shaded(own_matrices_shader, GOLD), box(50, 10, 30, 30, 100)));
    accept(#code draw_mesh(quad, shaded(own_matrices_shader, BLUE), box(90, 10, 30, 30, 100)));
    accept(#code draw_mesh_instanced(quad, shaded(instance_shader, LIME), .[box(130, 10, 20, 20, 100), box(160, 10, 20, 20, 100)]));
    for Shader.[flat_shader, own_matrices_shader] {
        accept(#code begin_shader_mode(it));
        draw_box(xx (10 + 60 * it_index), 60, 30, 20, 100, ORANGE);
        accept(#code draw_line_3d(at(10.5 + 60 * it_index, 90.5, 100), at(40.5 + 60 * it_index, 90.5, 100), GREEN));
        accept(#code end_shader_mode());
        seen(10 + 60 * it_index, 60, 30, 20, ORANGE);
        seen(10 + 60 * it_index, 90, 30, 1, GREEN);
    }
    end_view();
    for Shader.[flat_shader, own_matrices_shader] {
        accept(#code begin_shader_mode(it));
        x := cast(float32) (-90 + 60 * it_index);
        accept(#code draw_rectangle(.{x, -60, 30, 20}, VIOLET));
        accept(#code draw_line(.{x + 0.5, -79.5}, .{x + 30.5, -79.5}, WHITE));
        accept(#code end_shader_mode());
        seen_flat(-90 + 60 * it_index, -60, 30, 20, VIOLET);
        seen_flat(-90 + 60 * it_index, -80, 30, 1, WHITE);
    }
    accept(#code end_vr_stereo_mode());
    seen(10, 10, 30, 30, RED);
    seen(50, 10, 30, 30, GOLD);
    seen(90, 10, 30, 30, BLUE);
    seen(130, 10, 20, 20, LIME);
    seen(160, 10, 20, 20, LIME);
    show("own-shaders");
}

check_flat :: () {
    start_frame();
    begin_eyes_in_window();
    accept(#code draw_rectangle(-90, 50, 30, 20, RED));
    accept(#code draw_rectangle_lines(-50, 50, 30, 20, GOLD));
    accept(#code draw_line(.{-9.5, 60.5}, .{20.5, 60.5}, GREEN));
    accept(#code draw_line(.{30, 50}, .{30, 70}, 4, LIME));
    accept(#code draw_poly(.{60, 60}, 4, 10 * ROOT_OF_TWO, 45, BLUE));
    accept(#code draw_texture(tiles, -90, 10));
    accept(#code draw_triangle(.{-50, 10}, .{-50, 30}, .{-30, 30}, PINK));
    accept(#code draw_triangle(.{-50, 10}, .{-30, 30}, .{-30, 10}, PINK));
    accept(#code begin_mode_2d(.{offset = .{0, 0}, zoom = 10}));
    accept(#code draw_rectangle(Rectangle.{-1, 1, 3, 2}, VIOLET));
    accept(#code draw_line(.{3.05, 1.05}, .{6.05, 1.05}, WHITE));
    accept(#code end_mode_2d());
    accept(#code draw_rectangle(-90, -50, 1000, 10, SKYBLUE));
    accept(#code draw_pixel(-80, -60, WHITE));
    accept(#code end_vr_stereo_mode());

    seen_flat(-90, 50, 30, 20, RED);
    seen_flat(-50, 50, 30, 20, GOLD);
    seen_flat(-49, 51, 28, 18, BACKGROUND);
    seen_flat(-10, 60, 30, 1, GREEN);
    seen_flat(28, 50, 4, 20, LIME);
    seen_flat(50, 50, 20, 20, BLUE);
    seen_flat(-90, 10, 2, 1, BLACK);
    seen_flat(-90, 11, 2, 1, WHITE);
    seen_flat(-50, 10, 20, 20, PINK);
    seen_flat(-10, 10, 30, 20, VIOLET);
    seen_flat(30, 10, 30, 1, WHITE);
    seen_flat(-90, -50, 1000, 10, SKYBLUE);
    seen_flat(-80, -60, 1, 1, WHITE);
    show("flat");
}

check_blending :: () {
    start_frame();
    begin_eyes_in_window();
    begin_eye_view_in_window();
    draw_box(20, 20, 60, 60, 200, BLUE);
    draw_box(40, 40, 60, 60, 100, SHEER_GREEN);
    accept(#code begin_blend_mode(.ADDITIVE));
    draw_box(120, 20, 20, 20, 100, BLUE);
    accept(#code end_blend_mode());
    end_view();
    accept(#code end_vr_stereo_mode());
    seen(40, 40, 60, 60, Color.{8, 140, 19, 255});
    seen(20, 20, 60, 60, BLUE);
    seen(40, 40, 40, 40, Color.{0, 188, 120, 255});
    seen(120, 20, 20, 20, Color.{17, 145, 255, 255});
    show("blending");
}

check_clips_and_clearing :: () {
    start_frame();
    half := half_of(expected.width);
    accept(#code draw_rectangle(0, 0, 30, 30, GRAY));
    begin_eyes_in_window();
    begin_eye_view_in_window();
    draw_box(20, 10, 60, 40, 10, HIDDEN);
    end_view();
    accept(#code clear_background(DARKBLUE));
    begin_eye_view_in_window();
    draw_box(20, 10, 60, 40, 400, RED);
    accept(#code begin_scissor_mode(half - 40, 60, 80, 40));
    draw_box(0, 50, 1000, 30, 90, GOLD);
    accept(#code draw_mesh(quad, colored(LIME), box(0, 80, 1000, 100, 90)));
    accept(#code end_scissor_mode());
    draw_box(20, 120, 60, 10, 90, HIDDEN);
    end_view();
    accept(#code begin_scissor_mode(10, 120, 2 * half - 20, 20));
    accept(#code clear_background(MAROON));
    accept(#code end_scissor_mode());
    begin_eye_view_in_window();
    draw_box(20, 125, 60, 5, 500, WHITE);
    end_view();
    accept(#code end_vr_stereo_mode());

    paint(*expected, 0, 0, expected.width, expected.height, DARKBLUE);
    seen(20, 10, 60, 40, RED);
    paint(*expected, half - 40, 60, 80, 24, GOLD);
    paint(*expected, half - 40, 80, 40, 20, LIME);
    paint(*expected, half, 84, 40, 16, LIME);
    paint(*expected, 10, 120, 2 * half - 20, 20, MAROON);
    seen(20, 125, 60, 5, WHITE);
    show("clips-and-clearing");
}

check_targets :: () {
    target := new_target(161, 90);
    small := new_target(60, 40);
    start_frame();
    begin_eyes_in_window();
    accept(#code draw_rectangle(-90, 60, 20, 20, GOLD));

    begin_target(target, GRAY);
    begin_eyes(161, 90);
    begin_eye_view(161, 90);
    draw_box(10, 10, 20, 20, 100, RED);
    accept(#code draw_line_3d(at(10.5, 50.5, 100), at(40.5, 50.5, 100), WHITE));
    draw_box(70, 60, 50, 10, 100, LIME);
    end_view();
    accept(#code end_vr_stereo_mode());
    accept(#code end_texture_mode());

    begin_target(small, MAROON);
    accept(#code draw_rectangle(50, 0, 10, 40, WHITE));
    accept(#code end_texture_mode());

    begin_eye_view_in_window();
    draw_box(100, 20, 20, 20, 100, BLUE);
    accept(#code draw_mesh(quad, showing(small.texture), box(130, 20, 60, 40, 100)));
    end_view();
    accept(#code end_vr_stereo_mode());
    accept(#code draw_texture(target.texture, 10, 100));

    seen_flat(-90, 60, 20, 20, GOLD);
    seen(100, 20, 20, 20, BLUE);
    seen(130, 20, 60, 40, MAROON);
    seen(180, 20, 10, 40, WHITE);
    picture: Picture;
    defer array_free(picture.pixels);
    start_picture(*picture, 161, 90, GRAY);
    paint_seen(*picture, 10, 10, 20, 20, RED);
    paint_seen(*picture, 10, 50, 30, 1, WHITE);
    paint_seen(*picture, 70, 60, 50, 10, LIME);
    copy_picture(*expected, picture, 10, 100);
    show("targets");
    accept(#code unload_render_texture(target));
    accept(#code unload_render_texture(small));
}

check_one_shader_in_two_places :: () {
    target := new_target(xx expected.width, xx expected.height);
    draw_shaded :: (x: s32, y: s32, color: Color) {
        accept(#code begin_shader_mode(flat_shader));
        accept(#code draw_rectangle(x, y, 30, 20, color));
        accept(#code end_shader_mode());
    }
    start_frame();
    begin_eyes_in_window();
    draw_shaded(-90, 20, GOLD);
    begin_target(target, GRAY);
    draw_shaded(10, 10, RED);
    accept(#code end_texture_mode());
    draw_shaded(-50, 20, BLUE);
    accept(#code end_vr_stereo_mode());
    accept(#code draw_texture(target.texture, Rectangle.{0, 0, 60, 40}, .{0, 100}));

    seen_flat(-90, 20, 30, 20, GOLD);
    seen_flat(-50, 20, 30, 20, BLUE);
    paint(*expected, 0, 100, 60, 40, GRAY);
    paint(*expected, 10, 110, 30, 20, RED);
    show("one-shader-in-two-places");
    accept(#code unload_render_texture(target));
}

check_reading_while_recording :: () {
    target := new_target(120, 60);
    small := new_target(20, 20);
    begin_target(small, BLUE);
    accept(#code end_texture_mode());
    begin_target(target, GRAY);
    begin_eyes(120, 60);
    begin_eye_view(120, 60);
    draw_box(5, 5, 20, 20, 100, RED);
    accept(#code draw_mesh_instanced(quad, colored(GOLD), .[box(35, 5, 10, 10, 100)]));
    image, error := load_image_from_texture(small.texture);
    check(!error, error);
    unload_image(image);
    draw_box(5, 30, 20, 20, 100, LIME);
    accept(#code draw_mesh_instanced(quad, colored(VIOLET), .[box(35, 30, 10, 10, 100)]));
    end_view();
    accept(#code end_vr_stereo_mode());
    accept(#code end_texture_mode());

    start_frame();
    accept(#code draw_texture(target.texture, 0, 0));
    picture: Picture;
    defer array_free(picture.pixels);
    start_picture(*picture, 120, 60, GRAY);
    paint_seen(*picture, 5, 5, 20, 20, RED);
    paint_seen(*picture, 35, 5, 10, 10, GOLD);
    paint_seen(*picture, 5, 30, 20, 20, LIME);
    paint_seen(*picture, 35, 30, 10, 10, VIOLET);
    copy_picture(*expected, picture, 0, 0);
    show("reading-while-recording");
    accept(#code unload_render_texture(target));
    accept(#code unload_render_texture(small));
}

check_resizing :: (width: s64, height: s64) {
    start_frame();
    begin_eyes(width, height);
    begin_eye_view(width, height);
    draw_box(-50, -10, 1000, 1000, 500, GRAY);
    end_view();
    accept(#code draw_rectangle(20, 70, 20, 20, GOLD));
    begin_eye_view(width, height);
    accept(#code set_window_size(width, height));
    wait_for_size(width, height);
    start_picture(*expected, width, height, BACKGROUND);
    draw_box(-50, 100, 1000, 1000, 400, DARKBLUE);
    draw_solid_scene();
    end_view();
    accept(#code draw_rectangle(-60, -60, 20, 20, WHITE));
    accept(#code end_vr_stereo_mode());
    paint(*expected, 0, 0, 2 * half_of(width), height, GRAY);
    seen(-50, 100, 1000, 1000, DARKBLUE);
    seen_flat(20, 70, 20, 20, GOLD);
    paint_solid_scene(*expected);
    seen_flat(-60, -60, 20, 20, WHITE);
    show("resized");
}

wait_for_size :: (width: s64, height: s64) {
    deadline := Win.GetTickCount64() + 5000;
    while get_screen_width() != width || get_screen_height() != height {
        poll_input_events();
        check(Win.GetTickCount64() < deadline, "wait for the new size");
        sleep_milliseconds(1);
    }
}

User32 :: #library,system "user32";
IsIconic :: (window: Win.HWND) -> s32 #foreign User32;

set_minimized :: (minimized: bool) {
    window := Win.FindWindowA(null, TITLE);
    check(window != null, "find the window of the fixture");
    Win.ShowWindow(window, cast(s32) ifx minimized then Win.SW_SHOWMINNOACTIVE else Win.SW_SHOWNOACTIVATE);
    deadline := Win.GetTickCount64() + 5000;
    while (IsIconic(window) != 0) != minimized || is_window_minimized() != minimized {
        poll_input_events();
        check(Win.GetTickCount64() < deadline, "wait for the window");
        sleep_milliseconds(1);
    }
}

check_minimizing :: () {
    accept(#code set_window_state(.WINDOW_ALWAYS_RUN));
    target := new_target(120, 60);
    for minimized: bool.[true, false] {
        start_frame();
        begin_eyes_in_window();
        begin_eye_view_in_window();
        draw_box(20, 20, 20, 20, 100, HIDDEN);
        set_minimized(minimized);
        accept(#code clear_window());
        begin_eye_view_in_window();
        draw_box(20, 20, 20, 20, 100, RED);
        end_view();
        begin_target(target, GRAY);
        begin_eyes(120, 60);
        accept(#code draw_rectangle(-20, -10, 10, 20, ifx minimized then GOLD else LIME));
        accept(#code end_vr_stereo_mode());
        accept(#code end_texture_mode());
        accept(#code end_vr_stereo_mode());
        accept(#code draw_texture(target.texture, 0, 100));
        if minimized accept(#code end_drawing());
    }
    seen(20, 20, 20, 20, RED);
    picture: Picture;
    defer array_free(picture.pixels);
    start_picture(*picture, 120, 60, GRAY);
    paint_seen(*picture, 10, 20, 10, 20, LIME);
    copy_picture(*expected, picture, 0, 100);
    show("restored");
    accept(#code unload_render_texture(target));
    accept(#code clear_window_state(.WINDOW_ALWAYS_RUN));
}

clear_window :: () -> bool, string {
    end_view();
    ok, error := clear_background(BACKGROUND);
    return ok, error;
}

HEADSET :: VrDeviceInfo.{
    h_resolution = 2160, v_resolution = 1200, h_screen_size = 0.133793, v_screen_size = 0.0669,
    eye_to_screen_distance = 0.041, lens_separation_distance = 0.07, interpupillary_distance = 0.07,
    lens_distortion_values = .[1, 0.22, 0.24, 0], chroma_ab_correction = .[0.996, -0.004, 1.014, 0]
};
POINTS :: Vector3.[.{0, 0, 0}, .{1.5, 0.25, -1}, .{-2, 1, 0.5}, .{0.5, -1.25, 2}, .{-1, 2, -6}, .{3, 3, -12}];
VISITOR :: Camera3D.{position = .{4, 2, 7}, target = .{0, 0.5, -1}, up = .{0.1, 1, 0}, fovy = 45};

transformed :: (matrix: Matrix, point: [4] float64) -> [4] float64 {
    result: [4] float64;
    for row, y: matrix.coef for number, x: row result[y] += cast(float64) number * point[x];
    return result;
}

place_in_eye :: (config: VrStereoConfig, eye: s64, camera: Camera3D, point: Vector3, width: s64, height: s64) -> [2] float64 {
    from_camera := transformed(get_camera_matrix(camera), .[point.x, point.y, point.z, 1]);
    clip := transformed(config.projection[eye], transformed(config.view_offset[eye], from_camera));
    half := half_of(width);
    return .[eye * half + (clip[0] / clip[3] + 1) * half / 2, (1 - clip[1] / clip[3]) * height / 2];
}

middle_of_color :: (image: Image, first_column: s64, columns: s64, color: Color) -> middle: [2] float64, count: s64 {
    middle: [2] float64;
    count: s64;
    pixels: [] Color = .{image.width * image.height, xx image.data.data};
    for pixels {
        x, y := it_index % image.width, it_index / image.width;
        if x < first_column || x >= first_column + columns || memcmp(*it, *color, size_of(Color)) continue;
        middle[0] += x + 0.5;
        middle[1] += y + 0.5;
        count += 1;
    }
    if count for * middle it.* /= count;
    return middle, count;
}

turned_config :: (straight: VrStereoConfig) -> VrStereoConfig {
    turned := straight;
    for * turned.view_offset it.* = matrix_multiply(it.*, matrix_rotate_y(ifx it_index then -0.2 else 0.2));
    return turned;
}

check_known_points :: (config: VrStereoConfig, name: string) {
    width, height := 1001, 500;
    target := new_target(xx width, xx height);
    white := clamped_white();
    farthest: float64;
    for point: POINTS {
        begin_target(target, BLACK);
        accept(#code begin_vr_stereo_mode(config));
        accept(#code begin_mode_3d(VISITOR));
        accept(#code draw_billboard(VISITOR, white, point, 0.2, RED));
        end_view();
        accept(#code end_vr_stereo_mode());
        accept(#code end_texture_mode());
        image, error := load_image_from_texture(target.texture);
        check(!error, error);
        for eye: 0..1 {
            place := place_in_eye(config, eye, VISITOR, point, width, height);
            found, count := middle_of_color(image, eye * half_of(width), half_of(width), RED);
            check(count > 0, tprint("% shows nothing of point % to eye %", name, point, eye));
            for place farthest = max(farthest, abs(it - found[it_index]));
        }
        unload_image(image);
    }
    print("% points of % lie at most % pixels from their places\n", POINTS.count, name, formatFloat(farthest, trailing_width = 3));
    check(farthest < 0.5, "a point lies in another place");
    accept(#code unload_render_texture(target));
    accept(#code unload_texture(white));
}

clamped_white :: () -> Texture2D {
    pixels := u8.[255, 255, 255, 255];
    texture, error := clamped_texture(1, 1, pixels);
    check(!error, error);
    return texture;
}

new_headset :: () -> VrStereoConfig {
    config, error := load_vr_stereo_config(HEADSET);
    check(!error, error);
    return config;
}

ONLY_FOR_STRAIGHT_EYES :: "2D drawings need eyes that look straight ahead, as from load_vr_stereo_config(). Draw them into a render texture and show it with draw_billboard().";
NOT_A_CONFIG :: "Provide a config from load_vr_stereo_config() to begin_vr_stereo_mode().";
NO_RESOLUTION :: "The resolution of a VrDeviceInfo must be positive.";
NO_SCREEN :: "The screen size of a VrDeviceInfo and the distance to the screen must be positive.";
NOT_A_HEADSET :: "The numbers of this VrDeviceInfo describe no headset.";

check_refusals :: () {
    config := new_headset();
    refuse("Call begin_drawing() before begin_vr_stereo_mode().", #code begin_vr_stereo_mode(config));
    start_frame();
    refuse("Call begin_vr_stereo_mode() before end_vr_stereo_mode().", #code end_vr_stereo_mode());
    begin_view();
    refuse("Call end_mode_3d() before begin_vr_stereo_mode().", #code begin_vr_stereo_mode(config));
    end_view();
    refuse(NOT_A_CONFIG, #code begin_vr_stereo_mode(.{}));
    broken := config;
    broken.projection[1]._11 = FLOAT32_NAN;
    refuse(NOT_A_CONFIG, #code begin_vr_stereo_mode(broken));
    broken = config;
    broken.view_offset[0]._14 = FLOAT32_INFINITY;
    refuse(NOT_A_CONFIG, #code begin_vr_stereo_mode(broken));

    begin_eyes_in_window();
    refuse("Call end_vr_stereo_mode() before starting it again.", #code begin_vr_stereo_mode(config));
    begin_eye_view_in_window();
    refuse("Call end_mode_3d() before end_vr_stereo_mode().", #code end_vr_stereo_mode());
    draw_box(20, 20, 20, 20, 100, GREEN);
    end_view();
    accept(#code end_vr_stereo_mode());
    seen(20, 20, 20, 20, GREEN);
    draw_beyond_all_numbers();

    target := new_target(60, 60);
    begin_target(target, GRAY);
    begin_eyes(60, 60);
    refuse("Call end_vr_stereo_mode() before end_texture_mode().", #code end_texture_mode());
    accept(#code end_vr_stereo_mode());
    accept(#code end_texture_mode());

    accept(#code begin_vr_stereo_mode(turned_config(config)));
    refuse(ONLY_FOR_STRAIGHT_EYES, #code draw_rectangle(0, 0, 10, 10, HIDDEN));
    refuse(ONLY_FOR_STRAIGHT_EYES, #code draw_text("eyes", 0, 0, 20, HIDDEN));
    accept(#code end_vr_stereo_mode());
    show("refusals");
    accept(#code unload_render_texture(target));

    start_frame();
    begin_eyes_in_window();
    refuse("Frame discarded. Call end_vr_stereo_mode() before the frame ends.", #code end_drawing());
    accept(#code unload_vr_stereo_config(config));
    for broken_headsets() {
        empty, error := load_vr_stereo_config(it.device);
        check(error == it.reason && !empty.scale[0], tprint("headset %: '%'", it_index, error));
    }
}

draw_beyond_all_numbers :: () {
    enlarging := pixel_config(expected.width, expected.height);
    for * enlarging.projection it._11 = 1000;
    accept(#code begin_vr_stereo_mode(enlarging));
    begin_eye_view_in_window();
    accept(#code draw_triangle_3d(.{-3.0e38, 0, 0}, .{3.0e38, 0, 0}, .{3.0e38, 3.0e38, 0}, HIDDEN));
    accept(#code draw_line_3d(.{-3.0e38, 0, 0}, .{3.0e38, 0, 0}, HIDDEN));
    accept(#code draw_mesh(quad, colored(HIDDEN), matrix_scale(1.0e38, 1.0e38, 1)));
    end_view();
    accept(#code draw_rectangle(.{-3.0e38, 0}, .{1.0e38, 10}, HIDDEN));
    accept(#code end_vr_stereo_mode());
}

Broken_Headset :: struct {
    device: VrDeviceInfo;
    reason: string;
}

broken_headsets :: () -> [7] Broken_Headset {
    headsets: [7] Broken_Headset;
    for * headsets it.* = .{HEADSET, NO_SCREEN};
    headsets[0].device.h_resolution = 0;
    headsets[0].reason = NO_RESOLUTION;
    headsets[1].device.v_resolution = -1200;
    headsets[1].reason = NO_RESOLUTION;
    headsets[2].device.h_screen_size = -0.133793;
    headsets[3].device.v_screen_size = 0;
    headsets[4].device.eye_to_screen_distance = FLOAT32_NAN;
    headsets[5].device.lens_distortion_values = .[0, 0, 0, 0];
    headsets[5].reason = NOT_A_HEADSET;
    headsets[6].device.lens_separation_distance = FLOAT32_INFINITY;
    headsets[6].reason = NOT_A_HEADSET;
    return headsets;
}

check_edges_of_depth :: () {
    start_frame();
    config := pixel_config(expected.width, expected.height);
    right, top := cast(float64) half_of(expected.width) / 2, cast(float64) expected.height / 2;
    config.projection[1] = matrix_ortho(-right, right, 4 - top, 4 + top, 1.5, FARTHEST);
    accept(#code begin_vr_stereo_mode(config));
    accept(#code draw_rectangle(-60, 20, 20, 20, RED));
    accept(#code draw_line(.{-29.5, 20.5}, .{0.5, 20.5}, WHITE));
    begin_eye_view_in_window();
    draw_box(20, 20, 20, 20, 1.4, GOLD);
    draw_box(50, 20, 20, 20, 1.6, LIME);
    draw_box(80, 20, 20, 20, 3999, BLUE);
    draw_box(110, 20, 20, 20, 4001, HIDDEN);
    end_view();
    accept(#code end_vr_stereo_mode());
    seen(50, 20, 20, 20, LIME);
    seen(80, 20, 20, 20, BLUE);
    left := EYES[0].offset;
    paint(*expected, 20 + left, 20, 20, 20, GOLD);
    paint(*expected, half_of(expected.width) / 2 - 60 + left, expected.height / 2 - 40, 20, 20, RED);
    paint(*expected, half_of(expected.width) / 2 - 30 + left, expected.height / 2 - 21, 30, 1, WHITE);
    show("edges-of-depth");
}

check_all :: (name: string) {
    round = name;
    check_solids();
    check_own_shaders();
    check_flat();
    check_blending();
    check_clips_and_clearing();
    check_edges_of_depth();
    check_targets();
    check_one_shader_in_two_places();
    check_reading_while_recording();
    check_refusals();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: stereo.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    quad = new_quad();
    flat_shader, own_matrices_shader = shader_from(""), shader_from(FROM_VIEW_AND_PROJECTION);
    instance_shader = shader_from(INSTANCED);
    tile_colors := Color.[BLACK, BLACK, WHITE, WHITE];
    error: string;
    tiles, error = clamped_texture(2, 2, .{size_of(type_of(tile_colors)), xx *tile_colors});
    check(!error, error);

    check_all("first");
    check_known_points(new_headset(), "a headset");
    check_known_points(turned_config(new_headset()), "turned eyes");
    check_resizing(453, 240);
    check_all("odd-width");
    check_minimizing();
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    array_free(expected.pixels);
    print("PASS stereo mode\n");
}
