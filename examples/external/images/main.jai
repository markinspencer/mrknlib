#import "Basic";
#load "scene.jai";

show_images :: (alpha_override: string, patches_override: string) -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(IMAGE_WINDOW_WIDTH, IMAGE_WINDOW_HEIGHT, "Image textures");
    if !ok return error;
    defer m.close_window();

    scene, load_error := load_image_scene(alpha_override, patches_override);
    if load_error return load_error;
    defer release_image_scene(scene);

    while !m.window_should_close() {
        reset_temporary_storage();

        ok, error = m.begin_drawing();
        if error return error;
        m.clear_background(IMAGE_BACKGROUND_LEFT);
        error = draw_image_scene(scene);
        if error return error;
        ok, error = m.end_drawing();
        if error return error;
    }
    return "";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count > 3 {
        print("Usage: main.exe [alpha-file [patches-file]]\n");
        exit(1);
    }
    alpha := ifx args.count > 1 then args[1] else "";
    patches := ifx args.count > 2 then args[2] else "";
    error := show_images(alpha, patches);
    if error {
        print("%\n", error);
        exit(1);
    }
}
