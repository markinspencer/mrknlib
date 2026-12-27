#import "String";
Win :: #import "Windows";
math :: #import "Math";
capture :: #import,dir "lighting";
#load "renderer_check.jai";
#load "mesh_shared.jai";
#load "lighting_scene.jai";

TITLE :: "mrknlib directional mesh checks";
SIZE :: 256;
CAMERA :: m.Camera3D.{target = .{0, 0, -1}, fovy = 90};
MOVED_CAMERA :: m.Camera3D.{position = .{0, 3, 0}, target = .{0, 0, -4}, fovy = 90};
TURNED :: m.Transform3.{x_axis = .{1.6, 0, -1.2}, y_axis = .{0, 0.75, 0}, z_axis = .{0.3, 0, 0.4},
                        offset = .{0, 0, -10}};
REFLECTED :: m.Transform3.{x_axis = .{-1, 0, 0}, offset = .{0, 0, -4}};
SMALL :: m.Transform3.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{0, 1.8, -4}};
SMALL_LOW :: m.Transform3.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{2, -1.8, -4}};
OFFSCREEN :: m.Mesh_Instance.{transform = .{offset = .{100, 0, -4}}};
SMALL_TINT :: m.Color.{80, 180, 220, 255};
WHITE_TEXEL :: u8.[255, 255, 255, 255];
BASE_COLOR :: m.Color.{200, 80, 80, 255};
BANKED_LIGHT :: m.Directional_Light.{direction = .{0, 1, 1}, intensity = 0.75, ambient = 0.25};
SHADOW_LIGHT :: m.Directional_Light.{intensity = 0.7, ambient = 0.3};
SHADOW_TINT :: m.Color.{203, 203, 203, 255};
WRONG :: m.Color.{255, 0, 255, 255};

Draw_Mode :: enum { SCALAR; GROUPED; CULLED; }
marker: u8 = 10;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    m.close_window();
    exit(1);
}

checked :: (ok: bool, error: string) {
    check(ok && !error, error);
}

rejected :: (ok: bool, error: string, words: string) {
    check(!ok && contains(error, words), tprint("expected rejection %, received %", words, error));
    print("Rejected %\n", error);
}

begin :: (camera: m.Camera3D = CAMERA) -> m.FrameOwner {
    m.poll_input_events();
    w, h := m.get_screen_width(), m.get_screen_height();
    dw, dh := m.get_render_width(), m.get_render_height();
    check(w == SIZE && h == SIZE && dw == w && dh == h, tprint("logical %x% drawable %x%", w, h, dw, dh));
    owner, error := m.begin_frame(DARK);
    check(owner.status == .READY && !error, error);
    {
        ok, error := m.begin_mode_3d(camera);
        checked(ok, error);
    }
    return owner;
}

present :: (owner: m.FrameOwner, out: string, name: string, draws: s64, overlay := false) {
    {
        ok, error := m.end_mode_3d();
        checked(ok, error);
    }
    if overlay {
        ok, error := m.draw_rectangle(144, 122, 8, 12, .{19, 255, 160, 255});
        checked(ok, error);
    }
    marker += 1;
    {
        ok, error := m.draw_rectangle(.{SIZE-4, SIZE-4, 4, 4}, .{marker, 93, 221, 255});
        checked(ok, error);
    }
    print("BEGIN %\n", name);
    {
        _, error, ok := m.end_frame(owner);
        checked(ok, error);
    }
    count := m.frame_stats().native_draws;
    print("END % native draws % marker %\n", name, count, marker);
    check(count == draws, tprint("expected % native draws for %", draws, name));
    check(capture.save_frame(TITLE, tprint("%/%.bmp", out, name), SIZE, SIZE, marker), tprint("capture %", name));
}

draw_scene :: (mesh: m.Lit_Mesh, texture: m.Texture2D, mode: Draw_Mode) {
    base := m.Mesh_Instance.{BASE_POSE, TINT};
    high := m.Mesh_Instance.{SMALL, SMALL_TINT};
    low := m.Mesh_Instance.{SMALL_LOW, SMALL_TINT};
    if mode == .SCALAR {
        {
            ok, error := m.draw_lit_mesh(mesh, texture, LIGHT, base.transform, base.tint);
            checked(ok, error);
        }
    } else if mode == .GROUPED {
        {
            ok, error := m.draw_lit_mesh_instances(mesh, texture, m.Mesh_Instance.[base], LIGHT);
            checked(ok, error);
        }
    } else {
        {
            ok, error := m.draw_lit_mesh_instances_in_view(mesh, texture, m.Mesh_Instance.[OFFSCREEN, base], LIGHT);
            checked(ok, error);
        }
    }

    {
        ok, error := m.draw_triangle_3d(.{-3.3, 0.65, -5}, .{-2.95, 0.65, -5}, .{-3.125, 1.75, -5}, .{181, 80, 240, 255});
        checked(ok, error);
    }
    {
        ok, error := m.draw_triangle_3d(.{-1.0625, 0.25, -3.5}, .{-0.875, 0.25, -3.5}, .{-0.96875, 0.5, -3.5}, .{255, 90, 210, 255});
        checked(ok, error);
    }

    if mode == .SCALAR {
        {
            ok, error := m.draw_lit_mesh(mesh, LIGHT, high.transform, high.tint);
            checked(ok, error);
        }
        {
            ok, error := m.draw_lit_mesh(mesh, LIGHT, low.transform, low.tint);
            checked(ok, error);
        }
    } else if mode == .GROUPED {
        {
            ok, error := m.draw_lit_mesh_instances(mesh, m.Mesh_Instance.[high, low], LIGHT);
            checked(ok, error);
        }
    } else {
        empty: [] m.Mesh_Instance;
        {
            ok, error := m.draw_lit_mesh_instances_in_view(mesh, empty, LIGHT);
            checked(ok, error);
        }
        {
            ok, error := m.draw_lit_mesh_instances_in_view(mesh, m.Mesh_Instance.[OFFSCREEN, OFFSCREEN], LIGHT);
            checked(ok, error);
        }
        {
            ok, error := m.draw_lit_mesh_instances_in_view(mesh, m.Mesh_Instance.[high, OFFSCREEN, low], LIGHT);
            checked(ok, error);
        }
    }
}

reject_uploads :: () {
    print("BEGIN rejected uploads\n");
    vertices := surface();
    vertices[vertices.count-1].normal = .{};
    mesh, error := m.create_lit_mesh(vertices, INDICES);
    rejected(mesh.id != 0, error, "normals must be finite and nonzero");
    infinity_bits: u32 = 0x7f800000;
    vertices[vertices.count-1].normal.x = (cast(*float32) *infinity_bits).*;
    mesh, error = m.create_lit_mesh(vertices, INDICES);
    rejected(mesh.id != 0, error, "normals must be finite and nonzero");
    mesh, error = m.create_lit_mesh(vertices, u32.[0, 1, 99]);
    rejected(mesh.id != 0, error, "index outside");
    print("END rejected uploads\n");
}

reject_draws :: (mesh: m.Lit_Mesh, unlit: m.Mesh, texture: m.Texture2D) {
    {
        ok, error := m.draw_lit_mesh(m.Lit_Mesh.{id = unlit.id});
        rejected(ok, error, "live mesh");
    }
    {
        ok, error := m.draw_mesh(m.Mesh.{id = mesh.id}, colored(WRONG), m.matrix_identity());
        rejected(ok, error, "uploaded mesh");
    }
    check(!m.release_lit_mesh(.{id = unlit.id}) && !m.unload_mesh(.{id = mesh.id}), "reject release through the wrong handle type");
    {
        ok, error := m.draw_lit_mesh(mesh, lighting = .{direction = .{}});
        rejected(ok, error, "Light direction");
    }
    {
        ok, error := m.draw_lit_mesh(mesh, lighting = .{intensity = 1.5});
        rejected(ok, error, "Light intensity and ambient");
    }
    {
        ok, error := m.draw_lit_mesh(mesh, texture = .{});
        rejected(ok, error, "live texture");
    }
    bad := OFFSCREEN;
    bad.transform.z_axis = .{};
    good := m.Mesh_Instance.{BASE_POSE, .{255, 0, 255, 255}};
    copies := m.Mesh_Instance.[good, bad];
    {
        ok, error := m.draw_lit_mesh_instances(mesh, texture, copies, LIGHT);
        rejected(ok, error, "nondegenerate");
    }
    {
        ok, error := m.draw_lit_mesh_instances_in_view(mesh, copies, LIGHT);
        rejected(ok, error, "nondegenerate");
    }
}

split_scene :: (mesh: m.Lit_Mesh, texture: m.Texture2D, cull: bool) {
    copies: [1025] m.Mesh_Instance;
    for *copy: copies copy.* = OFFSCREEN;
    copies[0] = .{BASE_POSE, TINT};
    copies[1024] = .{SMALL, SMALL_TINT};
    if cull {
        ok, error := m.draw_lit_mesh_instances_in_view(mesh, texture, copies, LIGHT);
        checked(ok, error);
    }
    else {
        ok, error := m.draw_lit_mesh_instances(mesh, texture, copies, LIGHT);
        checked(ok, error);
    }
}

uneven_surface :: () -> m.Lit_Mesh {
    vertices := surface();
    for *vertex, i: vertices {
        scale: float32 = ifx i % 2 then 1.0e30 else 1.0e-30;
        vertex.normal = .{vertex.normal.x * scale, vertex.normal.y * scale, vertex.normal.z * scale};
    }
    provided := vertices;
    mesh, error := m.create_lit_mesh(vertices, INDICES);
    check(mesh.id != 0 && !error, error);
    check(memcmp(*vertices, *provided, size_of(type_of(vertices))) == 0, "upload keeps the caller's vertices");
    return mesh;
}

patch :: (indices: [] u32) -> m.Lit_Mesh {
    normal := m.Vector3.{0.6, 0, 0.8};
    vertices := V.[
        .{.{-1, -0.5, 0}, .{0, 1}, normal}, .{.{1, -0.5, 0}, .{1, 1}, normal},
        .{.{ 1,  0.5, 0}, .{1, 0}, normal}, .{.{-1, 0.5, 0}, .{0, 0}, normal}
    ];
    mesh, error := m.create_lit_mesh(vertices, indices);
    check(mesh.id != 0 && !error, error);
    return mesh;
}

banked :: (x: float32, y: float32, degrees: float32, mirrored: bool) -> m.Transform3 {
    angle := degrees * math.PI / 180;
    cosine := math.cos(angle);
    sine := math.sin(angle);
    side: float32 = ifx mirrored then -1 else 1;
    return .{x_axis = .{side * cosine, side * sine, 0}, y_axis = .{-sine, cosine, 0}, offset = .{x, y, -4}};
}

banked_scene :: (texture: m.Texture2D) {
    reversed := patch(u32.[0, 2, 1, 0, 3, 2]);
    ordinary := patch(u32.[0, 1, 2, 0, 2, 3]);
    {
        ok, error := m.draw_lit_mesh(reversed, texture, BANKED_LIGHT, banked(-2, 1.5, 30, mirrored = true), BASE_COLOR);
        checked(ok, error);
    }
    {
        ok, error := m.draw_lit_mesh(reversed, texture, BANKED_LIGHT, banked(2, 1.5, -30, mirrored = true), BASE_COLOR);
        checked(ok, error);
    }
    {
        ok, error := m.draw_lit_mesh(ordinary, texture, BANKED_LIGHT, banked(-2, -1.5, 30, mirrored = true), BASE_COLOR);
        checked(ok, error);
    }
    {
        ok, error := m.draw_lit_mesh(reversed, texture, BANKED_LIGHT, banked(2, -1.5, -30, mirrored = false), BASE_COLOR);
        checked(ok, error);
    }
    check(m.release_lit_mesh(reversed) && m.release_lit_mesh(ordinary), "release queued patches");
}

copy_at :: (x: float32, y: float32, tint: m.Color, distance: float32 = 4) -> m.Mesh_Instance {
    scale := distance / 4;
    return .{.{x_axis = .{0.35 * scale, 0, 0}, y_axis = .{0, 0.35 * scale, 0}, z_axis = .{0, 0, scale},
               offset = .{x * scale, y * scale, -distance}}, tint};
}

interleaved_scene :: (mesh: m.Lit_Mesh, unlit: m.Mesh, texture: m.Texture2D) {
    {
        ok, error := draw_copies(unlit, showing(texture), m.Mesh_Instance.[
            copy_at(-2, 2.5, .{240, 80, 80, 255}), copy_at(2, 2.5, .{80, 240, 80, 255})]);
        checked(ok, error);
    }
    {
        ok, error := m.draw_lit_mesh_instances(mesh, texture, m.Mesh_Instance.[
            copy_at(-2, 1, .{80, 80, 240, 255}), copy_at(2, 1, .{240, 240, 80, 255})], LIGHT);
        checked(ok, error);
    }
    {
        ok, error := draw_copies(unlit, showing(texture), m.Mesh_Instance.[copy_at(-2, -0.5, .{80, 240, 240, 255})]);
        checked(ok, error);
    }
    {
        ok, error := m.draw_lit_mesh_instances(mesh, texture, m.Mesh_Instance.[
            copy_at(2, -0.5, .{240, 80, 240, 255}), copy_at(2, 1, WRONG, distance = 5),
            copy_at(-2, -0.5, WRONG, distance = 5)], LIGHT);
        checked(ok, error);
    }
}

lighting :: (out: string) {
    reject_uploads();
    check(!m.renderer_info().active, "rejected uploads must not start the renderer");
    mesh, error := lit_surface();
    check(mesh.id != 0 && !error, error);
    unlit, unlit_error := unlit_surface();
    check(unlit.id != 0 && !unlit_error, unlit_error);
    texture, texture_error := m.load_texture_from_image(.{data = TEXEL, width = 1, height = 1});
    check(texture.id != 0 && !texture_error, texture_error);
    check_renderer(DRAWING_RENDERER, m.renderer_info());

    owner := begin();
    reject_draws(mesh, unlit, texture);
    draw_scene(mesh, texture, .SCALAR);
    present(owner, out, "scalar", 5, overlay = true);
    owner = begin();
    draw_scene(mesh, texture, .GROUPED);
    present(owner, out, "grouped", 4, overlay = true);
    owner = begin();
    draw_scene(mesh, texture, .CULLED);
    present(owner, out, "culled", 4, overlay = true);

    opaque, opaque_error := m.load_texture_from_image(.{data = OPAQUE_TEXEL, width = 1, height = 1});
    check(opaque.id != 0 && !opaque_error, opaque_error);
    owner = begin();
    {
        ok, error := m.draw_mesh(unlit, showing(opaque, TINT), matrix_of(BASE_POSE));
        checked(ok, error);
    }
    present(owner, out, "unlit", 2);
    check(m.unload_texture(opaque), "release the opaque texture");

    owner = begin(MOVED_CAMERA);
    {
        ok, error := m.draw_lit_mesh(mesh, texture, LIGHT, BASE_POSE, TINT);
        checked(ok, error);
    }
    present(owner, out, "camera", 2);
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(mesh, texture, LIGHT, TURNED, TINT);
        checked(ok, error);
    }
    present(owner, out, "rotated-scaled", 2);
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(mesh, texture, LIGHT, REFLECTED, TINT);
        checked(ok, error);
    }
    present(owner, out, "reflected", 2);

    owner = begin();
    split_scene(mesh, texture, cull = false);
    present(owner, out, "split", 3);
    owner = begin();
    split_scene(mesh, texture, cull = true);
    check(m.release_lit_mesh(mesh), "release queued lit mesh");
    {
        ok, error := m.draw_lit_mesh(mesh, texture, LIGHT, BASE_POSE, TINT);
        rejected(ok, error, "live mesh");
    }
    check(!m.release_lit_mesh(mesh), "reject double release");
    check(m.unload_texture(texture), "release queued texture");
    present(owner, out, "split-culled-released", 2);

    replacement, replacement_error := lit_surface();
    check(replacement.id != 0 && replacement.id != mesh.id && !replacement_error, replacement_error);
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(replacement, transform = BASE_POSE);
        checked(ok, error);
    }
    present(owner, out, "defaults", 2);

    white, white_error := m.load_texture_from_image(.{data = WHITE_TEXEL, width = 1, height = 1});
    check(white.id != 0 && !white_error, white_error);
    owner = begin();
    banked_scene(white);
    present(owner, out, "banked", 5);
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(replacement, white, SHADOW_LIGHT, BASE_POSE, SHADOW_TINT);
        checked(ok, error);
    }
    present(owner, out, "shadow", 2);
    owner = begin();
    interleaved_scene(replacement, unlit, white);
    present(owner, out, "interleaved", 5);
    check(m.release_lit_mesh(replacement), "release lit mesh after submission");
    check(m.unload_mesh(unlit), "release unlit mesh after submission");

    reject_uploads();
    recovered := uneven_surface();
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(recovered, white, LIGHT, BASE_POSE, BASE_COLOR);
        checked(ok, error);
    }
    present(owner, out, "recovered", 2);
    check(m.release_lit_mesh(recovered) && m.unload_texture(white), "release recovered resources");
}

recovery :: (out: string, diagnostic: string, held: string) {
    mesh, error := lit_surface();
    check(mesh.id != 0 && !error, error);
    unlit, unlit_error := unlit_surface();
    check(unlit.id != 0 && !unlit_error, unlit_error);
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    owner := begin();
    {
        ok, error := m.draw_lit_mesh(mesh, lighting = LIGHT, transform = BASE_POSE, tint = BASE_COLOR);
        checked(ok, error);
    }
    {
        ok, error := m.end_mode_3d();
        checked(ok, error);
    }
    print("BEGIN failed presentation\n");
    {
        _, error, ok := m.end_frame(owner);
        print("END failed presentation\n");
        rejected(ok, error, diagnostic);
    }
    check(m.frame_stats().native_draws == 0, "failed presentation recorded no draws");

    if held {
        owner = begin();
        {
            ok, error := m.draw_mesh(unlit, colored(BASE_COLOR), matrix_of(BASE_POSE));
            checked(ok, error);
        }
        present(owner, out, "unlit-only", 2);
        check(Win.MoveFileExA(temp_c_string(tprint("%.held", held)), temp_c_string(held), Win.MOVEFILE_REPLACE_EXISTING) != 0,
              "restore the shader package");
    } else {
        check(!m.renderer_info().active, "failed upload reset the renderer");
        stale := mesh;
        mesh, error = lit_surface();
        check(mesh.id != 0 && mesh.id != stale.id && !error, error);
        check(!m.release_lit_mesh(stale) && !m.unload_mesh(unlit), "reset invalidated both meshes");
    }

    owner = begin();
    {
        ok, error := m.draw_lit_mesh(mesh, lighting = LIGHT, transform = BASE_POSE, tint = BASE_COLOR);
        checked(ok, error);
    }
    present(owner, out, "recovered", 2);
    check(m.release_lit_mesh(mesh), "release recovered lit mesh");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count >= 2 && args.count <= 4, "usage: lighting.exe OUTPUT_DIRECTORY [EXPECTED_ERROR [HELD_FILE_WITHOUT_SUFFIX]]");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    {
        m.set_config_flags(.WINDOW_RESIZABLE);
        ok, error := m.init_window(SIZE, SIZE, TITLE);
        checked(ok, error);
        check(m.set_clip_planes(0.1, 1000), "set clip planes");
    }
    if args.count == 2 lighting(args[1]);
    else recovery(args[1], args[2], ifx args.count == 4 then args[3] else "");
    m.close_window();
    check(!m.renderer_info().active && m.window_should_close(), "window and renderer close");
    print("PASS % lighting fixture\n", renderer_protocol_backend(DRAWING_RENDERER));
}
