#import "Basic";
#load "scene.jai";

show_images :: (alpha_override: string, patches_override: string) -> string {
    ok, error := m.open_window("Image textures", IMAGE_WINDOW_WIDTH, IMAGE_WINDOW_HEIGHT);
    if !ok return error;
    defer m.close_window();

    scene, load_error := load_image_scene(alpha_override, patches_override);
    if load_error return load_error;
    defer release_image_scene(scene);

    while true {
        reset_temporary_storage();
        m.poll_events();
        if m.window_should_close() || m.key_state(.ESCAPE).pressed break;

        owner, start_error := m.begin_frame(IMAGE_BACKGROUND_LEFT);
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);
        error = draw_image_scene(scene);
        if error return error;
        ok, error = m.end_frame(owner);
        if error return error;
        if !ok sleep_milliseconds(16);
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
