#import "String";
Win :: #import "Windows";
math :: #import "Math";
capture :: #import,dir "lighting";
#load "renderer_check.jai";
#load "lighting_scene.jai";

TITLE :: "mrknlib directional mesh checks";
SIZE :: 256;
CAMERA :: m.Camera3.{fov_y = math.PI/2};
MOVED_CAMERA :: m.Camera3.{position = .{0, 3, 0}, target = .{0, 0, -4}, fov_y = math.PI/2};
TURNED :: m.Transform3.{x_axis = .{1.6, 0, -1.2}, y_axis = .{0, 0.75, 0}, z_axis = .{0.3, 0, 0.4},
                        offset = .{0, 0, -10}};
REFLECTED :: m.Transform3.{x_axis = .{-1, 0, 0}, offset = .{0, 0, -4}};
SMALL :: m.Transform3.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{0, 1.8, -4}};
SMALL_LOW :: m.Transform3.{x_axis = .{0.35, 0, 0}, y_axis = .{0, 0.35, 0}, offset = .{2, -1.8, -4}};
OFFSCREEN :: m.Mesh_Instance.{transform = .{offset = .{100, 0, -4}}};
SMALL_TINT :: m.Color.{80, 180, 220, 255};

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

begin :: (camera: m.Camera3 = CAMERA) -> m.Frame_Owner {
    m.poll_events();
    w, h := m.window_size();
    dw, dh := m.drawable_size();
    check(w == SIZE && h == SIZE && dw == w && dh == h, tprint("logical %x% drawable %x%", w, h, dw, dh));
    owner, error := m.begin_frame(DARK);
    check(owner.status == .READY && !error, error);
    {
        ok, error := m.begin_3d(camera);
        checked(ok, error);
    }
    return owner;
}

present :: (owner: m.Frame_Owner, out: string, name: string, draws: s64, overlay := false) {
    {
        ok, error := m.end_3d();
        checked(ok, error);
    }
    if overlay {
        ok, error := m.draw_rectangle(144, 122, 8, 12, .{19, 255, 160, 255});
        checked(ok, error);
    }
    marker += 1;
    {
        ok, error := m.draw_rectangle(SIZE-4, SIZE-4, 4, 4, .{marker, 93, 221, 255});
        checked(ok, error);
    }
    print("BEGIN %\n", name);
    {
        ok, error := m.end_frame(owner);
        checked(ok, error);
    }
    count := m.frame_stats().native_draws;
    print("END % native draws % marker %\n", name, count, marker);
    check(count == draws, tprint("expected % native draws for %", draws, name));
    check(capture.save_frame(TITLE, tprint("%/%.bmp", out, name), SIZE, SIZE, marker), tprint("capture %", name));
}

draw_scene :: (mesh: m.Lit_Mesh, texture: m.Texture, mode: Draw_Mode) {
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
}

reject_draws :: (mesh: m.Lit_Mesh, texture: m.Texture) {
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

split_scene :: (mesh: m.Lit_Mesh, texture: m.Texture, cull: bool) {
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

lighting :: (out: string) {
    reject_uploads();
    mesh, error := lit_surface();
    check(mesh.id != 0 && !error, error);
    unlit, unlit_error := unlit_surface();
    check(unlit.id != 0 && !unlit_error, unlit_error);
    texture, texture_error := m.create_texture(1, 1, TEXEL);
    check(texture.id != 0 && !texture_error, texture_error);
    check_renderer(.VULKAN, m.renderer_info());

    owner := begin();
    reject_draws(mesh, texture);
    draw_scene(mesh, texture, .SCALAR);
    present(owner, out, "scalar", 5, overlay = true);
    owner = begin();
    draw_scene(mesh, texture, .GROUPED);
    present(owner, out, "grouped", 4, overlay = true);
    owner = begin();
    draw_scene(mesh, texture, .CULLED);
    present(owner, out, "culled", 4, overlay = true);

    owner = begin();
    {
        ok, error := m.draw_mesh(unlit, texture = texture, transform = BASE_POSE, tint = TINT);
        checked(ok, error);
    }
    present(owner, out, "unlit", 2);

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
    check(m.release_texture(texture), "release queued texture");
    present(owner, out, "split-culled-released", 2);

    replacement, replacement_error := lit_surface();
    check(replacement.id != 0 && replacement.id != mesh.id && !replacement_error, replacement_error);
    owner = begin();
    {
        ok, error := m.draw_lit_mesh(replacement, transform = BASE_POSE);
        checked(ok, error);
    }
    present(owner, out, "defaults", 2);
    check(m.release_lit_mesh(replacement), "release lit mesh after submission");
    check(m.release_mesh(unlit), "release unlit mesh after submission");
}

unsupported :: (out: string) {
    vertices := surface();
    mesh, error := m.create_lit_mesh(vertices, INDICES);
    rejected(mesh.id != 0, error, "Directional mesh lighting needs Vulkan");
    check(!m.renderer_info().active, "unsupported create must not initialize a renderer");

    owner := begin();
    unsupported_mesh: m.Lit_Mesh;
    {
        ok, error := m.draw_lit_mesh(unsupported_mesh);
        rejected(ok, error, "Directional mesh lighting needs Vulkan");
    }
    {
        ok, error := m.draw_lit_mesh_instances(unsupported_mesh, m.Mesh_Instance.[.{}]);
        rejected(ok, error, "Directional mesh lighting needs Vulkan");
    }
    {
        ok, error := m.draw_lit_mesh_instances_in_view(unsupported_mesh, m.Mesh_Instance.[.{}]);
        rejected(ok, error, "Directional mesh lighting needs Vulkan");
    }
    present(owner, out, "unsupported", 1);
    check_renderer(.D3D12, m.renderer_info());
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: lighting.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    {
        ok, error := m.open_window(TITLE, SIZE, SIZE);
        checked(ok, error);
    }
    if DRAWING_RENDERER == .VULKAN lighting(args[1]);
    else unsupported(args[1]);
    m.close_window();
    check(!m.renderer_info().active && m.window_should_close(), "window and renderer close");
    print("PASS % lighting fixture\n", renderer_protocol_backend(DRAWING_RENDERER));
}
