#import "Basic";
m :: #import "mrknlib";
Math :: #import "Math";
#load "geometry.jai";

TITLE :: "Signal Ridge";
BACKGROUND :: m.Color.{16, 23, 35, 255};
PANEL :: m.Color.{28, 40, 57, 255};
BACKPLATE :: m.Color.{37, 55, 74, 255};
HELP :: "Arrows orbit   W/S zoom   Home reset   F filter   L light   R recovery   Esc quit";

Recovery :: enum { NORMAL; REJECT_NEXT; WAITING; RECOVERED; }

Orbit :: struct {
    yaw: float32;
    pitch: float32 = 0.12;
    distance: float32 = 6.8;
}

Scene :: struct {
    ridge: m.Lit_Mesh;
    quad: m.Mesh;
    patches, checker, indicator: m.Texture;
    copies: [24] m.Mesh_Instance;
    orbit: Orbit;
    phase: float32;
    filter: m.Texture_Filter = .TRILINEAR;
    light_from_left: bool = true;
    recovery: Recovery;
}

axis :: (positive: m.Key, negative: m.Key) -> float32 {
    return cast(float32) m.key_state(positive).held - cast(float32) m.key_state(negative).held;
}

update :: (scene: *Scene) {
    dt := cast(float32) min(m.frame_time(), 0.05);
    scene.phase += dt;
    if scene.phase >= 4 scene.phase -= 4;
    scene.orbit.yaw = clamp(scene.orbit.yaw + axis(.RIGHT, .LEFT) * dt, -0.65, 0.65);
    scene.orbit.pitch = clamp(scene.orbit.pitch + axis(.UP, .DOWN) * dt, -0.3, 0.55);
    scene.orbit.distance = clamp(scene.orbit.distance + axis(.S, .W) * 4 * dt, 4.0, 10.0);
    if m.key_state(.HOME).pressed scene.orbit = .{};
    if m.key_state(.F).pressed {
        scene.filter = ifx scene.filter == .TRILINEAR then .NEAREST else .TRILINEAR;
        if scene.recovery == .RECOVERED scene.recovery = .NORMAL;
    }
    if m.key_state(.L).pressed scene.light_from_left = !scene.light_from_left;
    if m.key_state(.R).pressed && scene.recovery != .REJECT_NEXT {
        scene.recovery = ifx scene.recovery == .WAITING then .RECOVERED else .REJECT_NEXT;
    }
}

camera_at :: (orbit: Orbit) -> m.Camera3 {
    horizontal := orbit.distance * Math.cos(orbit.pitch);
    return .{
        position = .{horizontal * Math.sin(orbit.yaw), orbit.distance * Math.sin(orbit.pitch),
                     horizontal * Math.cos(orbit.yaw)},
        target = .{},
        fov_y = 0.82
    };
}

draw_ridge :: (scene: *Scene) -> string {
    if scene.recovery == .WAITING return "";

    reject := scene.recovery == .REJECT_NEXT;
    tint := m.WHITE;
    if reject tint.alpha = 128;
    light_x: float32 = ifx scene.light_from_left then -1.0 else 1.0;
    light := m.Directional_Light.{direction = .{light_x, 0.20, 0.70}, intensity = 0.78, ambient = 0.22};
    pose := m.Transform3.{x_axis = .{1.5, 0, 0}, y_axis = .{0, 0.88, 0},
                         z_axis = .{0, 0, 0.75}, offset = .{-1.65, 0.18, 0}};
    jpeg_filter := ifx scene.filter == .NEAREST then m.Texture_Filter.NEAREST else .LINEAR;
    ok, error := m.draw_lit_mesh(scene.ridge, texture = scene.patches, lighting = light,
                                  transform = pose, filter = jpeg_filter, tint = tint);
    if !reject return error;
    if ok || !error return "Expected the translucent mesh tint to be rejected.";
    print("%\n", error);
    scene.recovery = .WAITING;
    return "";
}

draw_scene :: (scene: *Scene) -> string {
    ok, error := m.begin_3d(camera_at(scene.orbit));
    if !ok return error;
    error = draw_ridge(scene);
    if error return error;
    ok, error = m.draw_mesh_instances(scene.quad, texture = scene.checker,
                                      instances = scene.copies, filter = scene.filter);
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, transform = panel_at(-1.65, 0.18, -0.20, 1.95, 1.52),
                            tint = BACKPLATE);
    if !ok return error;
    ok, error = m.draw_mesh(scene.quad, transform = panel_at(-1.65, -0.78, 0.90, 1.12, 0.07),
                            tint = m.SKYBLUE);
    if !ok return error;
    ok, error = m.end_3d();
    if !ok return error;
    return draw_overlay(scene);
}

draw_overlay :: (scene: *Scene) -> string {
    width, height := m.window_size();
    filter := ifx scene.filter == .TRILINEAR then "Trilinear" else "Nearest";
    label := tprint("%  |  % FPS", filter, m.fps());
    color := m.SKYBLUE;
    if scene.recovery == .WAITING {
        label = "Draw rejected - press R to retry";
        color = m.ORANGE;
    }
    if scene.recovery == .RECOVERED {
        label = "Draw recovered";
        color = m.RAYWHITE;
    }
    metrics, error := m.measure_default_text(label, scale = 2);
    if error return error;
    left := width - metrics.width - 16;
    compact := left < 240;

    ok: bool;
    header_height: float32 = ifx compact then 88 else 68;
    ok, error = m.draw_rectangle(0, 0, cast(float32) width, header_height, PANEL);
    if !ok return error;
    ok, error = m.draw_default_text(TITLE, .{16, 19}, scale = 3, tint = m.RAYWHITE);
    if !ok return error;
    label_at := ifx compact then m.Vec2.{16, 51} else .{cast(float32) left, 23};
    ok, error = m.draw_default_text(label, label_at, scale = 2, tint = color);
    if !ok return error;

    footer := cast(float32) height - 48;
    ok, error = m.draw_rectangle(0, footer, cast(float32) width, 48, PANEL);
    if !ok return error;
    ok, error = m.draw_default_text(HELP, .{16, footer + 12}, tint = m.LIGHTGRAY);
    if !ok return error;
    x := 16 + scene.phase * 0.25 * max(0.0, cast(float32) width - 44);
    ok, error = m.draw_sprite(scene.indicator, .{x, footer + 33}, scale = .{4, 4});
    return error;
}

show :: () -> string {
    ok, error := m.open_window(TITLE, 900, 540);
    if !ok return error;
    defer m.close_window();

    scene: Scene;
    scene.ridge, error = m.create_lit_mesh(RIDGE, RIDGE_INDICES);
    if error return error;
    defer m.release_lit_mesh(scene.ridge);
    scene.quad, error = m.create_mesh(QUAD, QUAD_INDICES);
    if error return error;
    defer m.release_mesh(scene.quad);

    path: string;
    path, error = m.package_asset_path("patches.jpg");
    if error return error;
    scene.patches, error = m.load_texture(path);
    if error return error;
    defer m.release_texture(scene.patches);
    path, error = m.package_asset_path("alpha.png");
    if error return error;
    scene.indicator, error = m.load_texture(path);
    if error return error;
    defer m.release_texture(scene.indicator);
    scene.checker, error = create_checker();
    if error return error;
    defer m.release_texture(scene.checker);

    for *copy, i: scene.copies {
        column := cast(float32) (i % 6);
        row := cast(float32) (i / 6);
        x := 0.70 + column * 0.60 + column * column * 0.055;
        copy.transform = panel_at(x, 1.10 - row * 0.68,
                                  -column * 0.54, 0.26, 0.26);
    }

    info := m.renderer_info();
    print("% | % | % | %x%\n", info.backend, info.device_name, info.format, info.width, info.height);
    m.set_target_fps(60);
    while !m.window_should_close() {
        reset_temporary_storage();
        _, frame_error := m.draw_frame(BACKGROUND, #code {
            if m.key_state(.ESCAPE).pressed break;
            update(*scene);
            draw_error := draw_scene(*scene);
            if draw_error return draw_error;
        });
        if frame_error return frame_error;
    }
    return "";
}

main :: () {
    error := show();
    if error {
        print("%\n", error);
        exit(1);
    }
}
