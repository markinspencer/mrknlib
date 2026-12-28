#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "mrknlib";
effects :: #import "mrknlib/effects";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
#load "unusable_numbers.jai";

TITLE :: "mrknlib own shaders";
WIDTH :: 400;
HEIGHT :: 200;
VULKAN :: #run DRAWING_RENDERER != .D3D12;

NO_SHADER :: "Provide a loaded shader. This one is empty or already unloaded.";
PURE_RED :: Color.{255, 0, 0, 255};
PURE_GREEN :: Color.{0, 255, 0, 255};
PURE_BLUE :: Color.{0, 0, 255, 255};
BRICK :: Color.{200, 100, 50, 255};
SWAPPED_BRICK :: Color.{50, 100, 200, 255};

SWAP :: #string GLSL
#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
out vec4 finalColor;
uniform sampler2D texture0;
void main() { finalColor = (texture(texture0, fragTexCoord)*fragColor).bgra; }
GLSL

SECOND_TEXTURE :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D texture0;
uniform sampler2D other;
void main() { finalColor = fragTexCoord.x < 0.5 ? texture(texture0, fragTexCoord) : texture(other, fragTexCoord); }
GLSL

NEARNESS :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D depth;
void main() { finalColor = texture(depth, fragTexCoord).r < 1.0 ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 0.0, 1.0); }
GLSL

LOWER_LEFT :: #string GLSL
// Two lines before the version
# version 330
out vec4 finalColor;
void main() { finalColor = vec4(gl_FragCoord.x < 30.0 ? 1.0 : 0.0, gl_FragCoord.y < 20.0 ? 1.0 : 0.0, 0.0, 1.0); }
GLSL

VALUES :: #string GLSL
#version 330
struct Light { bool enabled; vec3 color; };
out vec4 finalColor;
uniform int shown;
uniform float single;
uniform vec2 pair;
uniform vec3 triple;
uniform vec4 four;
uniform ivec3 wholes;
uniform uint positive;
uniform bool flag;
uniform vec3 list[3];
uniform float numbers[4];
uniform Light lights[2];
uniform mat4 matrix;
uniform float startNumber = 0.2;
uniform vec3 startColor = vec3(0.2, 0.4, 0.6);
uniform vec3 replaced = vec3(1.0, 0.0, 0.0);
void main() {
    vec3 color = vec3(0.0);
    if (shown == 0) color = vec3(single, 0.0, 0.0);
    if (shown == 1) color = vec3(pair, 0.0);
    if (shown == 2) color = triple;
    if (shown == 3) color = four.yzw;
    if (shown == 4) color = vec3(wholes)/255.0;
    if (shown == 5) color = vec3(0.0, float(positive)/255.0, 0.0);
    if (shown == 6) color = flag ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
    if (shown >= 7 && shown < 10) color = list[shown - 7];
    if (shown == 10) color = vec3(numbers[0], numbers[1], numbers[3]);
    if (shown == 11) color = lights[1].enabled ? lights[1].color : vec3(1.0);
    if (shown == 12) color = (matrix*vec4(0.2, 0.0, 0.0, 1.0)).xyz;
    if (shown == 13) color = vec3(0.0, 0.0, startNumber);
    if (shown == 14) color = startColor;
    if (shown == 15) color = replaced;
    finalColor = vec4(color, 1.0);
}
GLSL

MOVED_VERTICES :: #string GLSL
#version 330
in vec4 vertexColor;
in vec3 vertexPosition;
in vec3 vertexNormal;
in vec4 vertexTangent;
in mat4 instanceTransform;
out vec4 unread;
out vec3 normal;
out vec4 color;
uniform mat4 mvp;
uniform vec2 shift;
void main() {
    unread = vec4(0.5);
    normal = vertexNormal;
    color = vertexColor*vertexTangent.w;
    gl_Position = mvp*instanceTransform*vec4(vertexPosition + vec3(shift, 0.0), 1.0);
}
GLSL

JOINED_BY_NAME :: #string GLSL
#version 330
in vec4 color;
in vec3 normal;
out vec4 finalColor;
uniform vec2 shift;
void main() { finalColor = shift.x > 0.0 ? color : vec4(abs(normal), 1.0); }
GLSL

START_VALUES :: #string GLSL
#version 330
struct Lamp { bool on; vec3 color; };
struct Room { mat3 turn; Lamp lamps[2]; };
out vec4 finalColor;
uniform int shown;
uniform Lamp single = Lamp(true, vec3(0.2, 0.4, 0.8));
uniform Lamp several[2] = Lamp[2](Lamp(true, vec3(0.2, 0.0, 0.0)), Lamp(true, vec3(0.0, 0.4, 0.8)));
uniform Room room = Room(mat3(0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0), Lamp[2](Lamp(false, vec3(1.0)), Lamp(true, vec3(0.4, 0.8, 0.2))));
void main() {
    vec3 color = single.on ? single.color : vec3(1.0);
    if (shown == 1) color = several[0].on && several[1].on ? several[0].color + several[1].color : vec3(1.0);
    if (shown == 2) color = !room.lamps[0].on && room.lamps[1].on ? room.turn*room.lamps[1].color : vec3(1.0);
    finalColor = vec4(color, 1.0);
}
GLSL

COORDINATES :: #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
void main() { finalColor = vec4(floor(4.0*fragTexCoord)/5.0, 0.2, 1.0); }
GLSL

PASSES_GAIN :: #string GLSL
#version 330
in vec3 vertexPosition;
uniform mat4 mvp;
uniform float gain = 0.2;
out float passed;
void main() { passed = gain; gl_Position = mvp*vec4(vertexPosition, 1.0); }
GLSL

NUMBERS :: #string GLSL
#version 330
out vec4 finalColor;
uniform int shown;
uniform uint positive;
uniform ivec2 pair;
uniform vec3 color;
uniform bool flag;
void main() {
    finalColor = vec4(float(positive)/255.0, vec2(pair)/255.0, 1.0);
    if (shown == 1) finalColor = vec4(color, 1.0);
    if (shown == 2) finalColor = flag ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 0.0, 1.0);
}
GLSL

swap: Shader;
bricks: Texture2D;
warning: string;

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

set :: (shader: Shader, name: string, value: $T) {
    accept(#code set_shader_value(shader, location(shader, name), value));
}

begin :: (shader: Shader) { accept(#code begin_shader_mode(shader)); }
end :: () { accept(#code end_shader_mode()); }

fill :: (x: int, y: int, width: int, height: int, color: Color, shown: Color) {
    accept(#code draw_rectangle(x, y, width, height, color));
    paint(*expected, x, y, width, height, shown);
}

solid_texture :: (color: Color, size := 10) -> Texture2D {
    image := gen_image_color(size, size, color);
    texture, error := load_texture_from_image(image);
    check(!error, error);
    unload_image(image);
    return texture;
}

check_shapes_and_pictures :: () {
    start_frame();
    fill(0, 0, 20, 20, BRICK, BRICK);
    accept(#code draw_texture(bricks, 200, 0, WHITE));
    paint(*expected, 200, 0, 10, 10, BRICK);
    begin(swap);
    fill(20, 0, 20, 20, BRICK, SWAPPED_BRICK);
    accept(#code draw_texture(bricks, 40, 0, WHITE));
    paint(*expected, 40, 0, 10, 10, SWAPPED_BRICK);
    accept(#code draw_texture(bricks, .{0, 0, -10, 10}, .{60, 0, 20, 20}, .{0, 0}, 0, .{255, 0, 255, 255}));
    paint(*expected, 60, 0, 20, 20, .{50, 0, 200, 255});
    accept(#code draw_line(.{100, 0.5}, .{140, 0.5}, BRICK));
    paint(*expected, 100, 0, 40, 1, SWAPPED_BRICK);
    accept(#code draw_line(.{100, 10}, .{140, 10}, 4, BRICK));
    paint(*expected, 100, 8, 40, 4, SWAPPED_BRICK);
    accept(#code draw_rectangle_lines(150, 0, 10, 10, BRICK));
    paint(*expected, 150, 0, 10, 10, SWAPPED_BRICK);
    paint(*expected, 151, 1, 8, 8, BACKGROUND);
    end();
    accept(#code draw_texture(bricks, 220, 0, WHITE));
    paint(*expected, 220, 0, 10, 10, BRICK);
    fill(170, 0, 20, 20, BRICK, BRICK);
    show("shapes");

    start_frame();
    begin(swap);
    accept(#code draw_rectangle(60, 30, 20, 20, HIDDEN));
    accept(#code clear_background(BACKGROUND));
    start_picture(*expected, get_screen_width(), get_screen_height(), BACKGROUND);
    fill(0, 30, 20, 20, BRICK, SWAPPED_BRICK);
    end();
    show("cleared");
}

check_unusable_numbers :: () {
    start_frame();
    begin(swap);
    for shapes: Texture2D.[.{}, bricks] {
        accept(#code set_shapes_texture(shapes, .{0, 0, 10, 10}));
        draw_with_unusable_numbers(WHITE);
        accept(#code begin_mode_2d(.{offset = .{10, 10}, zoom = 2}));
        draw_with_unusable_numbers(WHITE);
        accept(#code end_mode_2d());
        accept(#code begin_mode_3d(window_camera()));
        refuse("Call end_mode_3d() before draw_circle().", #code draw_circle(.{0, 0}, FLOAT32_NAN, WHITE));
        refuse("Call end_mode_3d() before draw_circle_lines().", #code draw_circle_lines(.{0, 0}, FLOAT32_NAN, WHITE));
        accept(#code end_mode_3d());
    }
    end();
    accept(#code set_shapes_texture(.{}, .{}));
    show("unusable-numbers");
}

pixel_of_window :: (image: Image, x: int, y: int) -> Color {
    color, error := get_image_color(image, x, y);
    check(!error, error);
    return color;
}

check_round_shapes :: () {
    accept(#code begin_drawing());
    accept(#code clear_background(BACKGROUND));
    begin(swap);
    accept(#code draw_circle(30, 30, 20, BRICK));
    accept(#code draw_circle_lines(90, 30, 20, BRICK));
    accept(#code draw_circle_gradient(.{150, 30}, 20, BRICK, BRICK));
    accept(#code draw_text("H", 200, 10, 40, BRICK));
    end();
    accept(#code end_drawing());
    image, error := load_image_from_screen();
    check(!error, error);
    Sample :: struct { x, y: int; color: Color; reason: string; }
    samples := Sample.[
        .{30, 30, SWAPPED_BRICK, "the middle of a circle"}, .{13, 13, BACKGROUND, "outside a circle"},
        .{90, 30, BACKGROUND, "inside an outlined circle"}, .{109, 30, SWAPPED_BRICK, "the line of a circle"}, .{73, 13, BACKGROUND, "outside an outlined circle"},
        .{150, 30, SWAPPED_BRICK, "the middle of a gradient circle"}, .{133, 13, BACKGROUND, "outside a gradient circle"},
        .{202, 30, SWAPPED_BRICK, "the left stroke of a letter"}, .{210, 14, BACKGROUND, "between the strokes of a letter"}
    ];
    for samples check(same_color(pixel_of_window(image, it.x, it.y), it.color), tprint("wrong color at % with a shader", it.reason));
    unload_image(image);
}

same_color :: (a: Color, b: Color) -> bool {
    return a.r == b.r && a.g == b.g && a.b == b.b;
}

check_values :: () {
    shader := shader_from("", VALUES);
    set(shader, "single", 0.2);
    set(shader, "pair", Vector2.{0.4, 0.6});
    set(shader, "triple", Vector3.{0.6, 0.8, 1});
    set(shader, "four", Vector4.{1, 0.2, 0.6, 0.4});
    set(shader, "wholes", s32.[10, 20, 30]);
    set(shader, "positive", cast(u32) 77);
    set(shader, "flag", cast(s32) 1);
    numbers := float32.[0.2, 0.4, 0.6, 0.8];
    accept(#code set_shader_value(shader, location(shader, "numbers"), numbers, .FLOAT));
    colors := Vector3.[.{0.2, 0, 0}, .{0, 0.4, 0}, .{0, 0, 0.6}, .{1, 1, 1}];
    set(shader, "list", cast([] Vector3) colors);
    set(shader, "lights[1].enabled", cast(s32) 1);
    set(shader, "lights[1].color", Vector3.{0.8, 0.6, 0.4});
    moved := matrix_translate(0.2, 0.4, 0.6);
    accept(#code set_shader_value_matrix(shader, location(shader, "matrix"), moved));
    for * colors it.* = .{1, 1, 1};

    SHOWN :: Color.[
        .{51, 0, 0, 255}, .{102, 153, 0, 255}, .{153, 204, 255, 255}, .{51, 153, 102, 255}, .{10, 20, 30, 255}, .{0, 77, 0, 255},
        PURE_GREEN, .{51, 0, 0, 255}, .{0, 102, 0, 255}, .{0, 0, 153, 255}, .{51, 102, 204, 255}, .{204, 153, 102, 255},
        .{102, 102, 153, 255}, .{0, 0, 51, 255}, .{51, 102, 153, 255}, PURE_RED
    ];
    for frame_number: 0..1 {
        start_frame();
        begin(shader);
        for SHOWN {
            set(shader, "shown", cast(s32) it_index);
            shown := ifx it_index == 15 && frame_number == 1 then PURE_BLUE else it;
            fill(20 * it_index, 10, 20, 20, WHITE, shown);
        }
        set(shader, "replaced", Vector3.{0, 0, 1});
        fill(320, 10, 20, 20, WHITE, PURE_BLUE);
        set(shader, "list[1]", Vector3.{0, 0.8, 0});
        set(shader, "shown", cast(s32) 8);
        fill(340, 10, 20, 20, WHITE, .{0, 204, 0, 255});
        set(shader, "shown", cast(s32) 9);
        fill(360, 10, 20, 20, WHITE, .{0, 0, 153, 255});
        set(shader, "list[1]", Vector3.{0, 0.4, 0});
        end();
        show(ifx frame_number then "kept-values" else "values");
    }
    accept(#code unload_shader(shader));
}

check_start_values :: () {
    shader := shader_from("", START_VALUES);
    both := shader_from(PASSES_GAIN, "#version 330\nin float passed;\nuniform float gain;\nout vec4 finalColor;\nvoid main() { finalColor = vec4(passed, gain, 0.0, 1.0); }\n");
    zeros := shader_from("#version 330\nin vec3 vertexPosition;\nuniform mat4 mvp;\nuniform vec2 zero = vec2(0.0, -0.0);\nout float passed;\nvoid main() { passed = zero.x + zero.y; gl_Position = mvp*vec4(vertexPosition, 1.0); }\n",
                         "#version 330\nin float passed;\nuniform vec2 zero = vec2(-0.0, 0.0);\nout vec4 finalColor;\nvoid main() { finalColor = vec4(passed, zero.x + zero.y, 1.0, 1.0); }\n");
    start_frame();
    begin(shader);
    for 0..2 {
        set(shader, "shown", cast(s32) it);
        fill(30 * it, 0, 20, 20, WHITE, .{51, 102, 204, 255});
    }
    begin(both);
    fill(90, 0, 20, 20, WHITE, .{51, 51, 0, 255});
    begin(zeros);
    fill(120, 0, 20, 20, WHITE, .{0, 0, 255, 255});
    end();
    show("start-values");
    for Shader.[shader, both, zeros] accept(#code unload_shader(it));
}

check_older_versions :: () {
    start_frame();
    for version: string.["140", "150", "310 es"] {
        shader := shader_from("", tprint("#version %\n%", version, OLDER));
        x := 30 * it_index;
        begin(shader);
        fill(x, 0, 20, 20, WHITE, .{51, 0, 0, 255});
        set(shader, "on", cast(s32) 1);
        set(shader, "amount", cast(u32) 153);
        refuse("This uniform is a uint. Pass one u32.", #code set_shader_value(shader, location(shader, "amount"), cast(s32) 1));
        fill(x, 30, 20, 20, WHITE, .{51, 255, 153, 255});
        end();
        accept(#code unload_shader(shader));
    }
    set_trace_log_callback((level: TraceLogLevel, message: string) { warning = copy_string(message); });
    only_vulkan := shader_from(COUNTS_CORNERS, SHOW_PASSED);
    set_trace_log_callback(null);
    check(warning == "load_shader() could not read the start values in vs_code. Set them with set_shader_value().", "warn about unread start values");
    free(warning);
    warning = "";
    begin(only_vulkan);
    fill(90, 0, 20, 20, WHITE, BLACK);
    set(only_vulkan, "bright", 1.0);
    fill(90, 30, 20, 20, WHITE, PURE_RED);
    set(only_vulkan, "on", cast(s32) 1);
    fill(90, 60, 20, 20, WHITE, BLACK);
    end();
    show("older-versions");
    accept(#code unload_shader(only_vulkan));
}

OLDER :: #string GLSL
precision mediump float;
uniform bool on;
uniform uint amount;
uniform float start = 0.2;
out vec4 finalColor;
void main() { finalColor = vec4(start, on ? 1.0 : 0.0, float(amount)/255.0, 1.0); }
GLSL

COUNTS_CORNERS :: #string GLSL
#version 450
in vec3 vertexPosition;
uniform mat4 mvp;
uniform bool on;
uniform float bright = 1.0;
out float passed;
void main() {
    passed = on || gl_VertexIndex < 0 ? 0.0 : bright;
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL

SHOW_PASSED :: #string GLSL
#version 330
in float passed;
out vec4 finalColor;
void main() { finalColor = vec4(passed, 0.0, 0.0, 1.0); }
GLSL

check_numbers_of_another_kind :: () {
    shader := shader_from("", NUMBERS);
    set(shader, "positive", cast(u32) 28);
    set(shader, "pair", s32.[25, 35]);
    set(shader, "color", Vector3.{0, 1, 0});
    refuse("This uniform is a uint. Pass one u32.", #code set_shader_value(shader, location(shader, "positive"), cast(s32) -1));
    refuse("This uniform is an ivec2. Pass two s32 or .IVEC2.", #code set_shader_value(shader, location(shader, "pair"), u32.[99, 201]));
    refuse("The list has other numbers than this uniform type. FLOAT and VEC need float32, INT and IVEC s32, UINT and UIVEC u32.",
           #code set_shader_value(shader, location(shader, "color"), s32.[1, 0, 1], .VEC3));
    refuse("This uniform is a bool. Pass one s32, 1 or 0.", #code set_shader_value(shader, location(shader, "flag"), 1.0));
    OTHER_SIZE :: "The vectors in the list have another size than this uniform type. VEC3 needs Vector3 or plain float32, for example.";
    lists := shader_from("", "#version 330\nuniform vec3 colors[2];\nuniform float weights[4];\nin vec2 fragTexCoord;\nout vec4 finalColor;\nvoid main() { finalColor = vec4(colors[fragTexCoord.x < 0.5 ? 0 : 1]*(weights[0] + weights[1] + weights[2] + weights[3]), 1.0); }\n");
    colors, weights := location(lists, "colors"), location(lists, "weights");
    accept(#code set_shader_value(lists, colors, Vector3.[.{1, 0, 0}, .{0, 1, 0}], .VEC3));
    accept(#code set_shader_value(lists, weights, float32.[0.25, 0.25, 0.25, 0.25], .FLOAT));
    refuse(OTHER_SIZE, #code set_shader_value(lists, colors, Vector2.[.{1, 0}, .{1, 0}, .{1, 0}], .VEC3));
    refuse(OTHER_SIZE, #code set_shader_value(lists, weights, Vector4.[.{1, 1, 1, 1}], .FLOAT));
    start_frame();
    begin(lists);
    accept(#code draw_rectangle(150, 0, 20, 20, WHITE));
    paint(*expected, 150, 0, 10, 20, PURE_RED);
    paint(*expected, 160, 0, 10, 20, PURE_GREEN);
    accept(#code set_shader_value(lists, colors, float32.[0, 1, 0, 1, 0, 0], .VEC3));
    accept(#code draw_rectangle(180, 0, 20, 20, WHITE));
    paint(*expected, 180, 0, 10, 20, PURE_GREEN);
    paint(*expected, 190, 0, 10, 20, PURE_RED);
    begin(shader);
    fill(0, 0, 20, 20, WHITE, .{28, 25, 35, 255});
    set(shader, "shown", cast(s32) 1);
    fill(30, 0, 20, 20, WHITE, PURE_GREEN);
    set(shader, "shown", cast(s32) 2);
    fill(60, 0, 20, 20, WHITE, PURE_RED);
    set(shader, "flag", cast(s32) 1);
    fill(90, 0, 20, 20, WHITE, PURE_GREEN);
    set(shader, "flag", cast(u32) 0);
    fill(120, 0, 20, 20, WHITE, PURE_RED);
    end();
    show("numbers-of-another-kind");
    accept(#code unload_shader(shader));
    accept(#code unload_shader(lists));
}

check_many_values :: () {
    shader := shader_from("", #string GLSL
#version 330
out vec4 finalColor;
uniform ivec2 cell;
void main() { finalColor = vec4(vec2(cell)/255.0, 0.0, 1.0); }
GLSL);
    place := location(shader, "cell");
    start_frame();
    begin(shader);
    for y: 0..49 for x: 0..99 {
        accept(#code set_shader_value(shader, place, s32.[xx x, xx y]));
        fill(4 * x, 4 * y, 4, 4, WHITE, .{xx x, xx y, 0, 255});
    }
    end();
    show("many-values");
    accept(#code unload_shader(shader));
}

check_wrap :: () {
    shader := shader_from("", #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
uniform sampler2D texture0;
void main() { finalColor = texture(texture0, 3.0*fragTexCoord - 1.0); }
GLSL);
    image := gen_image_color(2, 1, PURE_RED);
    accept(#code image_draw_pixel(*image, 1, 0, PURE_GREEN));
    pair, error := load_texture_from_image(image);
    check(!error, error);
    unload_image(image);
    draw_pair :: (pair: Texture2D, y: int, colors: [6] Color) {
        accept(#code draw_texture(pair, .{0, 0, 2, 1}, .{0, xx y, 60, 10}, .{0, 0}, 0, WHITE));
        for colors paint(*expected, 10 * it_index, y, 10, 10, it);
    }
    R, G :: PURE_RED, PURE_GREEN;
    start_frame();
    begin(shader);
    accept(#code set_texture_wrap(pair, .REPEAT));
    draw_pair(pair, 0, .[R, G, R, G, R, G]);
    accept(#code set_texture_wrap(pair, .CLAMP));
    draw_pair(pair, 20, .[R, R, R, G, G, G]);
    accept(#code set_texture_wrap(pair, .MIRROR_REPEAT));
    draw_pair(pair, 40, .[G, R, R, G, G, R]);
    end();
    show("wrap");
    accept(#code unload_texture(pair));
    accept(#code unload_shader(shader));
}

check_coordinates :: () {
    corner := shader_from("", LOWER_LEFT);
    height := get_screen_height();
    start_frame();
    begin(corner);
    accept(#code draw_rectangle(0, 0, get_screen_width(), height, WHITE));
    paint(*expected, 0, 0, get_screen_width(), height, BLACK);
    paint(*expected, 0, 0, 30, height, PURE_RED);
    paint(*expected, 0, height - 20, get_screen_width(), 20, PURE_GREEN);
    paint(*expected, 0, height - 20, 30, 20, YELLOW_LIGHT);
    end();
    show("window-coordinates");

    target := new_target(100, 60);
    begin_target(target, BACKGROUND);
    begin(corner);
    accept(#code draw_rectangle(0, 0, 100, 60, WHITE));
    end();
    accept(#code end_texture_mode());
    start_frame();
    accept(#code draw_texture(target.texture, 10, 10, WHITE));
    paint(*expected, 10, 10, 100, 60, BLACK);
    paint(*expected, 10, 10, 30, 60, PURE_RED);
    paint(*expected, 10, 50, 100, 20, PURE_GREEN);
    paint(*expected, 10, 50, 30, 20, YELLOW_LIGHT);
    show("target-coordinates");

    steps := shader_from("", #string GLSL
#version 330
in vec2 fragTexCoord;
out vec4 finalColor;
void main() { finalColor = vec4(dFdy(gl_FragCoord.y) > 0.0 ? 1.0 : 0.0, dFdy(fragTexCoord.y) < 0.0 ? 1.0 : 0.0, fragTexCoord.x < 0.25 ? 1.0 : 0.0, 1.0); }
GLSL);
    start_frame();
    begin(steps);
    fill(20, 20, 40, 40, WHITE, YELLOW_LIGHT);
    paint(*expected, 20, 20, 10, 40, WHITE);
    end();
    show("steps");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(corner));
    accept(#code unload_shader(steps));
}

YELLOW_LIGHT :: Color.{255, 255, 0, 255};

Coordinates :: #type (x: float64, y: float64) -> across: float64, down: float64, inside: bool;

upright :: (x: float64, y: float64) -> float64, float64, bool { return x, y, true; }
quarter_turned :: (x: float64, y: float64) -> float64, float64, bool { return y, 1 - x, true; }
upwards :: (x: float64, y: float64) -> float64, float64, bool { return 1 - y, x, true; }
lower_left_half :: (x: float64, y: float64) -> float64, float64, bool { return x, y, x < y; }

two_pieces_around_the_middle :: (x: float64, y: float64) -> float64, float64, bool {
    right, below := (x - 0.5) * 42 / 20.5, (y - 0.5) * 42 / 20.5;
    if below < 0 right, below = -right, -below;
    if right > 0 return below, right + below, right + below < 1;
    return below - right, below, below - right < 1;
}

color_of_coordinates :: (across: float64, down: float64) -> Color {
    return .{xx (51 * floor(4 * across)), xx (51 * floor(4 * down)), 51, 255};
}

paint_coordinates :: (left: s64, top: s64, width: s64, height: s64, coordinates: Coordinates) {
    for row: 0..height-1 for column: 0..width-1 {
        across, down, inside := coordinates((column + 0.5) / width, (row + 0.5) / height);
        if inside paint(*expected, left + column, top + row, 1, 1, color_of_coordinates(across, down));
    }
}

draw_line_with_coordinates :: (start: Vector2, end: Vector2, thick: float32) {
    rec := Rectangle.{start.x, start.y, distance(start, end), thick};
    accept(#code draw_rectangle(rec, .{0, thick / 2}, -line_angle(start, end) * RAD2DEG, WHITE));
}

check_shape_coordinates :: () {
    shader := shader_from("", COORDINATES);
    start_frame();
    begin(shader);
    accept(#code draw_rectangle(10, 10, 40, 40, WHITE));
    paint_coordinates(10, 10, 40, 40, upright);
    accept(#code draw_rectangle(.{80, 10, 40, 20}, .{0, 0}, 90, WHITE));
    paint_coordinates(60, 10, 20, 40, quarter_turned);
    accept(#code draw_rectangle_gradient(.{90, 10, 40, 40}, WHITE, WHITE, WHITE, WHITE));
    paint_coordinates(90, 10, 40, 40, upright);
    accept(#code draw_rectangle_rounded(.{140, 10, 40, 40}, 0, 0, WHITE));
    paint_coordinates(140, 10, 40, 40, upright);
    accept(#code begin_mode_2d(.{offset = .{190, 10}, zoom = 40}));
    accept(#code draw_pixel(0, 0, WHITE));
    accept(#code end_mode_2d());
    paint_coordinates(190, 10, 40, 40, upright);
    accept(#code draw_triangle(.{240, 10}, .{240, 50}, .{279, 50}, WHITE));
    paint_coordinates(240, 10, 39, 40, lower_left_half);

    accept(#code draw_circle_sector(.{31, 91}, 20.5, 0, 360, 4, WHITE));
    paint_coordinates(10, 70, 42, 42, two_pieces_around_the_middle);
    accept(#code draw_rectangle_lines(.{60, 70, 40, 40}, 8, WHITE));
    paint_coordinates(60, 70, 40, 8, upright);
    paint_coordinates(60, 102, 40, 8, upright);
    paint_coordinates(60, 78, 8, 24, upright);
    paint_coordinates(92, 78, 8, 24, upright);

    draw_line_with_coordinates(.{114, 110}, .{114, 70}, 8);
    paint_coordinates(110, 70, 8, 40, upwards);
    draw_line_with_coordinates(.{130, 90}, .{170, 90}, 8);
    paint_coordinates(130, 86, 40, 8, upright);
    end();
    show("shape-coordinates");
    check_shapes_without_coordinates(shader);
    accept(#code unload_shader(shader));
}

check_shapes_without_coordinates :: (shader: Shader) {
    CELL :: 40;
    draw_in :: (name: string, draw: Code, caller := #scope_caller) #expand {
        caller.x, caller.y = xx ((names.count % 8) * CELL + CELL / 2), xx ((names.count / 8) * CELL + CELL / 2);
        accept(draw);
        array_add(*names, name);
    }
    x, y: float32;
    names: [..] string;
    defer array_free(names);
    accept(#code begin_drawing());
    accept(#code clear_background(BACKGROUND));
    begin(shader);
    draw_in("draw_line", #code draw_line(.{x - 15, y - 10}, .{x + 15, y + 10}, WHITE));
    draw_in("draw_line with thick", #code draw_line(.{x - 15, y - 10}, .{x + 15, y + 10}, 6, WHITE));
    draw_in("draw_line_dashed", #code draw_line_dashed(.{x - 15, y}, .{x + 15, y}, 6, 4, WHITE));
    draw_in("draw_line_strip", #code draw_line_strip(.[.{x - 15, y - 10}, .{x, y + 10}, .{x + 15, y - 10}], WHITE));
    draw_in("draw_triangle_lines", #code draw_triangle_lines(.{x - 15, y - 15}, .{x - 15, y + 15}, .{x + 15, y + 15}, WHITE));
    draw_in("draw_rectangle_rounded_lines", #code draw_rectangle_rounded_lines(.{x - 15, y - 15, 30, 30}, 0.5, 4, WHITE));
    draw_in("draw_circle_sector_lines", #code draw_circle_sector_lines(.{x, y}, 15, 0, 270, 6, WHITE));
    draw_in("draw_ring_lines", #code draw_ring_lines(.{x, y}, 8, 15, 0, 270, 6, WHITE));
    draw_in("draw_ellipse_lines", #code draw_ellipse_lines(.{x, y}, 15, 10, WHITE));
    draw_in("draw_poly_lines", #code draw_poly_lines(.{x, y}, 5, 15, 0, WHITE));
    end();
    accept(#code end_drawing());
    image, error := load_image_from_screen();
    check(!error, error);
    for names {
        left, top := (it_index % 8) * CELL, (it_index / 8) * CELL;
        shown := 0;
        for row: 0..CELL - 1 for column: 0..CELL - 1 {
            color := pixel_of_window(image, left + column, top + row);
            if same_color(color, BACKGROUND) continue;
            check(same_color(color, color_of_coordinates(0, 0)), tprint("% has coordinates at (%, %)", it, column, row));
            shown += 1;
        }
        check(shown > 0, tprint("% drew nothing", it));
    }
    unload_image(image);
}

check_second_textures :: () {
    shader := shader_from("", SECOND_TEXTURE);
    place := location(shader, "other");
    red, green, blue := solid_texture(PURE_RED), solid_texture(PURE_GREEN), solid_texture(PURE_BLUE);
    half :: (texture: Texture2D, x: int, y: int, left: Color, right: Color) {
        accept(#code draw_texture(texture, x, y, WHITE));
        paint(*expected, x, y, 5, 10, left);
        paint(*expected, x + 5, y, 5, 10, right);
    }
    start_frame();
    begin(shader);
    half(red, 0, 0, PURE_RED, PURE_RED);
    accept(#code set_shader_value_texture(shader, place, green));
    half(red, 20, 0, PURE_RED, PURE_GREEN);
    half(bricks, 40, 0, BRICK, PURE_GREEN);
    accept(#code set_shader_value_texture(shader, place, blue));
    half(red, 60, 0, PURE_RED, PURE_BLUE);
    changed := gen_image_color(10, 10, WHITE);
    accept(#code update_texture(blue, changed.data));
    unload_image(changed);
    half(red, 80, 0, PURE_RED, WHITE);
    accept(#code unload_texture(blue));
    refuse("A texture of the active shader was unloaded. Give it another one with set_shader_value_texture().", #code draw_texture(red, 100, 0, WHITE));
    accept(#code set_shader_value_texture(shader, place, green));
    end();
    show("second-textures");

    start_frame();
    begin(shader);
    half(red, 0, 0, PURE_RED, PURE_GREEN);
    end();
    show("kept-second-texture");

    target := new_target(10, 10);
    accept(#code set_shader_value_texture(shader, place, target.texture));
    start_frame();
    begin(shader);
    refuse("A render texture of the active shader has no contents. Draw into it first.", #code draw_texture(red, 0, 0, WHITE));
    begin_target(target, PURE_BLUE);
    accept(#code draw_rectangle(0, 0, 10, 10, BRICK));
    begin(shader);
    refuse("The active shader reads the render texture that is being drawn. Give it another one with set_shader_value_texture().", #code draw_texture(red, 0, 0, WHITE));
    end();
    accept(#code end_texture_mode());
    half(red, 0, 0, PURE_RED, BRICK);
    end();
    show("second-target");

    refuse("Load the texture before set_shader_value_texture(). This one is empty or already unloaded.", #code set_shader_value_texture(shader, place, blue));
    accept(#code unload_render_texture(target));
    accept(#code unload_texture(red));
    accept(#code unload_texture(green));
    accept(#code unload_shader(shader));
}

check_release_while_draws_wait :: () {
    shader := shader_from("", SWAP);
    start_frame();
    begin(shader);
    fill(10, 10, 20, 20, BRICK, SWAPPED_BRICK);
    accept(#code unload_shader(shader));
    check(!is_shader_valid(shader), "an unloaded shader is no longer valid");
    refuse("The active shader was unloaded. Call end_shader_mode() before drawing.", #code draw_rectangle(50, 10, 20, 20, HIDDEN));
    end();
    refuse(NO_SHADER, #code begin_shader_mode(shader));
    fill(90, 10, 20, 20, BRICK, BRICK);
    show("released");
    refuse("Provide a loaded shader to unload_shader(). This one is empty or already unloaded.", #code unload_shader(shader));
}

check_vertex_stage :: () {
    shader := shader_from(MOVED_VERTICES, JOINED_BY_NAME);
    start_frame();
    begin(shader);
    fill(0, 0, 20, 20, BRICK, PURE_BLUE);
    set(shader, "shift", Vector2.{30, 5});
    accept(#code draw_rectangle(0, 0, 20, 20, BRICK));
    paint(*expected, 30, 5, 20, 20, BRICK);
    accept(#code draw_rectangle(-30, 50, 20, 20, BRICK));
    paint(*expected, 0, 55, 20, 20, BRICK);
    end();
    show("vertex-stage");
    accept(#code unload_shader(shader));
}

check_numbers_of_corners :: () {
    shader := shader_from(#string GLSL
#version 330
in vec3 vertexPosition;
flat out int rectangle;
uniform mat4 mvp;
void main() { rectangle = gl_VertexID/6; gl_Position = mvp*vec4(vertexPosition, 1.0); }
GLSL, #string GLSL
#version 330
flat in int rectangle;
out vec4 finalColor;
void main() { finalColor = vec4(float(rectangle)/5.0, 0.0, 1.0, 1.0); }
GLSL);
    start_frame();
    for 0..4 {
        fill(40 * it, 0, 20, 20, BRICK, BRICK);
        begin(shader);
        fill(40 * it + 20, 0, 20, 20, WHITE, .{xx (51 * it), 0, 255, 255});
        end();
    }
    show("numbers-of-corners");
    accept(#code unload_shader(shader));
}

check_front_faces :: () {
    shader := shader_from("", #string GLSL
#version 330
out vec4 finalColor;
void main() { finalColor = gl_FrontFacing ? vec4(0.0, 1.0, 0.0, 1.0) : vec4(1.0, 0.0, 0.0, 1.0); }
GLSL);
    target := new_target(20, 20);
    begin_target(target, BACKGROUND);
    begin(shader);
    accept(#code draw_rectangle(0, 0, 20, 20, WHITE));
    end();
    accept(#code end_texture_mode());
    start_frame();
    begin(shader);
    fill(0, 0, 20, 20, WHITE, PURE_GREEN);
    accept(#code draw_triangle(.{40, -0.5}, .{40, 40}, .{80.5, 40}, WHITE));
    end();
    accept(#code draw_texture(target.texture, 100, 0, WHITE));
    for 0..39 paint(*expected, 40, it, it + 1, 1, PURE_GREEN);
    paint(*expected, 100, 0, 20, 20, PURE_GREEN);
    show("front-faces");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(shader));
}

check_moved_lines :: () {
    LEFT :: 200;
    shader := shader_from(MOVED_VERTICES, JOINED_BY_NAME);
    set(shader, "shift", Vector2.{LEFT, 0});
    start_frame();
    begin(shader);
    Span :: struct { from, to: float32; }
    for Span.[.{-180, -80}, .{-60, 60}] {
        x, width := cast(int) it.from + LEFT, cast(int) (it.to - it.from);
        accept(#code draw_rectangle(cast(int) it.from, 0, width, 5, BRICK));
        paint(*expected, x, 0, width, 5, BRICK);
        accept(#code draw_line(.{it.from, 10}, .{it.to, 10}, BRICK));
        paint(*expected, x, 10, width, 1, BRICK);
        accept(#code draw_line(.{it.from, 20}, .{it.to, 20}, 4, BRICK));
        paint(*expected, x, 18, width, 4, BRICK);
        accept(#code draw_line_dashed(.{it.from, 30}, .{it.to, 30}, 10, 10, BRICK));
        for dash: 0..width / 20 - 1 paint(*expected, x + 20 * dash, 30, 10, 1, BRICK);
        accept(#code draw_line_strip(.[.{it.from, 40}, .{it.to, 40}, .{it.to, 50}], BRICK));
        paint(*expected, x, 40, width, 1, BRICK);
        paint(*expected, x + width, 40, 1, 10, BRICK);
    }
    end();
    show("moved-lines");
    accept(#code unload_shader(shader));
}

SEPARATE_MATRICES :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec4 vertexColor;
out vec4 fragColor;
out vec2 fragTexCoord;
uniform mat4 matView;
uniform mat4 matProjection;
uniform mat4 matModel;
uniform mat4 matNormal;
void main() {
    vec4 seen = matView*matModel*vec4(vertexPosition, 1.0);
    fragColor = seen.z < 0.0 && matNormal == mat4(1.0) ? vertexColor : vec4(1.0);
    fragTexCoord = vec2(0.0);
    gl_Position = matProjection*seen;
}
GLSL

check_3d_shapes :: () {
    facing := shader_from(MOVED_VERTICES, JOINED_BY_NAME);
    separate := shader_from(SEPARATE_MATRICES, "");
    nearest := shader_from("", #string GLSL
#version 330
in vec4 fragColor;
out vec4 finalColor;
void main() { finalColor = fragColor; gl_FragDepth = 0.0; }
GLSL);
    target := new_target(100, 60);
    draw :: (facing: Shader, nearest: Shader, separate: Shader) {
        draw_box(0, 0, 40, 40, 100, PURE_RED);
        begin(swap);
        draw_box(20, 20, 40, 40, 200, BRICK);
        draw_box(30, 10, 10, 10, 50, BRICK);
        accept(#code draw_line_3d(at(-5, 50.5, 100), at(500, 50.5, 100), BRICK));
        end();
        begin(facing);
        draw_box(70, 0, 20, 20, 100, BRICK);
        end();
        begin(separate);
        draw_box(70, 20, 20, 20, 150, BRICK);
        end();
        begin(nearest);
        draw_box(0, 0, 10, 10, 300, PURE_GREEN);
        end();
    }
    expect_shapes :: (x: int, y: int, right: int) {
        paint(*expected, x + 20, y + 20, 40, 40, SWAPPED_BRICK);
        paint(*expected, x, y, 40, 40, PURE_RED);
        paint(*expected, x + 30, y + 10, 10, 10, SWAPPED_BRICK);
        paint(*expected, x, y + 50, right - x, 1, SWAPPED_BRICK);
        paint(*expected, x + 70, y, 20, 20, PURE_BLUE);
        paint(*expected, x + 70, y + 20, 20, 20, BRICK);
        paint(*expected, x, y, 10, 10, PURE_GREEN);
    }
    begin_target(target, BACKGROUND);
    begin_target_view(target);
    draw(facing, nearest, separate);
    end_view();
    accept(#code end_texture_mode());
    start_frame();
    begin_view();
    draw(facing, nearest, separate);
    end_view();
    expect_shapes(0, 0, get_screen_width());
    accept(#code draw_texture(target.texture, 200, 100, WHITE));
    paint(*expected, 200, 100, 100, 60, BACKGROUND);
    expect_shapes(200, 100, 300);
    show("shapes-3d");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(facing));
    accept(#code unload_shader(separate));
    accept(#code unload_shader(nearest));
}

check_billboards :: () {
    facing := shader_from(MOVED_VERTICES, JOINED_BY_NAME);
    image := gen_image_color(2, 2, .{0, 200, 100, 255});
    accept(#code image_draw_pixel(*image, 0, 0, .{200, 0, 0, 255}));
    accept(#code image_draw_pixel(*image, 1, 0, .{0, 0, 100, 255}));
    picture, error := load_texture_from_image(image);
    check(!error, error);
    unload_image(image);
    TINT :: Color.{255, 51, 153, 255};
    WHOLE :: Rectangle.{0, 0, 2, 2};
    camera := window_camera();

    start_frame();
    begin_view();
    begin(swap);
    accept(#code draw_billboard(camera, picture, at(20, 20, 100), 20));
    accept(#code draw_billboard(camera, picture, WHOLE, at(60, 20, 100), .{-20, 20}, TINT));
    accept(#code draw_billboard(camera, picture, .{0, 1, 2, 1}, at(100, 20, 100), .{20, 20}));
    accept(#code draw_billboard(camera, picture, at(20, 20, 200), 40, .{255, 0, 255, 255}));
    end();
    begin(facing);
    accept(#code draw_billboard(camera, picture, at(140, 20, 100), 20));
    end();
    accept(#code draw_billboard(camera, picture, at(180, 20, 100), 20));
    end_view();
    refuse("Call begin_mode_3d() before draw_billboard().", #code draw_billboard(camera, picture, at(20, 20, 100), 20));
    accept(#code unload_texture(picture));

    quarters(0, 0, 20, .[.{0, 0, 200, 255}, .{100, 0, 0, 255}, .{100, 0, 0, 255}, .{100, 0, 0, 255}]);
    quarters(10, 10, 10, .[.{0, 0, 200, 255}, .{100, 0, 0, 255}, .{100, 200, 0, 255}, .{100, 200, 0, 255}]);
    quarters(50, 10, 10, .[.{60, 0, 0, 255}, .{0, 0, 200, 255}, .{60, 40, 0, 255}, .{60, 40, 0, 255}]);
    paint(*expected, 90, 10, 20, 20, .{100, 200, 0, 255});
    paint(*expected, 130, 10, 20, 20, PURE_BLUE);
    quarters(170, 10, 10, .[.{200, 0, 0, 255}, .{0, 0, 100, 255}, .{0, 200, 100, 255}, .{0, 200, 100, 255}]);
    show("billboards");
    accept(#code unload_shader(facing));
}

quarters :: (x: int, y: int, size: int, colors: [4] Color) {
    for colors paint(*expected, x + size * (it_index % 2), y + size * (it_index / 2), size, size, it);
}

check_normals :: () {
    shader := shader_from(MOVED_VERTICES, JOINED_BY_NAME);
    middle_x, middle_y := get_screen_width() / 2, get_screen_height() / 2;
    Side :: struct { position, up: Vector3; color: Color; name: string; }
    for Side.[
        .{.{FAR_AWAY, 0, 0}, .{0, 1, 0}, PURE_RED, "normal-x"}, .{.{0, FAR_AWAY, 0}, .{1, 0, 0}, PURE_GREEN, "normal-y"},
        .{.{0, 0, FAR_AWAY}, .{0, 1, 0}, PURE_BLUE, "normal-z"}
    ] {
        start_frame();
        accept(#code begin_mode_3d(.{position = it.position, up = it.up, fovy = xx get_screen_height(), projection = .ORTHOGRAPHIC}));
        begin(shader);
        accept(#code draw_cube(.{0, 0, 0}, 20, 20, 20, WHITE));
        end();
        end_view();
        paint(*expected, middle_x - 10, middle_y - 10, 20, 20, it.color);
        show(it.name);
    }
    accept(#code unload_shader(shader));
}

check_with_other_scopes :: () {
    start_frame();
    begin(swap);
    accept(#code begin_scissor_mode(10, 10, 10, 10));
    accept(#code draw_rectangle(0, 0, 40, 40, BRICK));
    paint(*expected, 10, 10, 10, 10, SWAPPED_BRICK);
    accept(#code end_scissor_mode());
    fill(25, 10, 10, 10, BRICK, SWAPPED_BRICK);
    accept(#code begin_mode_2d(.{target = .{10, 10}, offset = .{60, 10}, zoom = 2}));
    accept(#code draw_rectangle(10, 10, 10, 10, BRICK));
    paint(*expected, 60, 10, 20, 20, SWAPPED_BRICK);
    accept(#code end_mode_2d());
    accept(#code draw_rectangle(100, 10, 20, 20, .{100, 50, 0, 255}));
    accept(#code begin_blend_mode(.ADDITIVE));
    accept(#code draw_rectangle(100, 10, 20, 20, .{100, 50, 0, 255}));
    accept(#code end_blend_mode());
    paint(*expected, 100, 10, 20, 20, .{0, 100, 200, 255});
    accept(#code draw_rectangle(130, 10, 20, 20, .{0, 0, 255, 128}));
    paint(*expected, 130, 10, 20, 20, .{136, 12, 19, 255});
    end();
    show("scopes");
}

check_nested_and_missing_ends :: () {
    plain := shader_from("", "");
    start_frame();
    refuse("Call begin_shader_mode() before end_shader_mode().", #code end_shader_mode());
    begin(plain);
    fill(0, 0, 10, 10, BRICK, BRICK);
    begin(swap);
    fill(10, 0, 10, 10, BRICK, SWAPPED_BRICK);
    end();
    fill(20, 0, 10, 10, BRICK, BRICK);
    refuse("Call begin_shader_mode() before end_shader_mode().", #code end_shader_mode());
    begin(swap);
    refuse(NO_SHADER, #code begin_shader_mode(.{}));
    fill(30, 0, 10, 10, BRICK, BRICK);
    begin(swap);
    refuse("Call end_shader_mode() before begin_effect().", #code effects.begin_effect(.[0, 0, 0, 0]));
    end();
    accept(#code effects.begin_effect(.[0, 0, 0, 0]));
    refuse("Call end_effect() before begin_shader_mode().", #code begin_shader_mode(swap));
    accept(#code effects.end_effect());
    show("nested");

    target := new_target(10, 10);
    start_frame();
    begin(swap);
    accept(#code begin_texture_mode(target));
    accept(#code draw_rectangle(0, 0, 10, 10, BRICK));
    begin(plain);
    refuse("Call end_shader_mode() before end_texture_mode().", #code end_texture_mode());
    end();
    accept(#code end_texture_mode());
    fill(0, 0, 10, 10, BRICK, SWAPPED_BRICK);
    end();
    accept(#code draw_texture(target.texture, 20, 0, WHITE));
    paint(*expected, 20, 0, 10, 10, BRICK);
    show("suspended");

    accept(#code begin_drawing());
    begin(swap);
    accept(#code draw_rectangle(0, 0, 100, 100, HIDDEN));
    refuse("Frame discarded. Call end_shader_mode() before the frame ends.", #code end_drawing());
    refuse("Call begin_drawing() before begin_shader_mode().", #code begin_shader_mode(swap));
    start_frame();
    fill(0, 0, 10, 10, BRICK, BRICK);
    show("after-discarded");

    owner, error := begin_frame(BACKGROUND);
    check(!error, error);
    begin(swap);
    accept(#code draw_rectangle(0, 0, 100, 100, HIDDEN));
    accept(#code cancel_frame(owner));
    start_frame();
    begin(swap);
    fill(0, 0, 10, 10, BRICK, SWAPPED_BRICK);
    end();
    show("after-canceled");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(plain));
}

check_reading_a_target_in_the_frame :: () {
    target := new_target(10, 10);
    second := shader_from("", SECOND_TEXTURE);
    green := solid_texture(PURE_GREEN);
    accept(#code set_shader_value_texture(second, location(second, "other"), green));
    start_frame();
    begin(swap);
    fill(0, 0, 20, 20, BRICK, SWAPPED_BRICK);
    end();
    begin(second);
    accept(#code draw_texture(bricks, 30, 0, WHITE));
    paint(*expected, 30, 0, 5, 10, BRICK);
    paint(*expected, 35, 0, 5, 10, PURE_GREEN);
    end();
    begin_target(target, BACKGROUND);
    begin(second);
    accept(#code draw_texture(bricks, 0, 0, WHITE));
    end();
    accept(#code end_texture_mode());
    accept(#code unload_texture(green));
    image, error := load_image_from_texture(target.texture);
    check(!error, error);
    check(same_color(pixel_of_window(image, 2, 2), BRICK) && same_color(pixel_of_window(image, 7, 2), PURE_GREEN), "wrong target contents in the middle of a frame");
    unload_image(image);
    begin(swap);
    fill(50, 0, 20, 20, BRICK, SWAPPED_BRICK);
    end();
    show("target-read-in-frame");
    accept(#code unload_shader(second));
    accept(#code unload_render_texture(target));
}

check_float_target :: () {
    bright := shader_from("", "#version 330\nout vec4 finalColor;\nvoid main() { finalColor = vec4(2.0, 1.5, 0.0, 1.0); }\n");
    dimmed := shader_from("", "#version 330\nin vec2 fragTexCoord;\nuniform sampler2D texture0;\nout vec4 finalColor;\nvoid main() { finalColor = texture(texture0, fragTexCoord)*vec4(0.2, 0.4, 1.0, 1.0); }\n");
    target, error := load_render_texture(20, 20, .UNCOMPRESSED_R16G16B16A16);
    check(!error, error);
    start_frame();
    begin(bright);
    fill(40, 0, 20, 20, WHITE, YELLOW_LIGHT);
    end();
    begin_target(target, BACKGROUND);
    begin(bright);
    accept(#code draw_rectangle(0, 0, 20, 20, WHITE));
    end();
    accept(#code end_texture_mode());
    begin(dimmed);
    accept(#code draw_texture(target.texture, 0, 0, WHITE));
    paint(*expected, 0, 0, 20, 20, .{102, 153, 0, 255});
    end();
    show("float-target");
    accept(#code unload_render_texture(target));
    accept(#code unload_shader(bright));
    accept(#code unload_shader(dimmed));
}

check_vertex_stage_reads_a_target :: () {
    target := new_target(4, 4);
    shader := shader_from(#string GLSL
#version 330
in vec3 vertexPosition;
out vec4 read;
uniform mat4 mvp;
uniform sampler2D colors;
void main() { read = texture(colors, vec2(0.5)); gl_Position = mvp*vec4(vertexPosition, 1.0); }
GLSL, #string GLSL
#version 330
in vec4 read;
out vec4 finalColor;
void main() { finalColor = read; }
GLSL);
    accept(#code set_shader_value_texture(shader, location(shader, "colors"), target.texture));
    for color: Color.[BRICK, PURE_GREEN] {
        begin_target(target, color);
        accept(#code end_texture_mode());
        start_frame();
        begin(shader);
        fill(0, 0, 20, 20, WHITE, color);
        end();
        show(tprint("vertex-stage-texture-%", it_index));
    }
    accept(#code unload_shader(shader));
    accept(#code unload_render_texture(target));
}

check_locations :: () {
    shader := shader_from("", VALUES);
    using ShaderLocationIndex;
    check(swap.locs.count == 32 && swap.locs[VERTEX_POSITION] >= 0 && swap.locs[VERTEX_TEXCOORD01] >= 0 && swap.locs[VERTEX_COLOR] >= 0,
          "the default vertex stage reads position, coordinates and color");
    check(swap.locs[MATRIX_MVP] == location(swap, "mvp") && swap.locs[MAP_DIFFUSE] == location(swap, "texture0"), "known names have a place in locs");
    check(swap.locs[VERTEX_NORMAL] == -1 && swap.locs[COLOR_DIFFUSE] == -1 && swap.locs[MATRIX_VIEW] == -1, "names the shader does not use are -1");
    attribute, error := get_shader_location_attrib(swap, "vertexColor");
    check(attribute == swap.locs[VERTEX_COLOR] && !error, "an input has the location from locs");
    attribute, error = get_shader_location_attrib(swap, "vertexNormal");
    check(attribute == -1 && error == "The vertex stage of this shader does not read 'vertexNormal'.", error);
    unknown:, error = get_shader_location(shader, "nothing");
    check(unknown == -1 && error == "This shader does not use a uniform called 'nothing'.", error);
    unknown, error = get_shader_location(.{}, "shown");
    check(unknown == -1 && error == NO_SHADER, error);
    single, list := location(shader, "single"), location(shader, "list");
    refuse("The location is -1. The shader has no such uniform or does not use it.", #code set_shader_value(shader, -1, 1.0));
    refuse("This location belongs to another shader. Call get_shader_location() with this one.", #code set_shader_value(shader, location(swap, "mvp"), 1.0));
    refuse("This uniform is a float. Pass one float32.", #code set_shader_value(shader, single, 1));
    refuse("This uniform is a vec3. Pass a Vector3.", #code set_shader_value(shader, list, 1.0));
    refuse("This uniform is an int. Pass one s32.", #code set_shader_value(shader, location(shader, "shown"), 1.0));
    refuse("This uniform is a matrix. Use set_shader_value_matrix() for a mat4.", #code set_shader_value(shader, location(shader, "matrix"), 1.0));
    refuse("This uniform is not a mat4. Use set_shader_value().", #code set_shader_value_matrix(shader, single, .{}));
    refuse("This uniform is a single value and not a list.", #code set_shader_value(shader, single, float32.[1, 2], .FLOAT));
    refuse("The values do not fill whole elements of this uniform type.", #code set_shader_value(shader, list, float32.[1, 2], .VEC3));
    refuse("Use set_shader_value_texture() for a sampler2D or samplerCube.", #code set_shader_value(swap, location(swap, "texture0"), 1));
    refuse("Use set_shader_value_texture() for a sampler2D or samplerCube.", #code set_shader_value(shader, single, *single, .SAMPLER2D));
    refuse("This location names a value. Use set_shader_value().", #code set_shader_value_texture(shader, single, bricks));
    refuse("Provide a value for set_shader_value().", #code set_shader_value(shader, single, null, .FLOAT));
    refuse(NO_SHADER, #code set_shader_value(.{}, 0, 1.0));
    accept(#code unload_shader(shader));

    ignores_all := shader_from("", "#version 330\nout vec4 finalColor;\nvoid main() { finalColor = vec4(1.0); }\n");
    check(ignores_all.locs[VERTEX_POSITION] >= 0 && ignores_all.locs[VERTEX_TEXCOORD01] == -1 && ignores_all.locs[VERTEX_COLOR] == -1,
          "inputs that only an unread output needs are -1");
    attribute, error = get_shader_location_attrib(ignores_all, "vertexColor");
    check(attribute == -1 && error != "", "an input that only an unread output needs has no location");
    accept(#code unload_shader(ignores_all));
    lamps := shader_from("", "#version 330\nstruct Lamp { vec3 color; float spare; };\nuniform Lamp lamps[3];\nuniform int place;\nuniform Lamp lamp;\nuniform Lamp pair[2];\nout vec4 finalColor;\nvoid main() { finalColor = vec4(lamps[place].color + lamp.color + pair[1].color, 1.0); }\n");
    for string.["lamps[0].color", "lamps[2].color", "lamp.color", "pair[1].color"] check(location(lamps, it) >= 0, it);
    for string.["lamps[0].spare", "lamp.spare", "lamps[3].color", "pair[0].color"] check(get_shader_location(lamps, it) == -1, tprint("the shader does not use %", it));
    accept(#code unload_shader(lamps));
}

check_refused_texts :: () {
    refuse_text :: (vertex: string, fragment: string, message: string) {
        shader, error := load_shader_from_memory(vertex, fragment);
        check(!is_shader_valid(shader) && shader.id == 0, "a refused shader is empty");
        for shader.locs check(it == -1, "a refused shader has no locations");
        check(shader.locs.count == 32, "a refused shader still has a list of locations");
        check(error == message, tprint("expected '%', got '%'", message, error));
    }
    refuse_text("", "#version 330\nout vec4 finalColor;\nvoid main()\n{\n    finalColor.r = missing;\n}\n",
                "The fragment stage does not compile. fs_code:5: error: 'missing' : undeclared identifier");
    refuse_text("", "#version 330\n// the sampler reads a sampler\nout vec4 finalColor;\nvoid main()\n{\n    finalColor = gl_FragCoord*missing;\n}\n",
                "The fragment stage does not compile. fs_code:6: error: 'missing' : undeclared identifier");
    refuse_text("", "#version 330\nout vec4 finalColor;\nvoid main() { finalColor.r = sampler; }\n",
                "The fragment stage does not compile. fs_code:3: error: 'sampler' : undeclared identifier");
    refuse_text("#version 330\nvoid main() {\n    gl_Position.x = missing;\n}\n", "",
                "The vertex stage does not compile. vs_code:3: error: 'missing' : undeclared identifier");
    refuse_text("#version 330\nin vec3 vertexPosition;\n", "", "The vertex stage does not compile. vs_code: it has no main().");
    refuse_text("", "#version 330\nin vec4 glow;\nout vec4 finalColor;\nvoid main() { finalColor = glow; }\n",
                "The fragment stage reads 'glow', but the vertex stage has no such output.");
    refuse_text("", "#version 330\nin vec3 fragColor;\nout vec4 finalColor;\nvoid main() { finalColor = vec4(fragColor, 1.0); }\n",
                "'fragColor' has one type in the vertex stage and another one in the fragment stage.");
    refuse_text("#version 330\nin vec3 vertexWeight;\nvoid main() { gl_Position = vec4(vertexWeight, 1.0); }\n", "#version 330\nout vec4 finalColor;\nvoid main() { finalColor = vec4(1.0); }\n",
                "The vertex stage reads 'vertexWeight'. No drawing call fills it.");
    refuse_text("", "#version 330\nlayout(location = 0) out vec4 finalColor;\nout vec4 other;\nvoid main() { finalColor = vec4(1.0); other = vec4(0.5); }\n",
                "The outputs 'finalColor' and 'other' of the fragment stage have the same place. Write layout(location = 0) before the color and other numbers before the rest.");
    for string.["uniform sampler2DArray sky;\nvoid main() { finalColor = texture(sky, vec3(1.0)); }\n", "uniform sampler3D sky;\nvoid main() { finalColor = texture(sky, vec3(1.0)); }\n",
                "uniform samplerCubeShadow sky;\nvoid main() { finalColor = vec4(texture(sky, vec4(1.0))); }\n", "uniform samplerCube sky[2];\nvoid main() { finalColor = texture(sky[1], vec3(1.0)); }\n"] {
        refuse_text("", tprint("#version 330\nout vec4 finalColor;\n%", it),
                    "'sky' is neither a sampler2D nor a samplerCube. Other kinds of textures and lists of textures are not supported yet.");
    }
    READS_FLAT_SKY :: "#version 330\nin vec3 vertexPosition;\nuniform sampler2D sky;\nout float height;\nvoid main() { height = texture(sky, vec2(0.5)).r; gl_Position = vec4(vertexPosition, 1.0); }\n";
    refuse_text(READS_FLAT_SKY, "#version 330\nin float height;\nuniform samplerCube sky;\nout vec4 finalColor;\nvoid main() { finalColor = height*texture(sky, vec3(1.0)); }\n",
                "The uniform 'sky' has different types in the two stages.");
    refuse_text(READS_FLAT_SKY, "#version 330\nuniform samplerCube sky;\nout vec4 finalColor;\nvoid main() { finalColor = texture(sky, vec3(1.0)); }\n",
                "The uniform 'sky' has different types in the two stages.");
    refuse_text("", "#version 330\nout vec4 finalColor;\nuniform Lights { vec4 color; };\nvoid main() { finalColor = color; }\n",
                "The block 'Lights' is not supported. Write its values as single uniforms.");

    refuse_text("#version 330\nin vec3 vertexPosition;\nuniform float size;\nvoid main() { gl_Position = vec4(size*vertexPosition, 1.0); }\n",
                "#version 330\nout vec4 finalColor;\nuniform vec4 size;\nvoid main() { finalColor = size; }\n",
                "The uniform 'size' has different types in the two stages.");
    refuse_text(PASSES_GAIN, "#version 330\nuniform sampler2D gain;\nin float passed;\nout vec4 finalColor;\nvoid main() { finalColor = texture(gain, vec2(passed)); }\n",
                "The uniform 'gain' has different types in the two stages.");
    refuse_text(PASSES_GAIN, "#version 330\nuniform float gain = 0.8;\nin float passed;\nout vec4 finalColor;\nvoid main() { finalColor = vec4(passed, gain, 0.0, 1.0); }\n",
                "The uniform 'gain' has different start values in the two stages.");
    refuse_text("#version 330\nin vec3 vertexPosition;\nuniform bool on;\nvoid main() { gl_Position = vec4(on ? vertexPosition : vec3(0.0), 1.0); }\n",
                "#version 330\nout vec4 finalColor;\nuniform uint on;\nvoid main() { finalColor = vec4(float(on)); }\n",
                "The uniform 'on' has different types in the two stages.");
    refuse_text("", "#version 330\nout vec4 finalColor;\nuniform vec4 list[1025];\nuniform int place;\nvoid main() { finalColor = list[place]; }\n",
                "The uniforms of one stage can have at most 16384 bytes.");
    textures: String_Builder;
    textures.allocator = temp;
    append(*textures, "#version 330\nout vec4 finalColor;\n");
    for 0..16 print_to_builder(*textures, "uniform sampler2D t%;\n", it);
    append(*textures, "void main() { finalColor = vec4(0.0);\n");
    for 0..16 print_to_builder(*textures, "finalColor += texture(t%, vec2(0.5));\n", it);
    append(*textures, "}\n");
    refuse_text("", builder_to_string(*textures,, temp), "A shader can read at most 16 textures.");

    shader, error := load_shader("", "no-such-file.fs");
    check(!shader.id && error != "", "a missing file is refused");
    path := tprint("%/broken.fs", output);
    check(save_file_text(path, "#version 330\nvoid main() { missing(); }\n"), "write the broken file");
    shader, error = load_shader("", path);
    message := tprint("The fragment stage does not compile. %:2: error: 'missing' : no matching overloaded function found", path);
    check(!shader.id && error == message, tprint("expected '%', got '%'", message, error));

    unused := shader_from("", "#version 330\nin vec4 glow;\nout vec4 finalColor;\nuniform sampler2D sampler;\nuniform samplerCube sky;\nvoid main() { finalColor = texture(sampler, vec2(0.5)); }\n");
    accept(#code set_shader_value_texture(unused, location(unused, "sampler"), bricks));
    start_frame();
    begin(unused);
    accept(#code draw_rectangle(0, 0, 10, 10, WHITE));
    paint(*expected, 0, 0, 10, 10, BRICK);
    end();
    show("unused-names");
    accept(#code unload_shader(unused));
}

load_and_unload_shaders :: () {
    start_frame();
    for 0..3 {
        shader := shader_from("", VALUES);
        set(shader, "single", 0.4);
        begin(shader);
        fill(20 * it, 0, 20, 20, WHITE, .{102, 0, 0, 255});
        end();
        accept(#code unload_shader(shader));
    }
    show("memory");
}

check_other_ways_to_write :: () {
    draw_with :: (x: int, text: string, shown: Color) {
        shader := shader_from("", text);
        begin(shader);
        accept(#code draw_texture(bricks, x, 0, WHITE));
        end();
        paint(*expected, x, 0, 10, 10, shown);
        accept(#code unload_shader(shader));
    }
    start_frame();
    draw_with(0, "\xEF\xBB\xBF#version 330\nin vec2 fragTexCoord;\nout vec4 finalColor;\nuniform sampler2D texture0;\nvoid main() { finalColor = texture2D(texture0, fragTexCoord); }\n", BRICK);
    draw_with(20, "#version 330\nvoid main() { gl_FragColor = vec4(0.0, 1.0, 0.0, 1.0); }\n", PURE_GREEN);
    draw_with(40, "#version 330\nout vec4 other;\nout vec4 finalColor;\nvoid main() { finalColor = vec4(1.0, 0.0, 0.0, 1.0); }\n", PURE_RED);
    draw_with(60, "#version 330\nout vec4 other;\nlayout(location = 0) out vec4 finalColor;\nvoid main() { finalColor = vec4(1.0, 0.0, 0.0, 1.0); }\n", PURE_RED);
    draw_with(80, "/* #version 100\n#extension GL_X : enable */\n#version 330\n#ifdef GL_ES\n#extension GL_OES_standard_derivatives : enable\n#endif\nout vec4 finalColor;\nvoid main() { finalColor = vec4(gl_FragCoord.x > 80.0 ? 1.0 : 0.0, 0.0, 0.0, 1.0); }\n", PURE_RED);
    draw_with(100, "#version 330\nin vec2 fragTexCoord;\nout vec4 finalColor;\nuniform sampler2D texture0;\nvoid main() { finalColor = texture2D(texture0, fragTexCoord, 0.0); }\n", BRICK);
    draw_with(120, "#version 330 /* a comment\nover two lines */ // and /* one more\nout vec4 finalColor;\nvoid main() { finalColor = vec4(gl_FragCoord.x > 120.0 ? 1.0 : 0.0, 0.0, 0.0, 1.0); }\n", PURE_RED);
    show("other-ways");
}

check_memory :: () {
    for 0..3 load_and_unload_shaders();
    allocations_before_this_call_will_not_be_considered_leaks();
    {
        auto_release_temp();
        load_and_unload_shaders();
    }
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries check(false, tprint("% arrays with % bytes were never released", it.count, it.bytes));
}

check_unset_textures :: () {
    shader := shader_from(#string GLSL
#version 330
in vec3 vertexPosition;
in vec2 vertexTexCoord;
out vec4 readBefore;
out vec2 fragTexCoord;
uniform mat4 mvp;
uniform float across;
uniform sampler2D colors;
void main() {
    readBefore = texture(colors, vec2(across, 0.5));
    fragTexCoord = vertexTexCoord;
    gl_Position = mvp*vec4(vertexPosition, 1.0);
}
GLSL, #string GLSL
#version 330
in vec4 readBefore;
in vec2 fragTexCoord;
out vec4 finalColor;
uniform float across;
uniform sampler2D texture0;
uniform sampler2D other;
void main() {
    vec4 later = texture(other, vec2(across, 0.5));
    finalColor = fragTexCoord.x < 0.5 ? readBefore : later*texture(texture0, vec2(across, 0.5)).a;
}
GLSL);
    skies := shader_from("", "#version 330\nuniform samplerCube sky;\nout vec4 finalColor;\nvoid main() { finalColor = texture(sky, vec3(1.0, 0.0, 0.0)) + vec4(0.2, 0.0, 0.0, 0.0); }\n");
    LEFT  :: Color.{200, 0, 0, 255};
    RIGHT :: Color.{0, 200, 0, 255};
    image := gen_image_color(2, 1, LEFT);
    accept(#code image_draw_pixel(*image, 1, 0, RIGHT));
    pair, error := load_texture_from_image(image);
    check(!error, error);
    unload_image(image);
    Case :: struct { across: float32; wrap: TextureWrap; filter: TextureFilter; shown: Color; }
    start_frame();
    for Case.[.{-0.25, .REPEAT, .POINT, RIGHT}, .{-0.25, .CLAMP, .POINT, LEFT}, .{0.5, .CLAMP, .BILINEAR, .{100, 100, 0, 255}}] {
        begin(shader);
        set(shader, "across", it.across);
        accept(#code set_texture_wrap(pair, it.wrap));
        accept(#code set_texture_filter(pair, it.filter));
        accept(#code draw_texture(pair, .{0, 0, 2, 1}, .{xx (40 * it_index), 0, 20, 20}, .{0, 0}, 0, WHITE));
        paint(*expected, 40 * it_index, 0, 20, 20, it.shown);
        fill(40 * it_index, 40, 20, 20, BRICK, WHITE);
        begin(skies);
        accept(#code draw_texture(pair, .{0, 0, 2, 1}, .{xx (40 * it_index), 80, 20, 20}, .{0, 0}, 0, WHITE));
        paint(*expected, 40 * it_index, 80, 20, 20, .{51, 0, 0, 255});
    }
    end();
    show("unset-textures");
    accept(#code unload_texture(pair));
    accept(#code unload_shader(shader));
    accept(#code unload_shader(skies));
}

check_refused_3d :: () {
    refused :: ($call: string) -> string {
        return #run tprint("% needs the Vulkan renderer. Direct3D 12 does not support it yet.", call);
    }
    dot := solid_texture(PURE_GREEN);
    camera := window_camera();
    start_frame();
    begin_view();
    begin(swap);
    refuse(refused("draw_cube() with an own shader"), #code draw_cube(at(20, 20, 100), 40, 40, 40, HIDDEN));
    refuse(refused("draw_triangle_3d() with an own shader"), #code draw_triangle_3d(at(0, 0, 100), at(0, 50, 100), at(50, 50, 100), HIDDEN));
    refuse(refused("draw_line_3d() with an own shader"), #code draw_line_3d(at(0, 0, 100), at(50, 50, 100), HIDDEN));
    refuse(refused("draw_billboard() with an own shader"), #code draw_billboard(camera, dot, at(20, 20, 100), 20));
    end();
    draw_box(60, 0, 20, 20, 100, PURE_RED);
    paint(*expected, 60, 0, 20, 20, PURE_RED);
    end_view();
    begin(swap);
    fill(100, 0, 20, 20, BRICK, SWAPPED_BRICK);
    end();
    show("refused-3d");
    accept(#code unload_texture(dot));
}

check_depth_in_a_shader :: () {
    target := new_target(20, 20);
    nearness := shader_from("", NEARNESS);
    accept(#code set_texture_filter(target.depth, .BILINEAR));
    accept(#code set_shader_value_texture(nearness, location(nearness, "depth"), target.depth));
    start_frame();
    begin_target(target, HIDDEN);
    begin_target_view(target);
    draw_box(0, 0, 10, 20, 100, HIDDEN);
    accept(#code end_mode_3d());
    accept(#code end_texture_mode());
    begin(nearness);
    fill(0, 0, 80, 40, HIDDEN, PURE_RED);
    paint(*expected, 0, 0, 40, 40, PURE_GREEN);
    end();
    show("depth-in-a-shader");
    accept(#code unload_shader(nearness));
    accept(#code unload_render_texture(target));
}

check_all :: (name: string) {
    round = name;
    bricks = solid_texture(BRICK);
    swap = shader_from("", SWAP);
    check_shapes_and_pictures();
    check_unusable_numbers();
    check_round_shapes();
    check_values();
    check_start_values();
    check_older_versions();
    check_numbers_of_another_kind();
    check_many_values();
    check_wrap();
    check_coordinates();
    check_shape_coordinates();
    check_second_textures();
    check_unset_textures();
    check_release_while_draws_wait();
    check_vertex_stage();
    check_numbers_of_corners();
    check_front_faces();
    check_moved_lines();
    if VULKAN {
        check_3d_shapes();
        check_billboards();
        check_normals();
    } else check_refused_3d();
    check_depth_in_a_shader();
    check_with_other_scopes();
    check_nested_and_missing_ends();
    check_reading_a_target_in_the_frame();
    check_float_target();
    check_vertex_stage_reads_a_target();
    check_locations();
    check_refused_texts();
    check_other_ways_to_write();
    check_memory();
    accept(#code unload_shader(swap));
    accept(#code unload_texture(bricks));
    reset_temporary_storage();
}

check_nothing_survives_the_window :: () {
    shader := shader_from("", SWAP);
    last := shader.id;
    start_frame();
    begin(shader);
    accept(#code draw_rectangle(0, 0, 10, 10, BRICK));
    close_window();
    check(!is_shader_valid(shader), "a shader ends with its window");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    next := shader_from("", SWAP);
    check(next.id > last, "a number was used again in the next window");
    refuse(NO_SHADER, #code set_shader_value(shader, 0, 1.0));
    accept(#code unload_shader(next));
}

check_missing_compiler :: (expected_start: string) {
    shader, error := load_shader_from_memory("", "");
    print("%\n", error);
    check(!is_shader_valid(shader) && begins_with(error, expected_start), "expected another text for the compiler");
    start_frame();
    refuse(NO_SHADER, #code begin_shader_mode(shader));
    fill(0, 0, 20, 20, BRICK, BRICK);
    round = "no-compiler";
    show("frame");
    close_window();
    print("PASS without the compiler\n");
    exit(0);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2 || args.count == 4, "usage: own_shaders.exe OUTPUT_DIRECTORY [missing | runtime LIBRARY]");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    early, error := load_shader_from_memory("", "");
    check(!early.id && error == "Open a window before loading a shader.", error);
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    if args.count == 4 {
        library := args[3];
        renderer := ifx library == "shaderc_shared.dll" then "" else " on Direct3D 12";
        if args[2] == "missing" check_missing_compiler(tprint("Own shaders% need % beside the program.", renderer, library));
        check_missing_compiler(tprint("% needs the Microsoft Visual C++ runtime for x64", library));
    }
    check_all("first");
    accept(#code set_window_size(420, 240));
    poll_input_events();
    check(get_screen_width() == 420 && get_screen_height() == 240, "the window did not take the new size");
    check_all("resized");
    check_renderer(DRAWING_RENDERER, renderer_info());
    check_nothing_survives_the_window();
    check_all("reopened");
    check_nothing_survives_the_window();
    close_window();
    print("PASS own shaders\n");
}

#import "String";
