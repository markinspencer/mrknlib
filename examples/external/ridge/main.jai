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
    ridge, quad: m.Mesh;
    indicator: m.Texture2D;
    facets, pattern, plain: m.Material;
    light_direction: int;
    copies: [24] m.Matrix;
    orbit: Orbit;
    phase: float32;
    filter: m.TextureFilter = .TRILINEAR;
    light_from_left: bool = true;
    recovery: Recovery;
}

axis :: (positive: m.KeyboardKey, negative: m.KeyboardKey) -> float32 {
    return cast(float32) m.is_key_down(positive) - cast(float32) m.is_key_down(negative);
}

update :: (scene: *Scene) {
    dt := cast(float32) min(m.get_frame_time(), 0.05);
    scene.phase += dt;
    if scene.phase >= 4 scene.phase -= 4;
    scene.orbit.yaw = clamp(scene.orbit.yaw + axis(.RIGHT, .LEFT) * dt, -0.65, 0.65);
    scene.orbit.pitch = clamp(scene.orbit.pitch + axis(.UP, .DOWN) * dt, -0.3, 0.55);
    scene.orbit.distance = clamp(scene.orbit.distance + axis(.S, .W) * 4 * dt, 4.0, 10.0);
    if m.is_key_pressed(.HOME) scene.orbit = .{};
    if m.is_key_pressed(.F) {
        scene.filter = ifx scene.filter == .TRILINEAR then .POINT else .TRILINEAR;
        m.set_texture_filter(diffuse(scene.pattern).texture, scene.filter);
        m.set_texture_filter(diffuse(scene.facets).texture, ifx scene.filter == .POINT then .POINT else .BILINEAR);
        if scene.recovery == .RECOVERED scene.recovery = .NORMAL;
    }
    if m.is_key_pressed(.L) scene.light_from_left = !scene.light_from_left;
    if m.is_key_pressed(.R) && scene.recovery != .REJECT_NEXT {
        scene.recovery = ifx scene.recovery == .WAITING then .RECOVERED else .REJECT_NEXT;
    }
}

camera_at :: (orbit: Orbit) -> m.Camera3D {
    horizontal := orbit.distance * Math.cos(orbit.pitch);
    return .{
        position = .{horizontal * Math.sin(orbit.yaw), orbit.distance * Math.sin(orbit.pitch),
                     horizontal * Math.cos(orbit.yaw)},
        fovy = 0.82 * m.RAD2DEG
    };
}

diffuse :: (material: m.Material) -> *m.MaterialMap {
    return *material.maps[m.MaterialMapIndex.DIFFUSE];
}

draw_panel :: (scene: *Scene, color: m.Color, transform: m.Matrix) -> bool, string {
    diffuse(scene.plain).color = color;
    ok, error := m.draw_mesh(scene.quad, scene.plain, transform);
    return ok, error;
}

draw_ridge :: (scene: *Scene) -> string {
    if scene.recovery == .WAITING return "";

    light_x: float32 = ifx scene.light_from_left then -1.0 else 1.0;
    ok, error := m.set_shader_value(scene.facets.shader, scene.light_direction, m.Vector3.{light_x, 0.20, 0.70});
    if !ok return error;
    reject := scene.recovery == .REJECT_NEXT;
    width: float32 = ifx reject then Math.FLOAT32_INFINITY else 1.5;
    pose := m.matrix_multiply(m.matrix_scale(width, 0.88, 0.75), m.matrix_translate(-1.65, 0.18, 0));
    ok, error = m.draw_mesh(scene.ridge, scene.facets, pose);
    if !reject return error;
    if ok || !error return "Expected the infinite width to be rejected.";
    print("%\n", error);
    scene.recovery = .WAITING;
    return "";
}

draw_scene :: (scene: *Scene) -> string {
    ok, error := m.begin_mode_3d(camera_at(scene.orbit));
    if !ok return error;
    error = draw_ridge(scene);
    if error return error;
    ok, error = m.draw_mesh_instanced(scene.quad, scene.pattern, scene.copies);
    if !ok return error;
    ok, error = draw_panel(scene, BACKPLATE, panel_at(-1.65, 0.18, -0.20, 1.95, 1.52));
    if !ok return error;
    ok, error = draw_panel(scene, m.SKYBLUE, panel_at(-1.65, -0.78, 0.90, 1.12, 0.07));
    if !ok return error;
    ok, error = m.end_mode_3d();
    if !ok return error;
    return draw_overlay(scene);
}

draw_overlay :: (scene: *Scene) -> string {
    width, height := m.get_screen_width(), m.get_screen_height();
    filter := ifx scene.filter == .TRILINEAR then "Trilinear" else "Nearest";
    label := tprint("%  |  % FPS", filter, m.get_fps());
    color := m.SKYBLUE;
    if scene.recovery == .WAITING {
        label = "Draw rejected - press R to retry";
        color = m.ORANGE;
    }
    if scene.recovery == .RECOVERED {
        label = "Draw recovered";
        color = m.RAYWHITE;
    }
    left := width - m.measure_text(label, 20) - 16;
    compact := left < 240;

    header_height: float32 = ifx compact then 88 else 68;
    ok, error := m.draw_rectangle(.{0, 0, cast(float32) width, header_height}, PANEL);
    if !ok return error;
    ok, error = m.draw_text(TITLE, 16, 20, 30, m.RAYWHITE);
    if !ok return error;
    label_y: s32 = 25;
    if compact left, label_y = 16, 52;
    ok, error = m.draw_text(label, left, label_y, 20, color);
    if !ok return error;

    footer := cast(float32) height - 48;
    ok, error = m.draw_rectangle(.{0, footer, cast(float32) width, 48}, PANEL);
    if !ok return error;
    ok, error = m.draw_text(HELP, 16, height - 36, 10, m.LIGHTGRAY);
    if !ok return error;
    x := 16 + scene.phase * 0.25 * max(0.0, cast(float32) width - 44);
    ok, error = m.draw_texture(scene.indicator, .{x, footer + 33}, 0, 4);
    return error;
}

load_sunlight :: (scene: *Scene) -> string {
    vertex_stage, error := m.package_asset_path("sun.vs");
    if error return error;
    fragment_stage:, error = m.package_asset_path("sun.fs");
    if error return error;
    sun:, error = m.load_shader(vertex_stage, fragment_stage);
    if error return error;
    scene.facets.shader = sun;
    scene.light_direction = m.get_shader_location(sun, "direction");
    ok:, error = m.set_shader_value(sun, m.get_shader_location(sun, "intensity"), 0.78);
    if !ok return error;
    ok, error = m.set_shader_value(sun, m.get_shader_location(sun, "ambient"), 0.22);
    return error;
}

show :: () -> string {
    m.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := m.init_window(900, 540, TITLE);
    if !ok return error;
    defer m.close_window();

    scene: Scene;
    scene.ridge = RIDGE;
    ok, error = m.upload_mesh(*scene.ridge, dynamic = false);
    if !ok return error;
    defer m.unload_mesh(scene.ridge);
    scene.quad = QUAD;
    ok, error = m.upload_mesh(*scene.quad, dynamic = false);
    if !ok return error;
    defer m.unload_mesh(scene.quad);

    path: string;
    path, error = m.package_asset_path("patches.jpg");
    if error return error;
    patches:, error = m.load_texture(path);
    if error return error;
    scene.facets = m.load_material_default();
    defer m.unload_material(scene.facets);
    ok, error = m.set_material_texture(*scene.facets, .DIFFUSE, patches);
    if !ok return error;
    ok, error = m.set_texture_wrap(patches, .CLAMP);
    if !ok return error;
    ok, error = m.set_texture_filter(patches, .BILINEAR);
    if !ok return error;
    error = load_sunlight(*scene);
    if error return error;
    path, error = m.package_asset_path("alpha.png");
    if error return error;
    scene.indicator, error = m.load_texture(path);
    if error return error;
    defer m.unload_texture(scene.indicator);
    scene.plain = m.load_material_default();
    defer m.unload_material(scene.plain);
    scene.pattern = m.load_material_default();
    defer m.unload_material(scene.pattern);
    checker:, error = create_checker();
    if error return error;
    ok, error = m.set_material_texture(*scene.pattern, .DIFFUSE, checker);
    if !ok return error;
    ok, error = m.set_texture_wrap(checker, .CLAMP);
    if !ok return error;

    for *copy, i: scene.copies {
        column := cast(float32) (i % 6);
        row := cast(float32) (i / 6);
        x := 0.70 + column * 0.60 + column * column * 0.055;
        copy.* = panel_at(x, 1.10 - row * 0.68,
                         -column * 0.54, 0.26, 0.26);
    }

    info := m.renderer_info();
    print("% | % | % | %x%\n", info.backend, info.device_name, info.format, info.width, info.height);
    m.set_target_fps(60);
    while !m.window_should_close() {
        reset_temporary_storage();
        _, frame_error := m.draw_frame(BACKGROUND, #code {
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
