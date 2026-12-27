#import "Basic";
#import "String";
math :: #import "Math";
Win :: #import "Windows";
m :: #import "mrknlib";
capture :: #import,dir "lighting";
#load "renderer_check.jai";

#if DRAWING_RENDERER == .D3D12 {
    backend :: #import "mrknlib/d3d12";
} else {
    backend :: #import "mrknlib/vulkan";
}

TITLE :: "mrknlib mesh filtering";
WIDTH :: 384;
HEIGHT :: 256;
SIZE :: 64;
BACKGROUND :: m.Color.{17, 24, 39, 255};
CAMERA :: m.Camera3D.{target = .{0, 0, -1}, fovy = 90};
LIGHT :: m.Directional_Light.{ambient = 0.5, intensity = 0};
INDICES :: u32.[0, 1, 2, 0, 2, 3];
ORDER :: m.TextureFilter.[.POINT, .TRILINEAR, .BILINEAR, .TRILINEAR, .POINT, .BILINEAR];

marker: u8 = 10;

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    m.close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

reject :: (action: Code, words: string) #expand {
    ok, error := #insert action;
    check(!ok && contains(error, words), tprint("expected % diagnostic, received %", words, error));
    print("Rejected %\n", error);
}

open :: () {
    m.set_config_flags(.WINDOW_RESIZABLE);
    accept(#code m.init_window(WIDTH, HEIGHT, TITLE));
    accept(#code m.set_clip_planes(0.1, 1000));
    m.poll_input_events();
}

checker :: () -> [] u8 {
    pixels := NewArray(SIZE * SIZE * 4, u8);
    green := u8.[16, 48, 112, 208];
    for y: 0..SIZE - 1 {
        for x: 0..SIZE - 1 {
            offset := (y * SIZE + x) * 4;
            pixels[offset + 0] = xx (240 * ((x + y) % 2));
            pixels[offset + 1] = green[(x / 2) % 4];
            pixels[offset + 2] = xx (40 + (y % 8) * 24);
            pixels[offset + 3] = 255;
        }
    }
    return pixels;
}

upload :: (width: s32, height: s32, pixels: [] u8, mipmaps: bool) -> m.Texture2D {
    image := ifx mipmaps then with_levels(width, height, pixels) else m.Image.{data = pixels, width = width, height = height};
    defer m.unload_image(image);
    texture, error := m.load_texture_from_image(image);
    check(texture.id != 0 && !error, error);
    check(texture.mipmaps == image.mipmaps, tprint("the texture has % levels", texture.mipmaps));
    if DRAWING_RENDERER != .D3D12 accept(#code m.set_texture_filter(texture, .POINT));
    return texture;
}

with_levels :: (width: s32, height: s32, pixels: [] u8) -> m.Image {
    levels := m.full_mip_levels(width, height);
    size, error := m.get_pixel_data_size(width, height, .UNCOMPRESSED_R8G8B8A8, levels);
    check(!error, error);
    image := m.Image.{NewArray(size, u8), width, height, levels, .UNCOMPRESSED_R8G8B8A8, context.allocator};
    memcpy(image.data.data, pixels.data, pixels.count);
    for 1..levels - 1 average_into(m.image_level(image, it - 1), m.image_level(image, it));
    return image;
}

average_into :: (source: m.Image, target: m.Image) {
    for y: 0..cast(s64) target.height - 1 for x: 0..cast(s64) target.width - 1 {
        left, right := x * source.width / target.width, (x + 1) * source.width / target.width;
        top, bottom := y * source.height / target.height, (y + 1) * source.height / target.height;
        count := (right - left) * (bottom - top);
        for channel: 0..3 {
            sum := count / 2;
            for row: top..bottom - 1 for column: left..right - 1 sum += source.data[(row * source.width + column) * 4 + channel];
            target.data[(y * target.width + x) * 4 + channel] = xx (sum / count);
        }
    }
}

odd_pixels :: () -> [60] u8 {
    pixels: [60] u8;
    for y: 0..2 {
        for x: 0..4 {
            start := y * 20 + x * 4;
            pixels[start + 0] = ifx x < 2 then 24 else 204;
            pixels[start + 1] = ifx y < 2 then 30 else 180;
            pixels[start + 2] = ifx x < 4 then 10 else 250;
            pixels[start + 3] = xx (33 + 5 * y + x);
        }
    }
    return pixels;
}

verify_base :: (texture: m.Texture2D, original: [] u8) {
    width, height := texture.width, texture.height;
    row := cast(s64) width * 4;
    actual := NewArray(row * height, u8);
    defer free(actual.data);
    accept(#code backend.read_texture(texture.id, actual));
    for y: 0..height - 1
        check(memcmp(actual.data + y * row, original.data + y * row, row) == 0, tprint("base upload row %", y));
    print("Base RGBA matched % bytes\n", actual.count);
}

reject_image :: (image: m.Image, words: string) {
    texture, error := m.load_texture_from_image(image);
    check(texture.id == 0 && texture.width == 0 && texture.height == 0 && contains(error, words),
          tprint("expected % diagnostic, received %", words, error));
    print("Rejected %\n", error);
}

quad_vertices :: (u_left: float32, u_right: float32, v: float32) -> [4] m.Mesh_Vertex {
    return .[.{.{-1, -1, 0}, .{u_left, v}}, .{.{1, -1, 0}, .{u_right, v}},
             .{.{ 1,  1, 0}, .{u_right, v}}, .{.{-1, 1, 0}, .{u_left, v}}];
}

mesh_from :: (vertices: [] m.Mesh_Vertex) -> m.Mesh {
    mesh, error := m.create_mesh(vertices, INDICES);
    check(mesh.id != 0 && !error, error);
    return mesh;
}

lit_from :: (vertices: [4] m.Mesh_Vertex) -> m.Lit_Mesh {
    lit: [4] m.Lit_Mesh_Vertex;
    for vertex, i: vertices lit[i] = .{vertex.position, vertex.uv, .{0, 0, 1}};
    mesh, error := m.create_lit_mesh(lit, INDICES);
    check(mesh.id != 0 && !error, error);
    return mesh;
}

pose :: (x: float32, y: float32, half: float32 = 8) -> m.Transform3 {
    dw, dh := m.get_render_width(), m.get_render_height();
    return .{x_axis = .{half, 0, 0}, y_axis = .{0, half, 0},
             offset = .{x - dw / 2, dh / 2 - y, -cast(float32) dh / 2}};
}

behind :: (nearer: m.Transform3) -> m.Transform3 {
    return .{x_axis = nearer.x_axis * 2, y_axis = nearer.y_axis * 2, offset = nearer.offset * 2};
}

copy_at :: (x: float32, y: float32) -> m.Mesh_Instance {
    return .{transform = pose(x, y)};
}

receding :: () -> m.Mesh {
    vertices := m.Mesh_Vertex.[
        .{.{-1, -2.5, -4}, .{0, 1}}, .{.{1, -2.5, -4}, .{1, 1}},
        .{.{ 1, -2.5, -16}, .{1, 0}}, .{.{-1, -2.5, -16}, .{0, 0}}
    ];
    return mesh_from(vertices);
}

receding_pose :: (x: float32) -> m.Transform3 {
    return .{z_axis = .{(192 - x) / 128, 0, 1}};
}

begin :: () -> m.FrameOwner {
    m.poll_input_events();
    owner, error := m.begin_frame(BACKGROUND);
    check(owner.status == .READY && !error, error);
    return owner;
}

present :: (owner: m.FrameOwner, out: string, name: string, draws: s64) {
    w, h := m.get_render_width(), m.get_render_height();
    marker += 1;
    accept(#code m.draw_rectangle(.{xx (w - 4), xx (h - 4), 4, 4}, .{marker, 93, 221, 255}));
    print("BEGIN %\n", name);
    _, error, presented := m.end_frame(owner);
    check(presented && !error, error);
    actual := m.frame_stats().native_draws;
    check(actual == draws, tprint("expected % draws, got % for %", draws, actual, name));
    print("END % native draws %\n", name, actual);
    check(capture.save_frame(TITLE, tprint("%/%.bmp", out, name), w, h, marker), tprint("capture %", name));
}

resize :: () {
    window := Win.FindWindowA(null, TITLE);
    pid: u32;
    check(window && Win.GetWindowThreadProcessId(window, *pid) && pid == Win.GetCurrentProcessId(), "own fixture window");
    client, outer: Win.RECT;
    check(Win.GetClientRect(window, *client) && Win.GetWindowRect(window, *outer), "measure window");
    check(Win.SetWindowPos(window, null, 0, 0, 320 + outer.right - outer.left - client.right,
                         192 + outer.bottom - outer.top - client.bottom,
                         Win.SWP_NOACTIVATE | Win.SWP_NOMOVE | Win.SWP_NOZORDER) != 0, "resize");
    deadline := Win.GetTickCount64() + 5000;
    while Win.GetTickCount64() < deadline {
        m.poll_input_events();
        w, h := m.get_render_width(), m.get_render_height();
        if w == 320 && h == 192 return;
        sleep_milliseconds(1);
    }
    check(false, "resized drawable");
}

filter_scene :: (checker_texture: m.Texture2D, plain: m.Texture2D, target: m.RenderTexture2D,
                 mesh: m.Mesh, lit: m.Lit_Mesh, floor: m.Mesh, halfway: m.Mesh, alternate: bool) {
    if !alternate {
        accept(#code m.begin_texture_mode(target));
        accept(#code m.clear_background(.{0, 0, 240, 255}));
        accept(#code m.draw_rectangle(0, 0, 1, 1, .{240, 0, 0, 255}));
        accept(#code m.end_texture_mode());
    }
    accept(#code m.begin_mode_3d(CAMERA));
    accept(#code m.draw_mesh(mesh, checker_texture, transform = pose(32.5, 55.5)));
    first: m.TextureFilter = ifx alternate then .BILINEAR else .POINT;
    second: m.TextureFilter = ifx alternate then .POINT else .BILINEAR;
    accept(#code m.draw_mesh(mesh, checker_texture, first, transform = pose(88.5, 55.5)));
    accept(#code m.draw_mesh(mesh, checker_texture, second, transform = pose(144.5, 55.5)));
    accept(#code m.draw_mesh(mesh, checker_texture, .TRILINEAR, transform = pose(200.5, 55.5)));
    accept(#code m.draw_lit_mesh(lit, checker_texture, .BILINEAR, lighting = LIGHT, transform = pose(256.5, 55.5)));
    accept(#code m.draw_lit_mesh(lit, checker_texture, .TRILINEAR, lighting = LIGHT, transform = pose(312.5, 55.5)));
    accept(#code m.draw_mesh(halfway, target.texture, .BILINEAR, transform = pose(350.5, 55.5)));
    accept(#code m.draw_mesh(mesh, checker_texture, .BILINEAR, transform = behind(pose(32.5, 55.5))));

    offscreen := copy_at(20000, 90);
    accept(#code m.draw_mesh_instances(mesh, checker_texture, m.Mesh_Instance.[copy_at(32.5, 90.5), copy_at(88.5, 90.5)], .TRILINEAR));
    accept(#code m.draw_mesh_instances_in_view(mesh, checker_texture, m.Mesh_Instance.[copy_at(144.5, 90.5), offscreen, copy_at(200.5, 90.5)], .BILINEAR));
    accept(#code m.draw_lit_mesh_instances(lit, checker_texture, m.Mesh_Instance.[copy_at(256.5, 90.5), copy_at(312.5, 90.5)], .BILINEAR, LIGHT));
    accept(#code m.draw_lit_mesh_instances_in_view(lit, checker_texture, m.Mesh_Instance.[offscreen, copy_at(350.5, 90.5)], .TRILINEAR, LIGHT));

    if !alternate {
        rejected_copy := copy_at(350, 100);
        reject(#code m.draw_mesh_instances(mesh, plain, m.Mesh_Instance.[rejected_copy], .TRILINEAR), "image_mipmaps()");
        reject(#code m.draw_mesh_instances_in_view(mesh, target.texture, m.Mesh_Instance.[rejected_copy, offscreen], .TRILINEAR), "image_mipmaps()");
        reject(#code m.draw_lit_mesh_instances_in_view(lit, plain, m.Mesh_Instance.[], .TRILINEAR), "image_mipmaps()");
        reject(#code m.draw_mesh(mesh, checker_texture, cast(m.TextureFilter) 99, transform = pose(350, 100)), "Choose");
    }
    accept(#code m.draw_mesh(floor, checker_texture, .POINT, transform = receding_pose(72)));
    accept(#code m.draw_mesh(floor, checker_texture, .BILINEAR, transform = receding_pose(192)));
    accept(#code m.draw_mesh(floor, checker_texture, .TRILINEAR, transform = receding_pose(312)));
    accept(#code m.end_mode_3d());

    accept(#code m.draw_texture(checker_texture, .{0, 0, 2, 2}, .{24, 16, 24, 24}, .{0, 0}, 0));
    accept(#code m.draw_texture(target.texture, .{60, 16}, 0, 12));
    accept(#code m.draw_text("A", 112, 16, 20, m.WHITE));
}

variant_scene :: (texture: m.Texture2D, plain: m.Texture2D) {
    corners := quad_vertices(-13.5 / 64, 18.5 / 64, 2.25 / 64);
    mesh := mesh_from(corners);
    lit := lit_from(corners);
    accept(#code m.begin_mode_3d(CAMERA));
    for row: 0..5 {
        for filter, column: ORDER {
            transform := pose(40.5 + 40 * column, 40.5 + 24 * row, 4);
            copies := m.Mesh_Instance.[copy_at(20000, 90), .{transform = transform}];
            if row == {
                case 0; accept(#code m.draw_mesh(mesh, texture, filter, transform = transform));
                case 1; accept(#code m.draw_mesh_instances(mesh, texture, copies, filter));
                case 2; accept(#code m.draw_mesh_instances_in_view(mesh, texture, copies, filter));
                case 3; accept(#code m.draw_lit_mesh(lit, texture, filter, lighting = LIGHT, transform = transform));
                case 4; accept(#code m.draw_lit_mesh_instances(lit, texture, copies, filter, LIGHT));
                case 5; accept(#code m.draw_lit_mesh_instances_in_view(lit, texture, copies, filter, LIGHT));
            }
        }
    }
    accept(#code m.draw_mesh(mesh, texture, .POINT, transform = behind(pose(80.5, 40.5, 4))));
    accept(#code m.draw_mesh(mesh, transform = pose(300.5, 40.5, 4), tint = .{90, 60, 30, 255}));
    accept(#code m.draw_mesh(mesh, texture, .TRILINEAR, transform = pose(340.5, 40.5, 4)));
    accept(#code m.end_mode_3d());
    accept(#code m.draw_texture(plain, .{0, 0, 63, 63}, .{300, 88, 63 * (1.0 / 3), 63 * (1.0 / 3)}, .{0, 0}, 0));
    check(m.release_mesh(mesh) && m.release_lit_mesh(lit), "release variant meshes");
}

draw_levels :: (texture: m.Texture2D) {
    for lod, i: float32.[1, 1.5, 2] {
        step := cast(float32) math.pow(2.0, lod) / 64;
        uv := ifx lod == 2 then 2.0 / 64 else 1.0 / 64;
        mesh := mesh_from(quad_vertices(uv - 4 * step, uv + 4 * step, uv));
        accept(#code m.draw_mesh(mesh, texture, .TRILINEAR, transform = pose(28.5 + 32 * i, 46.5, 4)));
        check(m.release_mesh(mesh), "release level probe mesh");
    }
}

workload :: (out: string, texture: m.Texture2D, floor: m.Mesh, filter: m.TextureFilter, name: string) {
    owner := begin();
    accept(#code m.begin_mode_3d(.{position = .{0, 0, 1}, target = .{0, 0, 0}, fovy = 90}));
    copies := m.Mesh_Instance.[.{transform = receding_pose(72)}, .{transform = receding_pose(192)},
                              .{transform = receding_pose(312)}];
    accept(#code m.draw_mesh_instances(floor, texture, copies, filter));
    accept(#code m.end_mode_3d());
    present(owner, out, name, 2);
}

filtered_pair :: (texture: m.Texture2D, mesh: m.Mesh, lit: m.Lit_Mesh) {
    accept(#code m.begin_mode_3d(CAMERA));
    accept(#code m.draw_mesh(mesh, texture, .BILINEAR, transform = pose(88.5, 55.5)));
    accept(#code m.draw_lit_mesh(lit, texture, .TRILINEAR, lighting = LIGHT, transform = pose(256.5, 55.5)));
    accept(#code m.end_mode_3d());
}

nearest_frame :: (out: string, name: string, texture: m.Texture2D, mesh: m.Mesh) {
    owner := begin();
    accept(#code m.begin_mode_3d(CAMERA));
    accept(#code m.draw_mesh(mesh, texture, .POINT, transform = pose(88.5, 55.5)));
    accept(#code m.end_mode_3d());
    present(owner, out, name, 2);
}

recover_package :: (out: string, diagnostic: string, held: string) {
    pixels := checker();
    defer free(pixels.data);
    image := upload(SIZE, SIZE, pixels, true);
    corners := quad_vertices(0, 2.0 / 64, 0.5 / 64);
    mesh := mesh_from(corners);
    lit := lit_from(corners);
    nearest_frame(out, "nearest-only", image, mesh);
    owner := begin();
    filtered_pair(image, mesh, lit);
    print("BEGIN failed presentation\n");
    _, error, ok := m.end_frame(owner);
    print("END failed presentation\n");
    check(!ok && contains(error, diagnostic), tprint("expected % diagnostic, received %", diagnostic, error));
    print("Rejected %\n", error);
    check(m.frame_stats().native_draws == 0, "failed presentation recorded no draws");
    nearest_frame(out, "nearest-again", image, mesh);
    check(Win.MoveFileExA(temp_c_string(tprint("%.held", held)), temp_c_string(held), Win.MOVEFILE_REPLACE_EXISTING) != 0,
          "restore the shader package");
    owner = begin();
    filtered_pair(image, mesh, lit);
    present(owner, out, "recovered", 3);
}

recover_upload :: (out: string, diagnostic: string) {
    pixels := checker();
    defer free(pixels.data);
    corners := quad_vertices(0, 2.0 / 64, 0.5 / 64);
    mesh := mesh_from(corners);
    print("BEGIN failed upload\n");
    with_every_level := with_levels(SIZE, SIZE, pixels);
    defer m.unload_image(with_every_level);
    reject_image(with_every_level, diagnostic);
    if !m.renderer_info().active {
        check(!m.release_mesh(mesh), "reset invalidated the mesh");
        mesh = mesh_from(corners);
    }
    image := upload(SIZE, SIZE, pixels, true);
    verify_base(image, pixels);
    owner := begin();
    filtered_pair(image, mesh, lit_from(corners));
    present(owner, out, "recovered", 3);
}

finish :: () {
    m.close_window();
    check(!m.renderer_info().active && m.window_should_close(), "window and renderer close");
    print("PASS % mesh filtering\n", renderer_protocol_backend(DRAWING_RENDERER));
}

main :: () {
    args := get_command_line_arguments();
    check(args.count >= 2 && args.count <= 5, "provide an output directory and an optional mode");
    out := args[1];
    open();
    if args.count > 3 {
        if args[2] == "package" && args.count == 5 recover_package(out, args[3], args[4]);
        else if args[2] == "upload" && args.count == 4 recover_upload(out, args[3]);
        else check(false, "use package DIAGNOSTIC SHADER or upload DIAGNOSTIC");
        finish();
        return;
    }
    pixels := checker();
    defer free(pixels.data);
    plain := upload(SIZE, SIZE, pixels, false);
    original := checker();
    defer free(original.data);
    floor := receding();
    image := upload(SIZE, SIZE, pixels, true);
    memset(pixels.data, 17, pixels.count);
    verify_base(image, original);
    if args.count == 3 {
        mode := args[2];
        filter: m.TextureFilter;
        if mode == "nearest" filter = .POINT;
        else if mode == "linear" filter = .BILINEAR;
        else if mode == "trilinear" filter = .TRILINEAR;
        else check(false, "choose nearest, linear, or trilinear");
        workload(out, image, floor, filter, mode);
        finish();
        return;
    }

    odd := odd_pixels();
    print("BEGIN rejected uploads\n");
    reject_image(.{data = .{59, odd.data}, width = 5, height = 3}, "too short");
    reject_image(.{data = odd, width = 5, height = 3, mipmaps = 3}, "too short");
    reject_image(.{data = odd, width = 0, height = 3}, "at least 1");
    reject_image(.{data = odd, width = 5, height = -3}, "at least 1");
    single_row := NewArray(4 << 20, u8);
    defer free(single_row.data);
    oversized := with_levels(1 << 20, 1, single_row);
    defer m.unload_image(oversized);
    reject_image(oversized, "device limits");
    print("END rejected uploads\n");
    odd_image := upload(5, 3, odd, true);
    original_odd := odd;
    memset(odd.data, 219, odd.count);
    verify_base(odd_image, original_odd);
    one := upload(1, 1, u8.[19, 83, 211, 255], true);
    target, target_error := m.load_render_texture(2, 1);
    check(target.id != 0 && !target_error, target_error);

    corners := quad_vertices(0, 2.0 / 64, 0.5 / 64);
    mesh := mesh_from(corners);
    lit := lit_from(corners);
    halfway := mesh_from(quad_vertices(0.5, 0.5, 0.5));
    owner := begin();
    filter_scene(image, plain, target, mesh, lit, floor, halfway, false);
    present(owner, out, "first", 20);
    check_renderer(DRAWING_RENDERER, m.renderer_info());
    owner = begin();
    filter_scene(image, plain, target, mesh, lit, floor, halfway, true);
    present(owner, out, "alternate", 19);
    owner = begin();
    variant_scene(image, plain);
    present(owner, out, "variants", 41);

    owner = begin();
    accept(#code m.begin_mode_3d(CAMERA));
    draw_levels(image);
    odd_l1 := mesh_from(quad_vertices(-1.35, 1.85, 0.5));
    odd_l2 := mesh_from(quad_vertices(-3, 5, 0.5));
    clamp := mesh_from(quad_vertices(-18, -12, 15));
    accept(#code m.draw_mesh(odd_l1, odd_image, .TRILINEAR, transform = pose(124.5, 46.5, 4)));
    accept(#code m.draw_mesh(odd_l2, odd_image, .TRILINEAR, transform = pose(156.5, 46.5, 4)));
    odd_l1_right := mesh_from(quad_vertices(-0.85, 2.35, 0.5));
    odd_past_last := mesh_from(quad_vertices(-12.3, 13.3, 0.5));
    accept(#code m.draw_mesh(odd_l1_right, odd_image, .TRILINEAR, transform = pose(124.5, 78.5, 4)));
    accept(#code m.draw_mesh(odd_past_last, odd_image, .TRILINEAR, transform = pose(156.5, 78.5, 4)));
    accept(#code m.draw_mesh(clamp, one, .TRILINEAR, transform = pose(188.5, 46.5)));
    accept(#code m.draw_mesh(clamp, image, .BILINEAR, transform = pose(220.5, 46.5)));
    accept(#code m.draw_mesh(halfway, target.texture, .BILINEAR, transform = pose(252.5, 46.5)));
    accept(#code m.draw_mesh(halfway, target.texture, .POINT, transform = pose(280.5, 46.5)));
    accept(#code m.draw_mesh(mesh, plain, .BILINEAR, transform = pose(312.5, 46.5)));
    check(m.unload_texture(odd_image) && m.unload_render_texture(target), "queued releases");
    reject(#code m.draw_mesh(halfway, target.texture, .BILINEAR, transform = pose(340.5, 46.5)), "live texture");
    accept(#code m.end_mode_3d());
    present(owner, out, "levels", 13);

    workload(out, image, floor, .POINT, "nearest");
    workload(out, image, floor, .BILINEAR, "linear");
    workload(out, image, floor, .TRILINEAR, "trilinear");

    cancelled := begin();
    accept(#code m.begin_mode_3d(CAMERA));
    accept(#code m.draw_mesh(mesh, image, .TRILINEAR, transform = pose(88.5, 55.5)));
    brief := upload(SIZE, SIZE, original, true);
    accept(#code m.draw_mesh(mesh, brief, .TRILINEAR, transform = pose(32.5, 55.5)));
    check(m.unload_texture(brief), "release a mipmapped texture queued by the cancelled frame");
    accept(#code m.end_mode_3d());
    accept(#code m.cancel_frame(cancelled));
    resize();
    owner = begin();
    accept(#code m.begin_mode_3d(CAMERA));
    accept(#code m.draw_mesh(mesh, image, .BILINEAR, transform = pose(88.5, 55.5)));
    accept(#code m.end_mode_3d());
    present(owner, out, "resized", 2);
    m.close_window();
    open();
    restarted := upload(1, 1, u8.[203, 71, 31, 255], true);
    mesh = mesh_from(corners);
    owner = begin();
    accept(#code m.begin_mode_3d(CAMERA));
    reject(#code m.draw_mesh(mesh, image, .TRILINEAR, transform = pose(32, 32)), "live texture");
    accept(#code m.draw_mesh(mesh, restarted, .TRILINEAR, transform = pose(88.5, 55.5)));
    accept(#code m.end_mode_3d());
    present(owner, out, "restarted", 2);
    finish();
}
