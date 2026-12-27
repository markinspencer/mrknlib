#import "Basic";
#import "String";
#import "mrknlib";
Win :: #import "Windows";
capture :: #import,dir "capture";
#load "renderer_check.jai";

TITLE :: "mrknlib texture images";
WIDTH :: 320;
HEIGHT :: 200;
CELL :: 20;
BACKGROUND :: Color.{17, 24, 39, 255};

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

reject :: (texture: Texture2D, error: string, words: string) {
    check(!texture.id && !texture.width && contains(error, words), tprint("expected an error with '%', got % '%'", words, texture, error));
}

Format_Case :: struct {
    format: PixelFormat;
    bytes: [] u8;
    colors: [2] Color;
}

FORMATS :: Format_Case.[
    .{.UNCOMPRESSED_GRAYSCALE,         u8.[40, 200],                                  .[.{40, 40, 40, 255}, .{200, 200, 200, 255}]},
    .{.UNCOMPRESSED_GRAY_ALPHA,        u8.[90, 255, 250, 255],                        .[.{90, 90, 90, 255}, .{250, 250, 250, 255}]},
    .{.UNCOMPRESSED_R5G6B5,            u8.[0x00, 0xf8, 0xe0, 0x07],                   .[.{255, 0, 0, 255}, .{0, 255, 0, 255}]},
    .{.UNCOMPRESSED_R8G8B8,            u8.[12, 130, 240, 250, 128, 6],                .[.{12, 130, 240, 255}, .{250, 128, 6, 255}]},
    .{.UNCOMPRESSED_R5G5B5A1,          u8.[0x3f, 0x00, 0xc1, 0x07],                   .[.{0, 0, 255, 255}, .{0, 255, 0, 255}]},
    .{.UNCOMPRESSED_R4G4B4A4,          u8.[0x3f, 0xf0, 0xcf, 0x06],                   .[.{255, 0, 51, 255}, .{0, 102, 204, 255}]},
    .{.UNCOMPRESSED_R8G8B8A8,          u8.[201, 41, 19, 255, 21, 52, 207, 255],       .[.{201, 41, 19, 255}, .{21, 52, 207, 255}]},
    .{.UNCOMPRESSED_R16G16B16A16,      u8.[0, 0x3c, 0, 0, 0, 0x3c, 0, 0x3c,
                                           0, 0, 0, 0x3c, 0, 0x40, 0, 0x3c],          .[.{255, 0, 255, 255}, .{0, 255, 255, 255}]}
];

LEVEL_COLORS :: Color.[.{140, 60, 40, 255}, .{80, 120, 40, 255}, .{80, 60, 100, 255}];
LEVEL_EDGE :: 16;
LEVELS_TOP :: 60;

Scene :: struct {
    formats: [FORMATS.count] Texture2D;
    levels: Texture2D;
    quad: Mesh;
}

load_formats :: (scene: *Scene) {
    for FORMATS {
        image := Image.{width = 2, height = 1, format = it.format, data = it.bytes};
        texture, error := load_texture_from_image(image);
        check(is_texture_valid(texture), tprint("% %", it.format, error));
        check(texture.width == 2 && texture.height == 1 && texture.mipmaps == 1 && texture.format == .UNCOMPRESSED_R8G8B8A8,
              tprint("% became %", it.format, texture));
        scene.formats[it_index] = texture;
    }
}

leveled_image :: () -> Image {
    size, error := get_pixel_data_size(LEVEL_EDGE, LEVEL_EDGE, .UNCOMPRESSED_R8G8B8A8, LEVEL_COLORS.count);
    check(!error, error);
    image := Image.{NewArray(size, u8), LEVEL_EDGE, LEVEL_EDGE, LEVEL_COLORS.count, .UNCOMPRESSED_R8G8B8A8, context.allocator};
    for color, index: LEVEL_COLORS {
        level, ok := image_level(image, xx index);
        check(ok, "find a level");
        for y: 0..level.height - 1 for x: 0..level.width - 1 {
            pixel := (cast(*Color) level.data.data) + y * level.width + x;
            pixel.* = color;
        }
    }
    return image;
}

load_levels :: (scene: *Scene) {
    image := leveled_image();
    defer unload_image(image);
    texture, error := load_texture_from_image(image);
    check(texture.width == LEVEL_EDGE && texture.mipmaps == LEVEL_COLORS.count, tprint("% %", texture, error));
    scene.levels = texture;
    vertices := Mesh_Vertex.[.{.{-1, -1, 0}, .{0, 1}}, .{.{1, -1, 0}, .{1, 1}}, .{.{1, 1, 0}, .{1, 0}}, .{.{-1, 1, 0}, .{0, 0}}];
    scene.quad, error = create_mesh(vertices, u32.[0, 1, 2, 0, 2, 3]);
    check(!error, error);
}

draw_levels :: (scene: Scene) {
    if !scene.levels.id return;
    ok, error := begin_mode_3d(.{target = .{0, 0, -1}, fovy = 90});
    check(ok, error);
    for index: 0..3 {
        half := cast(float32) (LEVEL_EDGE >> index) / 2;
        placed := Transform3.{x_axis = .{half, 0, 0}, y_axis = .{0, half, 0},
                              offset = .{index * CELL + half - WIDTH / 2, HEIGHT / 2 - LEVELS_TOP - half, -HEIGHT / 2}};
        ok, error = draw_mesh(scene.quad, scene.levels, .TRILINEAR, transform = placed);
        check(ok, error);
    }
    ok, error = end_mode_3d();
    check(ok, error);
}

draw :: (scene: Scene) {
    ok, error := begin_drawing();
    check(ok, error);
    clear_background(BACKGROUND);
    draw_levels(scene);
    for scene.formats {
        ok, error = draw_texture(it, .{0, 0, 2, 1}, .{xx (it_index * 2 * CELL), 0, 2 * CELL, CELL}, .{}, 0);
        check(ok, error);
    }
    ok, error = end_drawing();
    check(ok, error);
    reset_temporary_storage();
}

read :: (texture: Texture2D) -> Image {
    image, error := load_image_from_texture(texture);
    check(!error && image.width == texture.width && image.height == texture.height && image.format == texture.format,
          tprint("read % as % (%)", texture, image.format, error));
    return image;
}

check_colors :: (texture: Texture2D, expected: [] Color, name: string) {
    image := read(texture);
    defer unload_image(image);
    colors := cast(*Color) image.data.data;
    check(image.data.count == expected.count * size_of(Color), name);
    for expected {
        actual := colors[it_index];
        check(memcmp(*actual, *it, size_of(Color)) == 0, tprint("% pixel % is %, expected %", name, it_index, actual, it));
    }
}

check_uploaded_pixels :: () {
    pixels := Color.[.{10, 20, 30, 40}, .{250, 1, 2, 0}, .{0, 0, 0, 255}, .{255, 254, 253, 252}, .{7, 8, 9, 1}, .{90, 80, 70, 60}];
    texture, error := load_texture_from_image(.{width = 3, height = 2, data = .{size_of(type_of(pixels)), cast(*u8) pixels.data}});
    check(!error, error);
    check_colors(texture, pixels, "uploaded texture");
    unload_texture(texture);
    image:, error = load_image_from_texture(texture);
    check(!image.data.data && contains(error, "live texture"), error);
}

FIRST_PICTURE :: Color.[.{200, 100, 50, 255}, .{0, 0, 0, 0}, .{0, 0, 0, 0},
                        .{0, 0, 0, 0},         .{0, 0, 0, 0}, .{250, 130, 10, 51}];
SECOND_PICTURE :: Color.[.{200, 100, 50, 255}, .{0, 228, 48, 255}, .{0, 0, 0, 0},
                         .{0, 0, 0, 0},         .{0, 0, 0, 0},     .{250, 130, 10, 51}];

draw_first_picture :: (target: RenderTexture2D) {
    ok, error := begin_texture_mode(target);
    check(ok, error);
    clear_background(BLANK);
    draw_rectangle(0, 0, 1, 1, .{200, 100, 50, 255});
    draw_rectangle(2, 1, 1, 1, .{250, 130, 10, 51});
    ok, error = end_texture_mode();
    check(ok, error);
}

add_a_green_corner :: (target: RenderTexture2D) {
    begin_texture_mode(target);
    if DRAWING_RENDERER == .D3D12 {
        clear_background(BLANK);
        draw_rectangle(0, 0, 1, 1, .{200, 100, 50, 255});
        draw_rectangle(2, 1, 1, 1, .{250, 130, 10, 51});
    }
    draw_rectangle(1, 0, 1, 1, GREEN);
    end_texture_mode();
}

check_target_pictures :: () {
    target, error := load_render_texture(3, 2);
    check(!error, error);
    image:, error = load_image_from_texture(target.texture);
    check(!image.data.data && contains(error, "no contents"), error);
    ok:, error = begin_texture_mode(target);
    check(ok, error);
    image, error = load_image_from_texture(target.texture);
    check(!image.data.data && contains(error, "end_texture_mode"), error);
    end_texture_mode();

    draw_first_picture(target);
    if DRAWING_RENDERER == .VULKAN {
        check_colors(target.texture, FIRST_PICTURE, "target drawn before the first frame");
        read_between_the_drawings_of_a_frame(target);
    } else {
        image, error = load_image_from_texture(target.texture);
        check(!image.data.data && contains(error, "after end_drawing()"), error);
    }
    draw_first_picture(target);
    show_nothing_new();
    check_colors(target.texture, FIRST_PICTURE, "target after its frame");
    add_a_green_corner(target);
    show_nothing_new();
    check_colors(target.texture, SECOND_PICTURE, "target after another frame");
    ok, error = unload_render_texture(target);
    check(ok, error);
}

show_nothing_new :: () {
    begin_drawing();
    ok, error := end_drawing();
    check(ok, error);
}

read_between_the_drawings_of_a_frame :: (target: RenderTexture2D) {
    begin_drawing();
    clear_background(BACKGROUND);
    draw_rectangle(0, 0, 40, 40, GOLD);
    draw_texture(target.texture, .{0, 0, 3, 2}, .{40, 0, 60, 40}, .{}, 0);
    add_a_green_corner(target);
    image, error := load_image_from_texture(target.texture);
    check(!image.data.data && contains(error, "earlier picture"), error);
    ok:, error = end_drawing();
    check(ok, error);

    for 1..3 {
        begin_drawing();
        clear_background(BACKGROUND);
        draw_rectangle(0, 0, 40, 40, GOLD);
        draw_first_picture(target);
        add_a_green_corner(target);
        check_colors(target.texture, SECOND_PICTURE, "target inside a frame");
        draw_texture(target.texture, .{0, 0, 3, 2}, .{40, 0, 60, 40}, .{}, 0);
        draw_rectangle(100, 0, 40, 40, MAROON);
        ok, error = end_drawing();
        check(ok, error);
        check(frame_stats().native_draws == 4, tprint("count the early drawings as well, got %", frame_stats()));
    }
    check(capture.check_image(TITLE, tprint("%/read-inside-a-frame.bmp", output), WIDTH, HEIGHT, expected_around_the_reading), "keep the window drawings around a reading");
}

expected_around_the_reading :: (x: s64, y: s64) -> [3] u8 {
    color := BACKGROUND;
    if y < 40 && x < 40 color = GOLD;
    if y < 40 && x >= 100 && x < 140 color = MAROON;
    if y < 20 && x >= 40 && x < 60 color = SECOND_PICTURE[0];
    if y < 20 && x >= 60 && x < 80 color = SECOND_PICTURE[1];
    if y >= 20 && y < 40 && x >= 80 && x < 100 color = .{64, 45, 33, 255};
    return .[color.r, color.g, color.b];
}

output: string;

expected :: (x: s64, y: s64) -> [3] u8 {
    color := BACKGROUND;
    if y < CELL color = FORMATS[x / (2 * CELL)].colors[(x / CELL) % 2];
    index := x / CELL;
    size := LEVEL_EDGE >> index;
    if y >= LEVELS_TOP && y < LEVELS_TOP + size && index < 4 && (x % CELL) < size {
        color = LEVEL_COLORS[min(index, LEVEL_COLORS.count - 1)];
    }
    return .[color.r, color.g, color.b];
}

check_rejections :: () {
    four := u8.[1, 2, 3, 4];
    texture, error := load_texture_from_image(.{});
    reject(texture, error, "width and height");
    texture, error = load_texture_from_image(.{width = 2, height = 1, data = four});
    reject(texture, error, "too short");
    texture, error = load_texture_from_image(.{width = 4, height = 4, format = .COMPRESSED_DXT1_RGB, data = u8.[0, 0, 0, 0, 0, 0, 0, 0]});
    reject(texture, error, "Compressed");
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: texture_images.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    early, reason := load_texture_from_image(.{width = 1, height = 1, data = u8.[1, 2, 3, 4]});
    reject(early, reason, "init_window");
    ok, error := init_window(WIDTH, HEIGHT, TITLE);
    check(ok, error);
    check(set_clip_planes(0.1, 1000), "set clip planes");
    check_rejections();
    output = args[1];
    check_uploaded_pixels();
    check_target_pictures();
    scene: Scene;
    load_formats(*scene);
    load_levels(*scene);
    for 1..3 draw(scene);
    file := tprint("%/images.bmp", args[1]);
    check(capture.check_image(TITLE, file, WIDTH, HEIGHT, expected), file);
    close_window();
    print("PASS texture images\n");
}
