#import "Basic";
m :: #import "mrknlib";
SDL :: #import "Extensions/SDL3";

label :: "Scroll to zoom";
size :: 2;

Scene :: struct {
    camera: m.Camera3 = .{position = .{0, 0, 5}, target = .{}};
    quad: m.Mesh;
    white, tile: m.Texture;
    copies: [4] m.Mesh_Instance;
    font: m.Font;
    metrics: m.Text_Metrics;
}

draw :: (scene: *Scene) -> string {
    ok, error := m.begin_3d(scene.camera);
    if !ok return error;
    pose := m.Transform3.{offset = .{-2, 0, 0}};
    mint := m.Color.{65, 211, 175, 255};
    if scene.white.id {
        ok, error = m.draw_mesh(scene.quad, texture = scene.white, transform = pose, tint = mint);
    } else {
        ok, error = m.draw_mesh(scene.quad, transform = pose, tint = mint);
    }
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, texture = scene.tile);
    if !ok return error;
    ok, error = m.draw_mesh_instances(scene.quad, instances = scene.copies, texture = scene.tile);
    if !ok return error;
    ok, error = m.end_3d();
    if !ok return error;

    width, _ := m.window_size();
    left := cast(float32) ((width - scene.metrics.width) / 2);
    ok, error = m.draw_text(scene.font, label, .{left, 16}, scale = size);
    if !ok return error;
    return "";
}

show :: (explicit_tile: string) -> string {
    ok, error := m.open_window("Mosaic", 640, 360);
    if !ok return error;
    defer m.close_window();

    scene: Scene;
    vertices := m.Mesh_Vertex.[
        .{.{-0.75,  0.75, 0}, .{0, 0}}, .{.{-0.75, -0.75, 0}, .{0, 1}},
        .{.{ 0.75, -0.75, 0}, .{1, 1}}, .{.{ 0.75,  0.75, 0}, .{1, 0}}
    ];
    indices := u32.[0, 1, 2, 0, 2, 3];
    scene.quad, error = m.create_mesh(vertices, indices);
    if error return error;
    defer m.release_mesh(scene.quad);

    if m.renderer_info().backend == .D3D12 {
        pixel := u8.[255, 255, 255, 255];
        scene.white, error = m.create_texture(1, 1, pixel);
        if error return error;
    }
    defer if scene.white.id m.release_texture(scene.white);

    tile_path: string;
    tile_path, error = m.package_asset_path("tile.bmp", explicit_tile);
    if error return error;
    scene.tile, error = m.load_texture(tile_path);
    if error return error;
    defer m.release_texture(scene.tile);

    font_path: string;
    font_path, error = m.package_asset_path("6x13.bdf");
    if error return error;
    scene.font, error = m.load_font(font_path);
    if error return error;
    defer m.release_font(scene.font);
    scene.metrics, error = m.measure_text(scene.font, label, scale = size);
    if error return error;

    for *copy, i: scene.copies {
        x := 1.6 + cast(float32) (i % 2) * 0.8;
        y := 0.4 - cast(float32) (i / 2) * 0.8;
        copy.transform = .{x_axis = .{0.44, 0, 0}, y_axis = .{0, 0.44, 0}, offset = .{x, y, 0}};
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
