#import "Basic";
#import "mrknlib";
#load "rlights.jai";

SCREEN_WIDTH :: 960;
SCREEN_HEIGHT :: 600;
FRAMES_PER_SECOND :: 60;
FIGURE_SIZE :: 0.2;
SWITCHES :: KeyboardKey.[.Y, .R, .G, .B];

Scene :: struct {
    shader: Shader;
    lights: [MAX_LIGHTS] Light;
    figure: Model;
    skin: Texture2D;
    animations: [] ModelAnimation;
    frame: float32;
}

load_light_shader :: () -> Shader, string {
    shader, error := load_shader("assets/shaders/lighting.vs", "assets/shaders/lighting.fs");
    if error return shader, error;
    shader.locs[ShaderLocationIndex.VECTOR_VIEW] = get_shader_location(shader, "viewPos");
    ambient := Vector4.{0.1, 0.1, 0.1, 1};
    set_shader_value(shader, get_shader_location(shader, "ambient"), *ambient, .VEC4);
    return shader, "";
}

load_figure :: (scene: *Scene) -> error: string {
    error: string;
    scene.figure, error = load_model("assets/models/guy/guy.iqm");
    if error return error;
    scene.skin, error = load_texture("assets/models/guy/guytex.png");
    if error return error;
    scene.animations, error = load_model_animations("assets/models/guy/guyanim.iqm");
    if error return error;
    set_texture_filter(scene.skin, .BILINEAR);
    set_material_texture(*scene.figure.materials[0], .DIFFUSE, scene.skin);
    scene.figure.materials[0].shader = scene.shader;
    scene.figure.transform = matrix_rotate_x(-90 * DEG2RAD);
    return "";
}

load_scene :: (scene: *Scene) -> error: string {
    error: string;
    scene.shader, error = load_light_shader();
    if error return error;
    scene.lights[0] = create_light(.POINT, .{-2, 1, -2}, .{}, YELLOW, scene.shader);
    scene.lights[1] = create_light(.POINT, .{2, 1, 2}, .{}, RED, scene.shader);
    scene.lights[2] = create_light(.POINT, .{-2, 1, 2}, .{}, GREEN, scene.shader);
    scene.lights[3] = create_light(.POINT, .{2, 1, -2}, .{}, BLUE, scene.shader);
    return load_figure(scene);
}

unload_scene :: (scene: Scene) {
    unload_model_animations(scene.animations);
    unload_model(scene.figure);
    unload_texture(scene.skin);
    unload_shader(scene.shader);
}

update :: (scene: *Scene, camera: *Camera3D) {
    update_camera(camera, .ORBITAL);
    view := scene.shader.locs[ShaderLocationIndex.VECTOR_VIEW];
    set_shader_value(scene.shader, view, *camera.position, .VEC3);

    for * light, i: scene.lights {
        if is_key_pressed(SWITCHES[i]) light.enabled = !light.enabled;
        update_light_values(scene.shader, light);
    }

    scene.frame += get_frame_time() * FRAMES_PER_SECOND;
    update_model_animation(scene.figure, scene.animations[1], scene.frame);
}

draw :: (scene: Scene, camera: Camera3D) {
    clear_background(RAYWHITE);
    begin_mode_3d(camera);
    begin_shader_mode(scene.shader);
    draw_plane(.{}, .{10, 10}, WHITE);
    draw_cube(.{-1.2, 1, 0}, 1.4, 2, 1.4, WHITE);
    end_shader_mode();
    draw_model(scene.figure, .{1.2, 0, 0}, FIGURE_SIZE);
    for scene.lights {
        if it.enabled draw_sphere(it.position, 0.2, 8, 8, it.color);
        else draw_sphere_wires(it.position, 0.2, 8, 8, color_alpha(it.color, 0.3));
    }
    draw_grid(10, 1);
    end_mode_3d();
    draw_fps(10, 10);
    draw_text("Use keys [Y][R][G][B] to toggle lights", 10, 40, 20, DARKGRAY);
}

run :: () -> error: string {
    scene: Scene;
    defer unload_scene(scene);
    error := load_scene(*scene);
    if error return error;

    camera := Camera3D.{position = .{2, 4, 6}, target = .{0, 0.8, 0}, up = .{0, 1, 0}, fovy = 45};
    while !window_should_close() {
        reset_temporary_storage();
        update(*scene, *camera);
        begin_drawing();
        draw(scene, camera);
        end_drawing();
    }
    return "";
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Lights");
    if opened {
        defer close_window();
        set_target_fps(FRAMES_PER_SECOND);
        error = run();
    }
    if error {
        print("%\n", error);
        exit(1);
    }
}
