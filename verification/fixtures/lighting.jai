math :: #import "Math";
Win :: #import "Windows";
capture :: #import,dir "lighting";
#load "renderer_check.jai";
#load "mesh_shared.jai";
#load "sunlight.jai";
#load "lighting_scene.jai";

TITLE :: "mrknlib directional mesh checks";
SIZE :: 256;
CAMERA :: m.Camera3D.{target = .{0, 0, -1}, fovy = 90};
MOVED_CAMERA :: m.Camera3D.{position = .{0, 3, 0}, target = .{0, 0, -4}, fovy = 90};
TURNED :: Pose.{x_axis = .{1.6, 0, -1.2}, y_axis = .{0, 0.75, 0}, z_axis = .{0.3, 0, 0.4}, offset = .{0, 0, -10}};
REFLECTED :: Pose.{x_axis = .{-1, 0, 0}, offset = .{0, 0, -4}};
SMALL :: Pose.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{0, 1.8, -4}};
SMALL_LOW :: Pose.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{2, -1.8, -4}};
SMALL_TINT :: m.Color.{80, 180, 220, 255};
WHITE_TEXEL :: u8.[255, 255, 255, 255];
BASE_COLOR :: m.Color.{200, 80, 80, 255};
BANKED_LIGHT :: Sunlight.{direction = .{0, 1, 1}, intensity = 0.75, ambient = 0.25};
SHADOW_LIGHT :: Sunlight.{intensity = 0.7, ambient = 0.3};
SHADOW_TINT :: m.Color.{203, 203, 203, 255};
FAINT_LIGHT :: Sunlight.{direction = .{0, 0, 1.0e-30}, intensity = LIGHT.intensity, ambient = LIGHT.ambient};
WRONG :: m.Color.{255, 0, 255, 255};

marker: u8 = 10;
sun: m.Shader;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

begin :: (light: Sunlight = LIGHT, camera: m.Camera3D = CAMERA) {
    m.poll_input_events();
    w, h := m.get_screen_width(), m.get_screen_height();
    dw, dh := m.get_render_width(), m.get_render_height();
    check(w == SIZE && h == SIZE && dw == w && dh == h, tprint("logical %x% drawable %x%", w, h, dw, dh));
    accept(#code m.begin_drawing());
    accept(#code m.clear_background(DARK));
    accept(#code m.begin_mode_3d(camera));
    accept(#code set_sunlight(sun, light));
}

present :: (out: string, name: string, overlay := false) {
    accept(#code m.end_mode_3d());
    if overlay accept(#code m.draw_rectangle(144, 122, 8, 12, .{19, 255, 160, 255}));
    marker += 1;
    accept(#code m.draw_rectangle(.{SIZE-4, SIZE-4, 4, 4}, .{marker, 93, 221, 255}));
    accept(#code m.end_drawing());
    check(capture.save_frame(TITLE, tprint("%/%.bmp", out, name), SIZE, SIZE, marker), tprint("capture %", name));
}

lit :: (texture: m.Texture2D, tint := m.WHITE) -> m.Material {
    material := showing(texture, tint);
    material.shader = sun;
    return material;
}

draw_lit :: (mesh: m.Mesh, texture: m.Texture2D, pose: Pose, tint := m.WHITE) {
    accept(#code m.draw_mesh(mesh, lit(texture, tint), matrix_of(pose)));
}

draw_scene :: (mesh: m.Mesh, texture: m.Texture2D, grouped: bool) {
    if grouped accept(#code draw_copies(mesh, lit(texture), Mesh_Copy.[.{BASE_POSE, TINT}]));
    else draw_lit(mesh, texture, BASE_POSE, TINT);

    accept(#code m.draw_triangle_3d(.{-3.3, 0.65, -5}, .{-2.95, 0.65, -5}, .{-3.125, 1.75, -5}, .{181, 80, 240, 255}));
    accept(#code m.draw_triangle_3d(.{-1.0625, 0.25, -3.5}, .{-0.875, 0.25, -3.5}, .{-0.96875, 0.5, -3.5}, .{255, 90, 210, 255}));

    if grouped accept(#code draw_copies(mesh, lit(.{}), Mesh_Copy.[.{SMALL, SMALL_TINT}, .{SMALL_LOW, SMALL_TINT}]));
    else {
        draw_lit(mesh, .{}, SMALL, SMALL_TINT);
        draw_lit(mesh, .{}, SMALL_LOW, SMALL_TINT);
    }
}

uneven_surface :: () -> m.Mesh, string {
    vertices := surface();
    for *vertex, i: vertices vertex.normal = vertex.normal * cast(float32) (ifx i % 2 then 1.0e30 else 1.0e-30);
    mesh, error := lit_mesh_from(vertices, INDICES);
    return mesh, error;
}

patch :: (indices: [] u32) -> m.Mesh, string {
    normal := m.Vector3.{0.6, 0, 0.8};
    vertices := V.[
        .{.{-1, -0.5, 0}, .{0, 1}, normal}, .{.{1, -0.5, 0}, .{1, 1}, normal},
        .{.{ 1,  0.5, 0}, .{1, 0}, normal}, .{.{-1, 0.5, 0}, .{0, 0}, normal}
    ];
    mesh, error := lit_mesh_from(vertices, indices);
    return mesh, error;
}

banked :: (x: float32, y: float32, degrees: float32, mirrored: bool) -> Pose {
    angle := degrees * math.PI / 180;
    cosine := math.cos(angle);
    sine := math.sin(angle);
    side: float32 = ifx mirrored then -1 else 1;
    return .{x_axis = .{side * cosine, side * sine, 0}, y_axis = .{-sine, cosine, 0}, offset = .{x, y, -4}};
}

banked_scene :: (texture: m.Texture2D) {
    reversed, error := patch(u32.[0, 2, 1, 0, 3, 2]);
    check(!error, error);
    ordinary:, error = patch(u32.[0, 1, 2, 0, 2, 3]);
    check(!error, error);
    draw_lit(reversed, texture, banked(-2, 1.5, 30, mirrored = true), BASE_COLOR);
    draw_lit(reversed, texture, banked(2, 1.5, -30, mirrored = true), BASE_COLOR);
    draw_lit(ordinary, texture, banked(-2, -1.5, 30, mirrored = true), BASE_COLOR);
    draw_lit(reversed, texture, banked(2, -1.5, -30, mirrored = false), BASE_COLOR);
    check(m.unload_mesh(reversed) && m.unload_mesh(ordinary), "release queued patches");
}

copy_at :: (x: float32, y: float32, tint: m.Color, distance: float32 = 4) -> Mesh_Copy {
    scale := distance / 4;
    return .{.{x_axis = .{0.35 * scale, 0, 0}, y_axis = .{0, 0.35 * scale, 0}, z_axis = .{0, 0, scale},
               offset = .{x * scale, y * scale, -distance}}, tint};
}

interleaved_scene :: (mesh: m.Mesh, texture: m.Texture2D) {
    accept(#code draw_copies(mesh, showing(texture), Mesh_Copy.[
        copy_at(-2, 2.5, .{240, 80, 80, 255}), copy_at(2, 2.5, .{80, 240, 80, 255})]));
    accept(#code draw_copies(mesh, lit(texture), Mesh_Copy.[
        copy_at(-2, 1, .{80, 80, 240, 255}), copy_at(2, 1, .{240, 240, 80, 255})]));
    accept(#code draw_copies(mesh, showing(texture), Mesh_Copy.[copy_at(-2, -0.5, .{80, 240, 240, 255})]));
    accept(#code draw_copies(mesh, lit(texture), Mesh_Copy.[
        copy_at(2, -0.5, .{240, 80, 240, 255}), copy_at(2, 1, WRONG, distance = 5),
        copy_at(-2, -0.5, WRONG, distance = 5)]));
}

lighting :: (out: string) {
    mesh, error := lit_surface();
    check(!error, error);
    texture:, error = m.load_texture_from_image(.{data = TEXEL, width = 1, height = 1});
    check(!error, error);
    opaque:, error = m.load_texture_from_image(.{data = OPAQUE_TEXEL, width = 1, height = 1});
    check(!error, error);
    white:, error = m.load_texture_from_image(.{data = WHITE_TEXEL, width = 1, height = 1});
    check(!error, error);
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    accept(#code m.begin_drawing());
    accept(#code m.clear_background(DARK));
    accept(#code m.begin_mode_3d(CAMERA));
    draw_lit(mesh, .{}, BASE_POSE);
    present(out, "defaults");

    begin();
    draw_scene(mesh, texture, grouped = false);
    present(out, "scalar", overlay = true);
    begin();
    draw_scene(mesh, texture, grouped = true);
    present(out, "grouped", overlay = true);
    begin();
    accept(#code m.draw_mesh(mesh, showing(opaque, TINT), matrix_of(BASE_POSE)));
    present(out, "unlit");

    begin(camera = MOVED_CAMERA);
    draw_lit(mesh, texture, BASE_POSE, TINT);
    present(out, "camera");
    begin();
    draw_lit(mesh, texture, TURNED, TINT);
    present(out, "rotated-scaled");
    begin();
    draw_lit(mesh, texture, REFLECTED, TINT);
    present(out, "reflected");

    begin(BANKED_LIGHT);
    banked_scene(white);
    present(out, "banked");
    begin(SHADOW_LIGHT);
    draw_lit(mesh, white, BASE_POSE, SHADOW_TINT);
    present(out, "shadow");
    begin();
    interleaved_scene(mesh, white);
    present(out, "interleaved");

    uneven:, error = uneven_surface();
    check(!error, error);
    begin(FAINT_LIGHT);
    draw_lit(uneven, white, BASE_POSE, BASE_COLOR);
    present(out, "uneven");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: lighting.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    m.set_config_flags(.WINDOW_RESIZABLE);
    accept(#code m.init_window(SIZE, SIZE, TITLE));
    check(m.set_clip_planes(0.1, 1000), "set clip planes");
    error: string;
    sun, error = load_sunlight();
    check(!error, error);
    lighting(args[1]);
    m.close_window();
    print("PASS % lighting fixture\n", renderer_protocol_backend(DRAWING_RENDERER));
}
