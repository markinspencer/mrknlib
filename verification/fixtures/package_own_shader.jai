#import "Basic";
#import "mrknlib";
capture :: #import,dir "capture";

TITLE :: "mrknlib own shader package check";
WIDTH :: 192;
HEIGHT :: 96;

SWAP :: #string GLSL
#version 330
in vec4 fragColor;
out vec4 finalColor;
void main() { finalColor = fragColor.bgra; }
GLSL

expected_rgb :: (x: s64, y: s64) -> [3] u8 {
    return ifx x < WIDTH / 2 then u8.[50, 100, 200] else .[200, 100, 50];
}

render :: (image_file: string) -> error: string {
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    if !ok return error;
    defer close_window();

    shader:, error = load_shader_from_memory("", SWAP);
    if error return error;
    defer unload_shader(shader);

    ok, error = begin_drawing();
    if !ok return error;
    clear_background(.{200, 100, 50, 255});
    begin_shader_mode(shader);
    draw_rectangle(0, 0, WIDTH / 2, HEIGHT, .{200, 100, 50, 255});
    end_shader_mode();
    ok, error = end_drawing();
    if !ok return error;
    return ifx capture.check_image(TITLE, image_file, WIDTH, HEIGHT, expected_rgb) then "" else "Package pixel mismatch.";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count != 2 {
        print("Usage: main.exe <capture.bmp>\n");
        exit(1);
    }
    error := render(args[1]);
    if error {
        print("FAIL %\n", error);
        exit(1);
    }
    print("PASS package with an own shader\n");
}
