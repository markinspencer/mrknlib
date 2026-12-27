#load "compare_scene.jai";
#load "lighting_scene.jai";

CHECK_FRAMES :: 2;
CHECKER_SIZE :: 64;
FRAME_MARKER :: 12;
WHITE_TEXEL :: u8.[255, 255, 255, 255];
SPRITE_TEXEL :: u8.[255, 203, 0, 255];
TILE_TEXELS :: u8.[255, 229, 148, 255,  251, 113, 101, 255,  65, 139, 213, 255,  65, 211, 175, 255];
TILE_QUAD :: Mesh_Vertex.[
    .{.{-0.75,  0.75, 0}, .{0, 0}}, .{.{-0.75, -0.75, 0}, .{0, 1}},
    .{.{ 0.75, -0.75, 0}, .{1, 1}}, .{.{ 0.75,  0.75, 0}, .{1, 0}}
];
FLOOR :: Mesh_Vertex.[
    .{.{-1, -2.5, -4}, .{0, 1}}, .{.{1, -2.5, -4}, .{1, 1}},
    .{.{ 1, -2.5, -16}, .{1, 0}}, .{.{-1, -2.5, -16}, .{0, 0}}
];

Drawing :: enum {
    SPRITE;
    MOSAIC;
    MESH;
}

Image :: struct {
    width, height: s32;
    pixels: [] u8;
    mipmaps: bool;
}

Focused_Scene :: struct {
    drawing: Drawing;
    width: s32 = WIDTH;
    height: s32 = HEIGHT;
    camera: m.Camera3D;
    near: float32 = 0.1;
    input: Mesh_Input;
    image: Image;
    copies: [] m.Mesh_Instance;
    transforms: [] m.Matrix;
    tints: [] m.Color;
    light: m.Directional_Light;
    filter: m.TextureFilter;
    explicit_white: bool;

    white: m.Texture2D;
    texture: m.Texture2D;
    mesh: Scene_Mesh;
    font: m.Font;
    material: m.Material;
    plain_material: m.Material;
    plain_transform: m.Matrix;
}

image_from :: (width: s32, height: s32, pixels: [] u8, mipmaps := false) -> Image {
    return .{width, height, pixels, mipmaps};
}

sprite_scene :: () -> Focused_Scene {
    scene := Focused_Scene.{drawing = .SPRITE, width = 320, height = 144};
    scene.image = image_from(1, 1, SPRITE_TEXEL);
    return scene;
}

mosaic_scene :: (explicit_white: bool) -> Focused_Scene {
    scene := Focused_Scene.{drawing = .MOSAIC, width = 640, height = 360, explicit_white = explicit_white};
    scene.camera = .{position = .{0, 0, 5}, fovy = 60};
    scene.input = mesh_input(TILE_QUAD, QUAD_INDICES, lit = false);
    scene.image = image_from(2, 2, TILE_TEXELS);
    scene.copies = NewArray(4, m.Mesh_Instance);
    for *copy, i: scene.copies {
        x := 1.6 + cast(float32) (i % 2) * 0.8;
        y := 0.4 - cast(float32) (i / 2) * 0.8;
        copy.transform = .{x_axis = .{0.44, 0, 0}, y_axis = .{0, 0.44, 0}, offset = .{x, y, 0}};
    }
    return scene;
}

matched_scene :: (lit: bool) -> Focused_Scene {
    scene := Focused_Scene.{drawing = .MESH, width = 800, height = 600, light = LIGHT};
    scene.camera = .{target = .{0, 0, -1}, fovy = 60};
    surfaces := surface();
    vertices: [SURFACE_COUNT] Mesh_Vertex;
    for *vertex, i: vertices vertex.* = .{surfaces[i].position, surfaces[i].uv};
    scene.input = mesh_input(array_copy(vertices), INDICES, lit);
    if lit for *vertex, i: scene.input.lit_vertices vertex.* = surfaces[i];
    scene.image = image_from(1, 1, TEXEL);
    if !lit scene.image.pixels = OPAQUE_TEXEL;
    scene.copies = NewArray(1025, m.Mesh_Instance);
    for *copy, i: scene.copies {
        copy.transform = .{offset = .{cast(float32) (i % 41 - 20) * 7, cast(float32) (i / 41 - 12) * 5, -110}};
        copy.tint = TINT;
    }
    return scene;
}

filtered_scene :: (filter: m.TextureFilter) -> Focused_Scene {
    scene := Focused_Scene.{drawing = .MESH, width = 384, height = 256, filter = filter};
    scene.camera = .{position = .{0, 0, 1}, target = .{0, 0, 0}, fovy = 90};
    scene.input = mesh_input(FLOOR, QUAD_INDICES, lit = false);
    scene.image = image_from(CHECKER_SIZE, CHECKER_SIZE, checker(), mipmaps = filter == .TRILINEAR);
    scene.copies = NewArray(3, m.Mesh_Instance);
    for *copy, i: scene.copies copy.transform = .{z_axis = .{cast(float32) (1 - i) * 120 / 128, 0, 1}};
    return scene;
}

checker :: () -> [] u8 {
    pixels := NewArray(CHECKER_SIZE * CHECKER_SIZE * 4, u8);
    green := u8.[16, 48, 112, 208];
    for y: 0..CHECKER_SIZE - 1 {
        for x: 0..CHECKER_SIZE - 1 {
            texel := pixels.data + (y * CHECKER_SIZE + x) * 4;
            texel[0] = xx (240 * ((x + y) % 2));
            texel[1] = green[(x / 2) % 4];
            texel[2] = xx (40 + (y % 8) * 24);
            texel[3] = 255;
        }
    }
    return pixels;
}

grid_scene :: (grid: Grid, lit := false, tiled := false) -> Focused_Scene {
    TILE_SCALE :: 1.0 / 8;
    scene := Focused_Scene.{drawing = .MESH, camera = CAMERA, near = CLIP_NEAR, light = SURFACE_LIGHT};
    source := make_grid(grid);
    scene.input = mesh_input(source.vertices, source.indices, lit);
    scene.image = image_from(3, 2, array_copy(source.pixels));
    if !tiled return scene;
    scene.copies = NewArray(64, m.Mesh_Instance);
    for *copy, i: scene.copies {
        x := cast(float32) (160 * (i % 8) - 560);
        y := cast(float32) (315 - 90 * (i / 8));
        copy.transform = .{.{TILE_SCALE, 0, 0}, .{0, TILE_SCALE, 0}, .{0, 0, TILE_SCALE}, .{x, y, -315}};
    }
    return scene;
}

focused_scene :: (name: string) -> Focused_Scene {
    if name == {
        case "caller-motion";      return sprite_scene();
        case "caller-scene";       return mosaic_scene(explicit_white = false);
        case "caller-scene-white"; return mosaic_scene(explicit_white = true);
        case "matched-lit";        return matched_scene(lit = true);
        case "matched-unlit";      return matched_scene(lit = false);
        case "nearest";            return filtered_scene(.POINT);
        case "linear";             return filtered_scene(.BILINEAR);
        case "trilinear";          return filtered_scene(.TRILINEAR);
        case "grid-lit";           return grid_scene(LARGE, lit = true);
        case "grid-unlit";         return grid_scene(LARGE);
        case "grid-tiled";         return grid_scene(SMALL, tiled = true);
    }
    check(false, "unknown focused workload");
    return .{};
}

prepare_copies :: (scene: *Focused_Scene) {
    scene.transforms = NewArray(scene.copies.count, m.Matrix);
    scene.tints = NewArray(scene.copies.count, m.Color);
    for scene.copies scene.transforms[it_index], scene.tints[it_index] = matrix_of(it.transform), it.tint;
}

prepared :: (scene: Focused_Scene) -> Focused_Scene {
    MINT :: m.Color.{65, 211, 175, 255};
    result := scene;
    result.material = showing(scene.texture);
    result.plain_material = ifx scene.explicit_white then showing(scene.white, MINT) else colored(MINT);
    result.plain_transform = m.matrix_translate(-2, 0, 0);
    return result;
}

draw :: (scene: Focused_Scene) {
    if scene.drawing == .SPRITE {
        accept(#code m.draw_texture(scene.texture, .{20, 75}, 0, 12));
        draw_label(scene, "30 FPS", .{16, 16}, m.RAYWHITE);
        return;
    }
    accept(#code m.begin_mode_3d(scene.camera));
    if scene.drawing == .MOSAIC draw_mosaic(scene);
    else draw_meshes(scene);
    accept(#code m.end_mode_3d());
    if scene.drawing == .MOSAIC draw_label(scene, "Scroll to zoom", .{236, 16}, m.WHITE);
}

draw_label :: (scene: Focused_Scene, text: string, position: m.Vector2, color: m.Color) {
    accept(#code m.draw_text(scene.font, text, position, xx (scene.font.base_size * 2), 0, color));
}

draw_mosaic :: (scene: Focused_Scene) {
    quad := scene.mesh.unlit_mesh;
    accept(#code m.draw_mesh(quad, scene.plain_material, scene.plain_transform));
    accept(#code m.draw_mesh(quad, scene.material, m.matrix_identity()));
    accept(#code m.draw_mesh_instanced(quad, scene.material, scene.transforms, scene.tints));
}

draw_meshes :: (scene: Focused_Scene) {
    mesh := scene.mesh;
    if !scene.copies.count {
        if mesh.lit accept(#code m.draw_lit_mesh(mesh.lit_mesh, scene.texture, scene.light));
        else accept(#code m.draw_mesh(mesh.unlit_mesh, scene.material, m.matrix_identity()));
        return;
    }
    if mesh.lit accept(#code m.draw_lit_mesh_instances(mesh.lit_mesh, scene.texture, scene.copies, scene.light));
    else accept(#code m.draw_mesh_instanced(mesh.unlit_mesh, scene.material, scene.transforms, scene.tints));
}

view_hash :: (values: [] $T) -> u64 {
    return fnv1a_hash(values.data, values.count * size_of(T));
}

scene_fingerprint :: (scene: *Focused_Scene) -> string {
    input := scene.input;
    numbers: [12] float32;
    if scene.drawing != .SPRITE numbers = camera_numbers(scene.camera, scene.near, CLIP_FAR);
    return sprint("%:%:%:%:%:%", ifx input.lit then view_hash(input.lit_vertices) else view_hash(input.vertices),
                  view_hash(input.indices), view_hash(scene.image.pixels), view_hash(numbers),
                  view_hash(scene.copies), fnv1a_hash(*scene.light, size_of(m.Directional_Light)));
}

averaged_levels :: (image: Image) -> [] u8, levels: s32 {
    check(image.width == CHECKER_SIZE && image.height == CHECKER_SIZE, "average the levels of the checker image");
    pixels: [..] u8;
    array_add(*pixels, ..image.pixels);
    levels: s32 = 1;
    larger, side := 0, cast(s64) image.width;
    while side > 1 {
        next := pixels.count;
        row := side * 4;
        for y: 0..side / 2 - 1 {
            for x: 0..side / 2 - 1 {
                corner := larger + 2 * y * row + 2 * x * 4;
                for channel: corner..corner + 3 {
                    sum := cast(s64) pixels[channel] + pixels[channel + 4] + pixels[channel + row] + pixels[channel + row + 4];
                    array_add(*pixels, xx ((sum + 2) / 4));
                }
            }
        }
        larger = next;
        side /= 2;
        levels += 1;
    }
    return pixels, levels;
}

upload_image :: (image: Image, filter := m.TextureFilter.POINT) -> m.Texture2D {
    source := m.Image.{data = image.pixels, width = image.width, height = image.height};
    if image.mipmaps source.data, source.mipmaps = averaged_levels(image);
    defer if image.mipmaps free(source.data.data);
    texture, error := m.load_texture_from_image(source);
    check(texture.id && !error, error);
    accept(#code m.set_texture_filter(texture, filter));
    accept(#code m.set_texture_wrap(texture, .CLAMP));
    return texture;
}

settle_uploads :: () {
    target, error := m.load_render_texture(1, 1);
    check(target.id && !error, error);
    check(m.unload_render_texture(target), "release settling target");
}

open_scene :: (config: Compare_Config, width: s32, height: s32) -> string {
    paced := config.mode == "normal";
    title := sprint("mrknlib focused comparison %", Win.GetCurrentProcessId());
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", temp_c_string(ifx paced then "1" else "0")) != 0,
          "set window activation hint");
    m.set_config_flags(.WINDOW_RESIZABLE);
    accept(#code m.init_window(width, height, title));
    m.set_exit_key(.NULL);
    deadline := Win.GetTickCount64() + 5000;
    while paced && !foreground() && Win.GetTickCount64() < deadline {
        m.poll_input_events();
        sleep_milliseconds(10);
    }
    check(!paced || foreground(), "Missing foreground presentation. Focus the comparison window.");
    return title;
}

main :: () {
    config := compare_config();
    inspect := config.mode == "check";
    serialized := inspect || config.mode == "serialized";

    generation_start := ticks();
    scene := focused_scene(config.selection);
    generation := ticks() - generation_start;
    prepare_copies(*scene);
    fingerprint := scene_fingerprint(*scene);

    window_start := ticks();
    title := open_scene(config, scene.width, scene.height);
    check(m.set_clip_planes(scene.near, CLIP_FAR), "set clip planes");
    scene.white = upload_image(image_from(1, 1, WHITE_TEXEL));
    error: string;
    if scene.drawing != .MESH scene.font, error = m.load_font("assets/fonts/6x13.bdf");
    check(!error, error);
    mipmapped: m.Texture2D;
    if inspect && scene.image.width == CHECKER_SIZE {
        reference := scene.image;
        reference.mipmaps = true;
        mipmapped = upload_image(reference, scene.filter);
    }
    settle_uploads();
    window := ticks() - window_start;
    ready := native_work();

    texture_start := ticks();
    scene.texture = upload_image(scene.image, scene.filter);
    texture := ticks() - texture_start;
    settle_uploads();
    textured := native_work();
    mesh_start := ticks();
    if scene.input.indices.count scene.mesh = create_scene_mesh(scene.input);
    upload := ticks() - mesh_start;
    uploaded := native_work();
    uploads := m.bench_state().uploads;

    compare_device();
    write_setup(generation, window, texture, upload);
    compare_case(config.selection, fingerprint, ifx inspect then CHECK_FRAMES else 0);

    for 1..config.warmup {
        m.bench_native().traced_frame = ifx !inspect && it == config.warmup then 1 else 0;
        scene_frame(scene, frame_background(FRAME_MARKER), serialized);
    }
    m.bench_native().traced_frame = 0;
    if !serialized compare_drain();
    warm := native_work();
    samples := NewArray(ifx inspect then CHECK_FRAMES else config.count, Compare_Frame);
    drawn_texture := scene.texture;
    first := ticks();
    for *sample, i: samples {
        marker: u8 = FRAME_MARKER;
        if inspect {
            marker += xx i;
            m.bench_native().traced_frame = i + 1;
            if i == 1 && mipmapped.id scene.texture = mipmapped;
        }
        sample.* = scene_frame(scene, frame_background(marker), serialized);
        if inspect save_scene(title, tprint("%/%-%.bmp", config.output, config.selection, i + 1), scene.width, scene.height, marker);
    }
    end := end_comparison(config.mode);
    measured := native_work();
    check(m.bench_state().uploads == uploads, "a mesh was uploaded after setup");

    write_case(first, end, samples);
    write_native("ready", ready);
    write_native("textured", textured);
    write_native("uploaded", uploaded);
    write_native("warm", warm);
    write_native("measured", measured);
    write_native_draws();
    write_memory();
    if scene.input.indices.count release_scene_mesh(scene.mesh);
    if mipmapped.id check(m.unload_texture(mipmapped), "release mipmapped reference texture");
    if scene.drawing != .MESH check(m.unload_font(scene.font), "release scene font");
    check(m.unload_texture(drawn_texture) && m.unload_texture(scene.white), "release scene textures");
    m.close_window();
    check(!m.renderer_info().active && m.window_should_close(), "window and renderer close");
    print("PASS\n");
}
