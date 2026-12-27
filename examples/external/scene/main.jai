#import "Basic";
m :: #import "mrknlib";
SDL :: #import "Extensions/SDL3";

label :: "Scroll to zoom";
size :: 2;

Scene :: struct {
    camera: m.Camera3D = .{position = .{0, 0, 5}, fovy = 60};
    quad: m.Mesh;
    plain, tiled: m.Material;
    copies: [4] m.Matrix;
    font: m.Font;
    label_width: s32;
}

draw :: (scene: *Scene) -> string {
    ok, error := m.begin_mode_3d(scene.camera);
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, scene.plain, m.matrix_translate(-2, 0, 0));
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, scene.tiled, m.matrix_identity());
    if !ok return error;
    ok, error = m.draw_mesh_instanced(scene.quad, scene.tiled, scene.copies);
    if !ok return error;
    ok, error = m.end_mode_3d();
    if !ok return error;

    width := m.get_screen_width();
    left := cast(float32) ((width - scene.label_width) / 2);
    ok, error = m.draw_text(scene.font, label, .{left, 16}, xx (scene.font.base_size * size), 0, m.WHITE);
    if !ok return error;
    return "";
}

show :: (explicit_tile: string) -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(640, 360, "Mosaic");
    if !ok return error;
    defer m.close_window();

    scene: Scene;
    scene.quad = .{
        vertex_count = 4, triangle_count = 2, indices = u32.[0, 1, 2, 0, 2, 3],
        vertices = float32.[-0.75, 0.75, 0, -0.75, -0.75, 0, 0.75, -0.75, 0, 0.75, 0.75, 0],
        texcoords = float32.[0, 0, 0, 1, 1, 1, 1, 0]
    };
    ok, error = m.upload_mesh(*scene.quad, dynamic = false);
    if !ok return error;
    defer m.unload_mesh(scene.quad);

    tile_path: string;
    tile_path, error = m.package_asset_path("tile.bmp", explicit_tile);
    if error return error;
    tile:, error = m.load_texture(tile_path);
    if error return error;
    scene.tiled = m.load_material_default();
    defer m.unload_material(scene.tiled);
    ok, error = m.set_material_texture(*scene.tiled, .DIFFUSE, tile);
    if !ok return error;
    scene.plain = m.load_material_default();
    defer m.unload_material(scene.plain);
    scene.plain.maps[m.MaterialMapIndex.DIFFUSE].color = .{65, 211, 175, 255};

    font_path: string;
    font_path, error = m.package_asset_path("6x13.bdf");
    if error return error;
    scene.font, error = m.load_font(font_path);
    if error return error;
    defer m.unload_font(scene.font);
    scene.label_width = xx m.measure_text(scene.font, label, xx (scene.font.base_size * size), 0).x;

    for *copy, i: scene.copies {
        x := 1.6 + cast(float32) (i % 2) * 0.8;
        y := 0.4 - cast(float32) (i / 2) * 0.8;
        copy.* = m.matrix_multiply(m.matrix_scale(0.44, 0.44, 1), m.matrix_translate(x, y, 0));
    }
    while true {
        reset_temporary_storage();
        event: SDL.SDL_Event;
        while SDL.SDL_PollEvent(*event) {
            if event.type == SDL.SDL_EVENT_QUIT || event.type == SDL.SDL_EVENT_WINDOW_CLOSE_REQUESTED return "";
            if event.type == SDL.SDL_EVENT_KEY_DOWN && event.key.scancode == .ESCAPE return "";
            if event.type == SDL.SDL_EVENT_MOUSE_WHEEL {
                scene.camera.position.z = clamp(scene.camera.position.z - event.wheel.y, 3.0, 8.0);
            }
        }

        owner, start_error := m.begin_frame(.{17, 24, 39, 255});
        if owner.status == .FAILED return start_error;
        if owner.status == .SKIPPED {
            sleep_milliseconds(16);
            continue;
        }
        defer m.cancel_frame(owner);
        error = draw(*scene);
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
    tile := ifx args.count > 1 then args[1] else "";
    error := show(tile);
    if error {
        print("%\n", error);
        exit(1);
    }
}
