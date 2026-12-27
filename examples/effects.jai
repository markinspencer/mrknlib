#import "Basic";
#import "mrknlib";

TINT :: #string GLSL
#version 330
in vec4 fragColor;
out vec4 finalColor;
uniform vec4 tint;
void main() { finalColor = fragColor*tint; }
GLSL

ORANGE_LIGHT :: Vector4.{1, 0.5, 0.25, 1};
GREEN_LIGHT :: Vector4.{0.25, 1, 1, 1};
PEACH :: Color.{240, 168, 96, 255};

main :: () {
    set_config_flags(.WINDOW_RESIZABLE);
    _, error := init_window(480, 200, "mrknlib effects");
    shader: Shader;
    if !error shader, error = load_shader_from_memory("", TINT);
    if error {
        print("%\n", error);
        close_window();
        exit(1);
    }
    tint := get_shader_location(shader, "tint");
    green := false;

    while !window_should_close() {
        reset_temporary_storage();
        if is_key_pressed(.SPACE) green = !green;
        set_shader_value(shader, tint, ifx green then GREEN_LIGHT else ORANGE_LIGHT);

        begin_drawing();
        clear_background(.{17, 24, 39, 255});
        draw_circle(.{88, 100}, 60, PEACH);
        begin_shader_mode(shader);
        draw_circle(.{240, 100}, 60, PEACH);
        end_shader_mode();
        draw_circle(.{392, 100}, 60, PEACH);
        end_drawing();
    }

    unload_shader(shader);
    close_window();
}
