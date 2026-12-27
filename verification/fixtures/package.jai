#import "Basic";
#import "String";
m :: #import "mrknlib";
effects :: #import "mrknlib/effects";
capture :: #import,dir "capture";

title :: "mrknlib package check";
width :: 192;
height :: 96;
sprite_color: [3] u8 = .[45, 176, 127];

expected_rgb :: (x: s64, y: s64) -> [3] u8 {
    if y < 16 || y >= 80 return .[17, 24, 39];
    if x >= 8 && x < 56 return .[240, 168, 96];
    if x >= 72 && x < 120 return .[96, 168, 240];
    if x >= 136 && x < 184 return sprite_color;
    return .[17, 24, 39];
}

render :: (renderer: m.RendererBackend, image_file: string, explicit_image: string) -> string {
    path, error := m.package_asset_path("tile.bmp", explicit_image);
    if error return error;

    ok: bool;
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error = m.init_window(width, height, title);
    if !ok return error;
    defer m.close_window();

    tile: m.Texture2D;
    tile, error = m.load_texture(path);
    if error return error;
    defer m.unload_texture(tile);

    m.poll_input_events();
    owner, start_error := m.begin_frame(.{17, 24, 39, 255});
    if owner.status != .READY return tprint("begin_frame failed: %", start_error);
    defer m.cancel_frame(owner);

    m.draw_rectangle(8, 16, 48, 64, .{240, 168, 96, 255});
    ok, error = effects.begin_effect(.[1, 0.5, 0.25, 1]);
    if !ok return error;
    m.draw_rectangle(72, 16, 48, 64, .{240, 168, 96, 255});
    ok, error = effects.end_effect();
    if !ok return error;
    ok, error = m.draw_texture(tile, .{0, 0, xx tile.width, xx tile.height}, .{136, 16, xx (48 * tile.width), xx (64 * tile.height)}, .{}, 0);
    if !ok return error;
    _, error, ok = m.end_frame(owner);
    if !ok return tprint("end_frame failed: %", error);

    info := m.renderer_info();
    description := m.renderer_description(info);
    print("Renderer %\n", description);
    if !info.active || info.backend != renderer return tprint("Expected % renderer, got %.", renderer, description);
    if !capture.check_image(title, image_file, width, height, expected_rgb) return "Package pixel mismatch.";
    return "";
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    if args.count != 3 && args.count != 4 {
        print("Usage: main.exe <vulkan|d3d12> <capture.bmp> [explicit image path]\n");
        exit(1);
    }
    renderer: m.RendererBackend;
    if args[1] == "vulkan" renderer = .VULKAN;
    else if args[1] == "d3d12" renderer = .D3D12;
    else {
        print("Expected vulkan or d3d12.\n");
        exit(1);
    }
    explicit := ifx args.count == 4 then args[3] else "";
    if explicit sprite_color = .[84, 91, 204];
    cwd := get_working_directory();
    error := render(renderer, args[2], explicit);
    if get_working_directory() != cwd {
        print("FAIL working directory changed from %\n", cwd);
        exit(1);
    }
    print("Working directory %\n", cwd);
    if error {
        print("FAIL %\n", error);
        exit(1);
    }
    print("PASS package\n");
}
