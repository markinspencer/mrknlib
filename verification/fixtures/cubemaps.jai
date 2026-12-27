#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";

TITLE :: "mrknlib cubemaps";
WIDTH :: 400;
HEIGHT :: 200;
VULKAN :: #run DRAWING_RENDERER != .D3D12;

BRICK :: Color.{200, 100, 50, 255};
FLAT :: "A samplerCube needs a cubemap from load_texture_cubemap(). This texture is flat.";
IS_CUBEMAP :: "This texture is a cubemap. Only a samplerCube in a shader can show it. Provide a flat texture here.";
NEEDS_VULKAN :: "load_texture_cubemap() needs the Vulkan renderer. Direct3D 12 does not support it yet.";

Side :: struct {
    letter: u8;
    towards, right, down: Vector3;
}

SIDES :: Side.[
    .{#char "R", .{1, 0, 0}, .{0, 0, -1}, .{0, -1, 0}},
    .{#char "L", .{-1, 0, 0}, .{0, 0, 1}, .{0, -1, 0}},
    .{#char "U", .{0, 1, 0}, .{1, 0, 0}, .{0, 0, 1}},
    .{#char "D", .{0, -1, 0}, .{1, 0, 0}, .{0, 0, -1}},
    .{#char "F", .{0, 0, 1}, .{1, 0, 0}, .{0, -1, 0}},
    .{#char "B", .{0, 0, -1}, .{-1, 0, 0}, .{0, -1, 0}}
];

Layout_Picture :: struct {
    layout: CubemapLayout;
    rows: [] string;
}

LAYOUTS :: Layout_Picture.[
    .{.LINE_VERTICAL, .["R", "L", "U", "D", "F", "B"]},
    .{.LINE_HORIZONTAL, .["RLUDFB"]},
    .{.CROSS_THREE_BY_FOUR, .[".U.", "FRB", ".D.", ".L."]},
    .{.CROSS_FOUR_BY_THREE, .[".U..", "LFRB", ".D.."]}
];

LOOK :: #string GLSL
#version 330
uniform samplerCube sky;
uniform vec3 direction;
uniform float level;
out vec4 finalColor;
void main() { finalColor = textureLod(sky, direction, level); }
GLSL

SKY_VERTEX :: #string GLSL
#version 330
in vec3 vertexPosition;
uniform mat4 mvp;
uniform mat4 matModel;
out vec3 direction;
void main() {
    direction = mat3(matModel)*vertexPosition;
    gl_Position = (mvp*vec4(vertexPosition, 1.0)).xyww;
}
GLSL

SKY_FRAGMENT :: #string GLSL
#version 330
in vec3 direction;
uniform samplerCube sky;
out vec4 finalColor;
void main() { finalColor = texture(sky, direction); }
GLSL

FOUR_MAPS :: #string GLSL
#version 330
in vec2 fragTexCoord;
uniform sampler2D texture0;
uniform samplerCube environmentMap;
uniform samplerCube irradianceMap;
uniform samplerCube prefilterMap;
out vec4 finalColor;
void main() {
    vec3 up = vec3(0.0, 1.0, 0.0);
    int part = int(4.0*fragTexCoord.x);
    if (part == 0) finalColor = texture(texture0, vec2(0.5));
    if (part == 1) finalColor = texture(environmentMap, up);
    if (part == 2) finalColor = texture(irradianceMap, up);
    if (part == 3) finalColor = textureLod(prefilterMap, up, 1.0);
}
GLSL

VERTEX_LOOK :: #string GLSL
#version 330
in vec3 vertexPosition;
uniform mat4 mvp;
uniform samplerCube sky;
out vec4 seen;
void main() {
    seen = textureLod(sky, vec3(0.0, 0.0, 1.0), 0.0);
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

SHOW_SEEN :: #string GLSL
#version 330
in vec4 seen;
uniform samplerCube sky;
out vec4 finalColor;
void main() { finalColor = gl_FragCoord.x < 20.0 ? seen : texture(sky, vec3(1.0, 0.0, 0.0)); }
GLSL

OLD_LOOK :: #string GLSL
#version 330
uniform samplerCube sky;
out vec4 finalColor;
void main() { finalColor = textureCube(sky, vec3(0.0, -1.0, 0.0)); }
GLSL

look: Shader;
sky_shader: Shader;

side_color :: (side: s64, right: bool, down: bool) -> Color {
    return .{xx (20 + side * 40), ifx right then 220 else 20, ifx down then 200 else 40, 255};
}

layout_image :: (picture: Layout_Picture) -> Image {
    EDGE :: 2;
    image := gen_image_color(EDGE * picture.rows[0].count, EDGE * picture.rows.count, HIDDEN);
    for row, y: picture.rows for letter, x: cast([] u8) row for side, number: SIDES if side.letter == letter {
        for down: 0..EDGE - 1 for right: 0..EDGE - 1 {
            image_draw_pixel(*image, x * EDGE + right, y * EDGE + down, side_color(number, right == 1, down == 1));
        }
    }
    return image;
}

line_of :: (color: Color, edge: int) -> Image {
    return gen_image_color(6 * edge, edge, color);
}

cubemap_of :: (image: Image, layout := CubemapLayout.AUTO_DETECT) -> TextureCubemap {
    cubemap, error := load_texture_cubemap(image, layout);
    check(!error, error);
    unload_image(image);
    return cubemap;
}

shader_from :: (vertex: string, fragment: string) -> Shader {
    shader, error := load_shader_from_memory(vertex, fragment);
    check(is_shader_valid(shader) && !error, error);
    return shader;
}

location :: (shader: Shader, name: string) -> s32 {
    found, error := get_shader_location(shader, name);
    check(found >= 0 && !error, error);
    return found;
}

choose :: (shader: Shader, cubemap: TextureCubemap) {
    accept(#code set_shader_value_texture(shader, location(shader, "sky"), cubemap));
}

draw_look :: (direction: Vector3, x: int, y: int, level: float32 = 0) {
    accept(#code set_shader_value(look, location(look, "direction"), direction));
    accept(#code set_shader_value(look, location(look, "level"), level));
    accept(#code draw_rectangle(x, y, 10, 10, WHITE));
}

expect_look :: (x: int, y: int, color: Color) {
    paint(*expected, x, y, 10, 10, color);
}

check_layouts :: () {
    cubemaps: [2 * LAYOUTS.count] TextureCubemap;
    for picture, row: LAYOUTS for automatic: 0..1 {
        image := layout_image(picture);
        before := image_copy(image);
        cubemap, error := load_texture_cubemap(image, ifx automatic then .AUTO_DETECT else picture.layout);
        check(!error, error);
        check(!memcmp(image.data.data, before.data.data, before.data.count), "load_texture_cubemap leaves the image alone");
        check(is_texture_valid(cubemap) && cubemap.width == 2 && cubemap.height == 2 && cubemap.mipmaps == 1 && cubemap.format == .UNCOMPRESSED_R8G8B8A8,
              "a cubemap is as wide and as high as one of its sides");
        accept(#code set_texture_filter(cubemap, .POINT));
        cubemaps[2 * row + automatic] = cubemap;
        unload_image(before);
        unload_image(image);
    }
    start_frame();
    for cubemap, row: cubemaps {
        choose(look, cubemap);
        accept(#code begin_shader_mode(look));
        for side, number: SIDES for quarter: 0..3 {
            right, down := (quarter & 1) != 0, (quarter & 2) != 0;
            x, y := 10 * (4 * number + quarter), 12 * row;
            draw_look(side.towards + side.right * (ifx right then 0.5 else -0.5) + side.down * (ifx down then 0.5 else -0.5), x, y);
            expect_look(x, y, side_color(number, right, down));
        }
        accept(#code end_shader_mode());
    }
    show("layouts");
    for cubemaps accept(#code unload_texture(it));
}

seen_color :: (forward: Vector3, up: Vector3, right_half: bool, lower_half: bool) -> Color {
    across := cross_product(forward, up) * (ifx right_half then 1.0 else -1.0);
    below := up * (ifx lower_half then -1.0 else 1.0);
    for side, number: SIDES if dot_product(side.towards, forward) > 0.5 {
        towards := across + below;
        return side_color(number, dot_product(towards, side.right) > 0, dot_product(towards, side.down) > 0);
    }
    return HIDDEN;
}

expect_view :: (x: int, y: int, width: int, height: int, forward: Vector3, up: Vector3) {
    half_width, half_height := width / 2, height / 2;
    for lower: 0..1 for right: 0..1 {
        paint(*expected, x + right * half_width, y + lower * half_height, half_width, half_height, seen_color(forward, up, right == 1, lower == 1));
    }
}

check_sky :: () {
    FAR_CORNER :: Vector3.{30, -20, 50};
    HALF_VIEW :: 0.5;
    sky, error := load_model_from_mesh(gen_mesh_cube(1, 1, 1));
    check(!error, error);
    cubemap := cubemap_of(layout_image(LAYOUTS[3]));
    accept(#code set_texture_filter(cubemap, .POINT));
    sky.materials[0].shader = sky_shader;
    sky.materials[0].shader.locs[ShaderLocationIndex.MAP_CUBEMAP] = location(sky_shader, "sky");
    accept(#code set_material_texture(*sky.materials[0], .CUBEMAP, cubemap));

    looking :: (forward: Vector3, up: Vector3) -> Camera3D {
        return .{position = FAR_CORNER, target = FAR_CORNER + forward, up = up, fovy = 2 * atan(HALF_VIEW) * RAD2DEG, projection = .PERSPECTIVE};
    }
    draw_sky :: (sky: Model) #expand {
        accept(#code draw_model(sky, FAR_CORNER, .{0, 1, 0}, 0, .{-1, -1, -1}));
    }
    draw_box :: (forward: Vector3) #expand {
        accept(#code draw_cube(FAR_CORNER + forward * 2.4, .{0.8, 0.8, 0.8}, BRICK));
    }

    targets: [6] RenderTexture2D;
    for * targets it.* = new_target(100, 100);
    start_frame();
    for side, number: SIDES {
        up := ifx side.towards.y then Vector3.{0, 0, 1} else .{0, 1, 0};
        accept(#code begin_texture_mode(targets[number]));
        accept(#code clear_background(HIDDEN));
        accept(#code begin_mode_3d(looking(side.towards, up)));
        sky_first := number % 2 == 1;
        if sky_first draw_sky(sky);
        draw_box(side.towards);
        if !sky_first draw_sky(sky);
        accept(#code end_mode_3d());
        accept(#code end_texture_mode());
        x, y := 100 * (number % 3), 100 * (number / 3);
        accept(#code draw_texture(targets[number].texture, x, y));
        expect_view(x, y, 100, 100, side.towards, up);
        paint(*expected, x + 30, y + 30, 40, 40, BRICK);
    }
    show("sky-in-every-direction");

    start_frame();
    accept(#code begin_scissor_mode(0, 0, 400, 200));
    accept(#code begin_mode_3d(looking(.{0, 0, -1}, .{0, 1, 0})));
    draw_box(.{0, 0, -1});
    draw_sky(sky);
    accept(#code end_mode_3d());
    accept(#code end_scissor_mode());
    if get_screen_width() == WIDTH {
        expect_view(0, 0, WIDTH, HEIGHT, .{0, 0, -1}, .{0, 1, 0});
        paint(*expected, 160, 60, 80, 80, BRICK);
        show("sky-in-the-window");
    } else accept(#code end_drawing());
    for targets accept(#code unload_render_texture(it));
    sky.materials[0].shader = .{};
    accept(#code unload_texture(cubemap));
    accept(#code unload_model(sky));
}

draw_square :: (material: Material, x: float32, y: float32, width: float32, height: float32) -> bool, string {
    corner := at(x, y + height, 100);
    ok, error := draw_mesh(square, material, matrix_multiply(matrix_scale(width, height, 1), matrix_translate(corner.x, corner.y, corner.z)));
    return ok, error;
}

square: Mesh;

levels_of :: (colors: [] Color) -> Image {
    EDGE :: 4;
    pixels: [..] Color;
    pixels.allocator = temp;
    for color, level: colors for 1..6 * (EDGE >> level) * (EDGE >> level) array_add(*pixels, color);
    return .{data = cast([] u8) .{pixels.count * size_of(Color), xx pixels.data}, width = EDGE, height = 6 * EDGE, mipmaps = xx colors.count};
}

check_maps_of_a_material :: () {
    using ShaderLocationIndex;
    shader := shader_from("", FOUR_MAPS);
    shader.locs[MAP_CUBEMAP] = location(shader, "environmentMap");
    shader.locs[MAP_IRRADIANCE] = location(shader, "irradianceMap");
    shader.locs[MAP_PREFILTER] = location(shader, "prefilterMap");
    material := load_material_default();
    material.shader = shader;
    flat := gold_texture();
    environment, irradiance := cubemap_of(line_of(SKYBLUE, 4)), cubemap_of(line_of(LIME, 1));
    prefilter := cubemap_of(levels_of(.[HIDDEN, VIOLET, HIDDEN]), .LINE_VERTICAL);
    check(prefilter.mipmaps == 3, "a cubemap keeps the levels of its image");
    accept(#code set_material_texture(*material, .DIFFUSE, flat));
    accept(#code set_material_texture(*material, .CUBEMAP, environment));
    accept(#code set_material_texture(*material, .IRRADIANCE, irradiance));
    accept(#code set_material_texture(*material, .PREFILTER, prefilter));

    start_frame();
    accept(#code begin_mode_3d(window_camera()));
    accept(#code draw_square(material, 10, 10, 80, 20));
    material.maps[MaterialMapIndex.IRRADIANCE].texture = .{};
    accept(#code draw_square(material, 10, 40, 80, 20));
    material.maps[MaterialMapIndex.IRRADIANCE].texture = flat;
    refuse(FLAT, #code draw_square(material, 100, 10, 80, 20));
    material.maps[MaterialMapIndex.IRRADIANCE].texture = irradiance;
    material.maps[MaterialMapIndex.DIFFUSE].texture = environment;
    refuse(IS_CUBEMAP, #code draw_square(material, 100, 10, 80, 20));
    material.shader = .{};
    refuse(IS_CUBEMAP, #code draw_square(material, 100, 10, 80, 20));
    material.maps[MaterialMapIndex.DIFFUSE].texture = flat;
    accept(#code draw_square(material, 100, 40, 80, 20));
    material.shader = shader;
    accept(#code end_mode_3d());
    for color, part: Color.[GOLD, SKYBLUE, LIME, VIOLET] {
        paint(*expected, 10 + 20 * part, 10, 20, 20, color);
        paint(*expected, 10 + 20 * part, 40, 20, 20, ifx part == 2 then BLACK else color);
    }
    paint(*expected, 100, 40, 80, 20, GOLD);
    show("maps-of-a-material");
    accept(#code unload_material(material));
    for Texture2D.[flat, environment, irradiance, prefilter] check(!is_texture_valid(it), "unload_material() unloads the cubemaps of the material");
}

check_levels_and_filters :: () {
    BRIGHT :: Color.{254, 0, 0, 255};
    halves := gen_image_color(12, 2, BLACK);
    accept(#code image_draw_rectangle(*halves, .{9, 0, 1, 2}, BRIGHT));
    smooth := cubemap_of(image_copy(halves));
    sharp := cubemap_of(halves);
    accept(#code set_texture_filter(sharp, .POINT));
    own_levels := cubemap_of(levels_of(.[RED, GREEN, BLUE]));
    uneven := layout_image(LAYOUTS[1]);
    for side, number: SIDES accept(#code image_draw_rectangle(*uneven, .{xx (2 * number), 0, 2, 2}, side_color(number, false, false)));
    accept(#code image_resize_nn(*uneven, 18, 3));
    accept(#code image_mipmaps(*uneven));
    built := cubemap_of(uneven);
    check(built.width == 3 && built.mipmaps == 2, "a side of 3 pixels has two levels");
    gray := gen_image_color(6, 1, .{90, 90, 90, 255});
    accept(#code image_format(*gray, .UNCOMPRESSED_GRAYSCALE));
    from_gray := cubemap_of(gray);

    start_frame();
    choose(look, smooth);
    accept(#code begin_shader_mode(look));
    draw_look(.{0, 0, 1}, 10, 10);
    expect_look(10, 10, .{127, 0, 0, 255});
    choose(look, sharp);
    draw_look(.{0.1, 0, 1}, 30, 10);
    draw_look(.{-0.1, 0, 1}, 50, 10);
    expect_look(30, 10, BRIGHT);
    expect_look(50, 10, BLACK);
    choose(look, own_levels);
    for color, level: Color.[RED, GREEN, BLUE] {
        draw_look(.{0, -1, 0}, 10 + 20 * level, 30, xx level);
        expect_look(10 + 20 * level, 30, color);
    }
    choose(look, built);
    for side, number: SIDES {
        draw_look(side.towards, 10 + 20 * number, 50, 1);
        expect_look(10 + 20 * number, 50, side_color(number, false, false));
    }
    choose(look, from_gray);
    draw_look(.{1, 0, 0}, 10, 70);
    expect_look(10, 70, .{90, 90, 90, 255});
    accept(#code end_shader_mode());
    show("levels-and-filters");
    for TextureCubemap.[smooth, sharp, own_levels, built, from_gray] accept(#code unload_texture(it));
}

check_stages :: () {
    both, old := shader_from(VERTEX_LOOK, SHOW_SEEN), shader_from("", OLD_LOOK);
    cubemap := cubemap_of(layout_image(LAYOUTS[0]));
    accept(#code set_texture_filter(cubemap, .POINT));
    choose(both, cubemap);
    choose(old, cubemap);
    start_frame();
    accept(#code begin_shader_mode(both));
    accept(#code draw_rectangle(10, 10, 20, 10, WHITE));
    accept(#code begin_shader_mode(old));
    accept(#code draw_rectangle(40, 10, 10, 10, WHITE));
    accept(#code end_shader_mode());
    paint(*expected, 10, 10, 10, 10, side_color(4, true, true));
    paint(*expected, 20, 10, 10, 10, side_color(0, true, true));
    paint(*expected, 40, 10, 10, 10, side_color(3, true, true));
    show("stages");
    accept(#code unload_texture(cubemap));
    accept(#code unload_shader(both));
    accept(#code unload_shader(old));
}

check_life_of_a_cubemap :: () {
    first, second := cubemap_of(line_of(ORANGE, 2)), cubemap_of(line_of(PURPLE, 2));
    fresh := shader_from("", LOOK);
    start_frame();
    accept(#code begin_shader_mode(fresh));
    accept(#code draw_rectangle(10, 10, 10, 10, WHITE));
    accept(#code end_shader_mode());
    expect_look(10, 10, BLACK);
    choose(look, first);
    accept(#code begin_shader_mode(look));
    draw_look(.{1, 0, 0}, 30, 10);
    expect_look(30, 10, ORANGE);
    accept(#code unload_texture(first));
    check(!is_texture_valid(first), "an unloaded cubemap is not valid");
    refuse("A texture of the active shader was unloaded. Give it another one with set_shader_value_texture().", #code draw_rectangle(50, 10, 10, 10, WHITE));
    refuse("Load the texture before set_shader_value_texture(). This one is empty or already unloaded.", #code set_shader_value_texture(look, location(look, "sky"), first));
    refuse("Provide a live texture. This one is empty or already unloaded.", #code unload_texture(first));
    choose(look, second);
    draw_look(.{1, 0, 0}, 70, 10);
    expect_look(70, 10, PURPLE);
    accept(#code end_shader_mode());

    material := Material.{shader = sky_shader, maps = MaterialMap.[.{color = WHITE}]};
    accept(#code set_shader_value_texture(sky_shader, location(sky_shader, "sky"), second));
    accept(#code unload_texture(second));
    accept(#code begin_mode_3d(window_camera()));
    refuse("Provide a live cubemap. This one is already unloaded.", #code draw_square(material, 100, 10, 80, 20));
    accept(#code end_mode_3d());
    show("life-of-a-cubemap");
    accept(#code unload_shader(fresh));
}

gold_texture :: () -> Texture2D {
    image := gen_image_color(4, 4, GOLD);
    defer unload_image(image);
    texture, error := load_texture_from_image(image);
    check(!error, error);
    return texture;
}

check_flat_calls :: () {
    cubemap := cubemap_of(line_of(HIDDEN, 4));
    flat := gold_texture();
    shader := shader_from("", "#version 330\nuniform sampler2D picture;\nout vec4 finalColor;\nvoid main() { finalColor = texture(picture, vec2(0.5)); }\n");
    refuse(IS_CUBEMAP, #code set_shader_value_texture(shader, location(shader, "picture"), cubemap));
    refuse(FLAT, #code set_shader_value_texture(look, location(look, "sky"), flat));
    refuse("Use set_shader_value_texture() for a sampler2D or samplerCube.", #code set_shader_value(look, location(look, "sky"), 7));
    white := line_of(WHITE, 4);
    defer unload_image(white);
    refuse(IS_CUBEMAP, #code update_texture(cubemap, white.data));
    refuse(IS_CUBEMAP, #code update_texture(cubemap, .{0, 0, 1, 1}, u8.[1, 2, 3, 4]));
    refuse(IS_CUBEMAP, #code gen_texture_mipmaps(*cubemap));
    refuse(IS_CUBEMAP, #code set_texture_wrap(cubemap, .REPEAT));
    refuse(IS_CUBEMAP, #code set_shapes_texture(cubemap, .{0, 0, 1, 1}));
    image, error := load_image_from_texture(cubemap);
    check(error == IS_CUBEMAP && !image.data.data, error);

    start_frame();
    refuse(IS_CUBEMAP, #code draw_texture(cubemap, 10, 10));
    refuse(IS_CUBEMAP, #code draw_texture_npatch(cubemap, .{source = .{0, 0, 4, 4}}, .{10, 10, 20, 20}, .{}, 0, WHITE));
    accept(#code begin_mode_3d(window_camera()));
    refuse(IS_CUBEMAP, #code draw_billboard(window_camera(), cubemap, at(30, 30, 100), 20, WHITE));
    accept(#code end_mode_3d());
    accept(#code set_shader_value_texture(shader, location(shader, "picture"), flat));
    accept(#code begin_shader_mode(shader));
    accept(#code draw_rectangle(50, 10, 10, 10, WHITE));
    accept(#code end_shader_mode());
    paint(*expected, 50, 10, 10, 10, GOLD);
    show("flat-calls");
    accept(#code unload_shader(shader));
    accept(#code unload_texture(flat));
    accept(#code unload_texture(cubemap));
}

refuse_image :: (reason: string, image: Image, layout: CubemapLayout) {
    cubemap, error := load_texture_cubemap(image, layout);
    check(!cubemap.id && error == reason, tprint("expected the error '%', got '%'", reason, error));
}

check_refused_images :: () {
    NO_FIT :: "The size of this image fits no cubemap. Use 6 equal squares in a line, or a cross of 4 by 3 or 3 by 4 squares.";
    Wrong :: struct { width, height: s64; layout: CubemapLayout; reason: string; }
    for Wrong.[
        .{8, 8, .AUTO_DETECT, NO_FIT}, .{25, 4, .AUTO_DETECT, NO_FIT}, .{4, 25, .AUTO_DETECT, NO_FIT}, .{5, 1, .AUTO_DETECT, NO_FIT},
        .{4, 25, .LINE_VERTICAL, "LINE_VERTICAL needs an image of 6 equal squares, one below the other."},
        .{24, 4, .LINE_VERTICAL, "LINE_VERTICAL needs an image of 6 equal squares, one below the other."},
        .{4, 24, .LINE_HORIZONTAL, "LINE_HORIZONTAL needs an image of 6 equal squares, one beside the other."},
        .{16, 12, .CROSS_THREE_BY_FOUR, "CROSS_THREE_BY_FOUR needs an image of 3 by 4 equal squares."},
        .{12, 16, .CROSS_FOUR_BY_THREE, "CROSS_FOUR_BY_THREE needs an image of 4 by 3 equal squares."},
        .{2, 1, .CROSS_FOUR_BY_THREE, "CROSS_FOUR_BY_THREE needs an image of 4 by 3 equal squares."}
    ] {
        image := gen_image_color(it.width, it.height, HIDDEN);
        refuse_image(it.reason, image, it.layout);
        unload_image(image);
    }
    line := line_of(HIDDEN, 4);
    refuse_image("Choose one of the CubemapLayout values.", line, cast(CubemapLayout) 5);
    refuse_image("Choose one of the CubemapLayout values.", line, cast(CubemapLayout) -1);
    short := line;
    short.data.count -= 1;
    refuse_image("The data is too short for the size, format and mipmaps of the image.", short, .AUTO_DETECT);
    unload_image(line);
}

check_direct3d12 :: () {
    line := line_of(HIDDEN, 4);
    refuse_image(NEEDS_VULKAN, line, .AUTO_DETECT);
    refuse_image(NEEDS_VULKAN, line, .LINE_VERTICAL);
    unload_image(line);
    start_frame();
    accept(#code draw_rectangle(10, 10, 20, 20, BRICK));
    paint(*expected, 10, 10, 20, 20, BRICK);
    show("refused");
}

check_all :: (name: string) {
    round = name;
    if VULKAN {
        look, sky_shader = shader_from("", LOOK), shader_from(SKY_VERTEX, SKY_FRAGMENT);
        square = .{vertex_count = 4, triangle_count = 2, vertices = .[0, 0, 0, 1, 0, 0, 1, 1, 0, 0, 1, 0], texcoords = .[0, 1, 1, 1, 1, 0, 0, 0],
                   indices = .[0, 1, 2, 0, 2, 3]};
        accept(#code upload_mesh(*square, false));
        check_layouts();
        check_sky();
        check_maps_of_a_material();
        check_levels_and_filters();
        check_stages();
        check_life_of_a_cubemap();
        check_flat_calls();
        check_refused_images();
        accept(#code unload_mesh(square));
        accept(#code unload_shader(look));
        accept(#code unload_shader(sky_shader));
    } else check_direct3d12();
    reset_temporary_storage();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: cubemaps.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    line := line_of(HIDDEN, 1);
    refuse_image(ifx VULKAN then "Call init_window() first." else NEEDS_VULKAN, line, .AUTO_DETECT);
    unload_image(line);
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("first");
    accept(#code set_window_size(420, 240));
    poll_input_events();
    check(get_screen_width() == 420 && get_screen_height() == 240, "the window did not take the new size");
    check_all("resized");
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("reopened");
    close_window();
    print("PASS cubemaps\n");
}
