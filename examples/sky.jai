#import "Basic";
#import "Math";
#import "mrknlib";

SCREEN_WIDTH :: 960;
SCREEN_HEIGHT :: 600;
SIDE_PIXELS :: 256;
SUN :: Vector3.{0.72, 0.32, 0.62};
MIRROR_COLORS :: Color.[WHITE, .{255, 214, 140, 255}, .{190, 220, 255, 255}];

SKY_VERTEX :: #string GLSL
#version 330
in vec3 vertexPosition;
uniform mat4 mvp;
uniform mat4 matModel;
out vec3 direction;
void main()
{
    direction = mat3(matModel)*vertexPosition;
    gl_Position = (mvp*vec4(vertexPosition, 1.0)).xyww;
}
GLSL

SKY_FRAGMENT :: #string GLSL
#version 330
in vec3 direction;
uniform samplerCube sky;
out vec4 finalColor;
void main() { finalColor = texture(sky, direction); }
GLSL

MIRROR_VERTEX :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec3 vertexNormal;
uniform mat4 mvp;
uniform mat4 matModel;
uniform mat4 matNormal;
out vec3 position;
out vec3 normal;
void main()
{
    position = (matModel*vec4(vertexPosition, 1.0)).xyz;
    normal = mat3(matNormal)*vertexNormal;
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

MIRROR_FRAGMENT :: #string GLSL
#version 330
in vec3 position;
in vec3 normal;
uniform samplerCube sky;
uniform vec3 viewer;
uniform vec4 colDiffuse;
out vec4 finalColor;
void main()
{
    vec3 reflected = reflect(position - viewer, normalize(normal));
    finalColor = texture(sky, reflected)*colDiffuse;
}
GLSL

Side :: struct {
    towards, right, down: Vector3;
}

SIDES :: Side.[
    .{.{1, 0, 0}, .{0, 0, -1}, .{0, -1, 0}},
    .{.{-1, 0, 0}, .{0, 0, 1}, .{0, -1, 0}},
    .{.{0, 1, 0}, .{1, 0, 0}, .{0, 0, 1}},
    .{.{0, -1, 0}, .{1, 0, 0}, .{0, 0, -1}},
    .{.{0, 0, 1}, .{1, 0, 0}, .{0, -1, 0}},
    .{.{0, 0, -1}, .{-1, 0, 0}, .{0, -1, 0}}
];

Scene :: struct {
    cubemap: TextureCubemap;
    box: Model;
    mirror: Shader;
    mirrors: [3] Model;
}

mix_colors :: (from: Color, to: Color, amount: float32) -> Color {
    return color_lerp(from, to, clamp(amount, 0, 1));
}

sky_color :: (direction: Vector3, clouds: Image) -> Color {
    if direction.y < 0 return mix_colors(.{176, 196, 200, 255}, .{58, 84, 92, 255}, -4 * direction.y);
    color := mix_colors(.{206, 226, 240, 255}, .{38, 92, 178, 255}, 1.6 * direction.y);
    x := cast(s64) (24 * direction.x / (direction.y + 0.12)) + clouds.width / 2;
    y := cast(s64) (24 * direction.z / (direction.y + 0.12)) + clouds.height / 2;
    thickness := (get_image_color(clouds, x, y).r - 120.0) / 90;
    color = mix_colors(color, WHITE, min(thickness, 0.8) * min(8 * direction.y, 1));
    towards_sun := dot(direction, normalize(SUN));
    disc, glow := 1500 * (towards_sun - 0.9985), 0.6 * pow(max(towards_sun, 0), 60);
    return mix_colors(color, .{255, 250, 225, 255}, max(disc, glow));
}

paint_sky :: () -> Image {
    clouds := gen_image_perlin_noise(420, 420, 20, 30, 14);
    defer unload_image(clouds);
    image_blur_gaussian(*clouds, 2);
    line := gen_image_color(SIDES.count * SIDE_PIXELS, SIDE_PIXELS, BLACK);
    for side, number: SIDES for y: 0..SIDE_PIXELS - 1 for x: 0..SIDE_PIXELS - 1 {
        across := 2 * (x + 0.5) / SIDE_PIXELS - 1;
        below := 2 * (y + 0.5) / SIDE_PIXELS - 1;
        direction := normalize(side.towards + side.right * across + side.down * below);
        image_draw_pixel(*line, number * SIDE_PIXELS + x, y, sky_color(direction, clouds));
    }
    return line;
}

load_sky :: (scene: *Scene) -> error: string {
    picture := paint_sky();
    defer unload_image(picture);
    error: string;
    scene.cubemap, error = load_texture_cubemap(picture, .LINE_HORIZONTAL);
    if error return error;
    shader:, error = load_shader_from_memory(SKY_VERTEX, SKY_FRAGMENT);
    if error return error;
    set_shader_value_texture(shader, get_shader_location(shader, "sky"), scene.cubemap);
    scene.box = load_model_from_mesh(gen_mesh_cube(1, 1, 1));
    scene.box.materials[0].shader = shader;
    return "";
}

load_mirrors :: (scene: *Scene) -> error: string {
    error: string;
    scene.mirror, error = load_shader_from_memory(MIRROR_VERTEX, MIRROR_FRAGMENT);
    if error return error;
    set_shader_value_texture(scene.mirror, get_shader_location(scene.mirror, "sky"), scene.cubemap);
    scene.mirrors[0] = load_model_from_mesh(gen_mesh_sphere(0.9, 48, 64));
    scene.mirrors[1] = load_model_from_mesh(gen_mesh_torus(0.4, 1.6, 48, 64));
    scene.mirrors[2] = load_model_from_mesh(gen_mesh_knot(0.8, 1.4, 32, 128));
    for scene.mirrors it.materials[0].shader = scene.mirror;
    return "";
}

unload_scene :: (scene: Scene) {
    unload_shader(scene.box.materials[0].shader);
    unload_shader(scene.mirror);
    unload_model(scene.box);
    for scene.mirrors unload_model(it);
    unload_texture(scene.cubemap);
}

draw :: (scene: Scene, camera: Camera3D, angle: float32) {
    clear_background(BLACK);
    begin_mode_3d(camera);
    for scene.mirrors {
        place := Vector3.{2.4 * (it_index - 1), 1, 0};
        draw_model(it, place, .{0.3, 1, 0}, ifx it_index then angle else 0, .{1, 1, 1}, MIRROR_COLORS[it_index]);
    }
    draw_grid(20, 1);
    draw_model(scene.box, camera.position, .{0, 1, 0}, 0, .{-1, -1, -1});
    end_mode_3d();
    draw_text("Space stops the camera, the wheel moves it closer", 10, 10, 20, DARKBLUE);
}

run :: () -> error: string {
    scene: Scene;
    error := load_sky(*scene);
    if !error error = load_mirrors(*scene);
    if error return error;
    defer unload_scene(scene);

    camera := Camera3D.{position = .{-3.6, 1.6, -5}, target = .{0, 1.1, 0}, up = .{0, 1, 0}, fovy = 50};
    turning := true;
    while !window_should_close() {
        reset_temporary_storage();
        if is_key_pressed(.SPACE) turning = !turning;
        if turning update_camera(*camera, .ORBITAL);
        set_shader_value(scene.mirror, get_shader_location(scene.mirror, "viewer"), camera.position);
        begin_drawing();
        draw(scene, camera, xx (20 * get_time()));
        end_drawing();
    }
    return "";
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Sky");
    if opened {
        defer close_window();
        set_target_fps(60);
        error = run();
    }
    if error {
        print("%\n", error);
        exit(1);
    }
}
