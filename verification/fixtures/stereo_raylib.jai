#import "Basic";
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
Raylib :: #import "Extensions/Raylib";
#load "renderer_check.jai";

Size :: struct { width, height: s32; }

Scene :: struct {
    name: string;
    size: Size;
    draw: (with_raylib: bool);
}

EXAMPLE :: Size.{2160, 1200};
WINDOW :: Size.{800, 450};
VISITOR :: Camera3D.{position = .{5, 2, 5}, target = .{0, 2, 0}, up = .{0, 1, 0}, fovy = 60};
HEADSETS :: VrDeviceInfo.[
    .{2160, 1200, 0.133793, 0.0669, 0.041, 0.07, 0.07, .[1, 0.22, 0.24, 0], .[0.996, -0.004, 1.014, 0]},
    .{1280, 800, 0.14976, 0.0935, 0.041, 0.0635, 0.064, .[1, 0.22, 0.24, 0], .[0.996, -0.004, 1.014, 0]},
    .{2880, 1601, 0.12, 0.07, 0.039, 0.063, 0.0605, .[1, 0.1, 0.05, 0.02], .[1, 0, 1, 0]},
    .{1919, 1081, 0.1, 0.05, 0.05, 0.045, 0.058, .[0.9, 0.3, 0, 0.1], .[1, 0, 1, 0]}
];

INSTANCES :: #string GLSL
#version 330
in vec3 vertexPosition;
in vec2 vertexTexCoord;
in mat4 instanceTransform;
uniform mat4 mvp;
out vec2 place;
void main() {
    place = vertexTexCoord;
    gl_Position = mvp*instanceTransform*vec4(vertexPosition, 1.0);
}
GLSL

PLACES :: #string GLSL
#version 330
in vec2 place;
out vec4 finalColor;
void main() { finalColor = vec4(floor(place*4.0)/4.0, 0.5, 1.0); }
GLSL

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    close_window();
    exit(1);
}

accept :: (action: Code) #expand {
    ok, error := #insert action;
    check(ok && !error, error);
}

compare :: (theirs: Code, ours: Code, caller := #scope_caller) #expand {
    if caller.with_raylib {
        #insert theirs;
    } else {
        accept(ours);
    }
}

raylib :: (color: Color) -> Raylib.Color {
    return .{color.r, color.g, color.b, color.a};
}

raylib :: (v: Vector3) -> Raylib.Vector3 {
    return .{v.x, v.y, v.z};
}

raylib :: (camera: Camera3D) -> Raylib.Camera3D {
    return .{raylib(camera.position), raylib(camera.target), raylib(camera.up), camera.fovy, xx camera.projection};
}

raylib :: (matrix: Matrix) -> Raylib.Matrix {
    #assert size_of(Matrix) == size_of(Raylib.Matrix);
    same := matrix;
    return (cast(*Raylib.Matrix) *same).*;
}

units_between :: (a: float32, b: float32) -> s64 {
    ordered :: (value: float32) -> s64 {
        bits := cast(s64) (cast(*s32) *value).*;
        return ifx bits < 0 then S32_MIN - bits else bits;
    }
    return abs(ordered(a) - ordered(b));
}

check_configs :: () {
    farthest, equal, numbers: s64;
    for planes: ([2] float64).[.[0.05, 4000], .[0.1, 250]] {
        Raylib.rlSetClipPlanes(planes[0], planes[1]);
        accept(#code set_clip_planes(planes[0], planes[1]));
        for headset: HEADSETS {
            same := headset;
            theirs := Raylib.LoadVrStereoConfig((cast(*Raylib.VrDeviceInfo) *same).*);
            ours, error := load_vr_stereo_config(headset);
            check(!error, error);
            #assert size_of(Raylib.VrStereoConfig) == size_of(VrStereoConfig);
            COUNT :: size_of(VrStereoConfig) / size_of(float32);
            a, b := cast(*[COUNT] float32) *theirs, cast(*[COUNT] float32) *ours;
            for a.* {
                distance := units_between(it, b.*[it_index]);
                if distance > 3 print("number % is % in raylib and % here\n", it_index, it, b.*[it_index]);
                farthest = max(farthest, distance);
                equal += xx (distance == 0);
                numbers += 1;
            }
        }
    }
    Raylib.rlSetClipPlanes(0.05, 4000);
    accept(#code set_clip_planes(0.05, 4000));
    print("% of % numbers in the configs equal raylib's, the others lie at most % steps of a float32 away\n", equal, numbers, farthest);
    check(farthest <= 3, "a config differs from raylib's");
}

example_config :: () -> VrStereoConfig {
    config, error := load_vr_stereo_config(HEADSETS[0]);
    check(!error, error);
    return config;
}

raylib_config :: () -> Raylib.VrStereoConfig {
    headset := HEADSETS[0];
    return Raylib.LoadVrStereoConfig((cast(*Raylib.VrDeviceInfo) *headset).*);
}

begin_both :: (with_raylib: bool) {
    compare(#code { Raylib.rlDrawRenderBatchActive(); Raylib.BeginVrStereoMode(raylib_config()); }, #code begin_vr_stereo_mode(example_config()));
}

end_both :: (with_raylib: bool) {
    compare(#code { Raylib.rlDrawRenderBatchActive(); Raylib.EndVrStereoMode(); }, #code end_vr_stereo_mode());
}

begin_view :: (with_raylib: bool) {
    compare(#code Raylib.BeginMode3D(raylib(VISITOR)), #code begin_mode_3d(VISITOR));
}

end_view :: (with_raylib: bool) {
    compare(#code Raylib.EndMode3D(), #code end_mode_3d());
}

draw_example :: (with_raylib: bool) {
    compare(#code Raylib.DrawCube(.{0, 0, 0}, 1.9, 1.9, 1.9, raylib(RED)), #code draw_cube(.{0, 0, 0}, 1.9, 1.9, 1.9, RED));
    compare(#code Raylib.DrawCubeWires(.{0, 0, 0}, 1.91, 1.91, 1.91, raylib(MAROON)), #code draw_cube_wires(.{0, 0, 0}, 1.91, 1.91, 1.91, MAROON));
    compare(#code Raylib.DrawGrid(40, 1), #code draw_grid(40, 1));
}

draw_one_view :: (with_raylib: bool) {
    begin_view(with_raylib);
    draw_example(with_raylib);
    end_view(with_raylib);
}

draw_simulator :: (with_raylib: bool) {
    begin_both(with_raylib);
    begin_view(with_raylib);
    draw_example(with_raylib);
    end_view(with_raylib);
    end_both(with_raylib);
}

draw_mono_around :: (with_raylib: bool) {
    begin_view(with_raylib);
    compare(#code Raylib.DrawSphere(.{0, 4, 0}, 0.5, raylib(GOLD)), #code draw_sphere(.{0, 4, 0}, 0.5, GOLD));
    end_view(with_raylib);
    draw_simulator(with_raylib);
    begin_view(with_raylib);
    compare(#code Raylib.DrawCube(.{1, 3, 0}, 0.5, 0.5, 0.5, raylib(BLUE)), #code draw_cube(.{1, 3, 0}, 0.5, 0.5, 0.5, BLUE));
    end_view(with_raylib);
    compare(#code Raylib.DrawRectangle(10, 10, 50, 20, raylib(LIME)), #code draw_rectangle(10, 10, 50, 20, LIME));
}

COPIES :: 5;

copies :: () -> [COPIES] Matrix {
    transforms: [COPIES] Matrix;
    for * transforms it.* = matrix_multiply(matrix_rotate_y(0.3 * it_index), matrix_translate(xx (it_index - 2), 1 + 0.5 * it_index, -1));
    return transforms;
}

draw_kinds :: (with_raylib: bool) {
    begin_both(with_raylib);
    begin_view(with_raylib);
    draw_example(with_raylib);
    if with_raylib {
        mesh := Raylib.GenMeshCube(0.6, 0.6, 0.6);
        material := Raylib.LoadMaterialDefault();
        material.shader = Raylib.LoadShaderFromMemory(temp_c_string(INSTANCES), temp_c_string(PLACES));
        transforms := copies();
        Raylib.DrawMeshInstanced(mesh, material, xx transforms.data, COPIES);
        Raylib.DrawMesh(mesh, Raylib.LoadMaterialDefault(), raylib(matrix_translate(2, 2, 1)));
    } else {
        mesh := gen_mesh_cube(0.6, 0.6, 0.6);
        material := load_material_default();
        error: string;
        material.shader, error = load_shader_from_memory(INSTANCES, PLACES);
        check(!error, error);
        accept(#code draw_mesh_instanced(mesh, material, copies()));
        accept(#code draw_mesh(mesh, load_material_default(), matrix_translate(2, 2, 1)));
    }
    compare(#code Raylib.DrawSphereWires(.{-2, 2, 0}, 0.8, 8, 12, raylib(DARKGREEN)), #code draw_sphere_wires(.{-2, 2, 0}, 0.8, 8, 12, DARKGREEN));
    compare(#code Raylib.DrawLine3D(.{4.6, 2.2, 4}, .{-3, -1, 8}, raylib(BLACK)), #code draw_line_3d(.{4.6, 2.2, 4}, .{-3, -1, 8}, BLACK));
    end_view(with_raylib);
    end_both(with_raylib);
}

draw_flat :: (with_raylib: bool) {
    begin_both(with_raylib);
    begin_view(with_raylib);
    draw_example(with_raylib);
    end_view(with_raylib);
    compare(#code Raylib.BeginMode2D(.{zoom = 0.002}), #code begin_mode_2d(.{zoom = 0.002}));
    if with_raylib Raylib.rlDisableBackfaceCulling();
    compare(#code Raylib.DrawRectangle(20, 20, 200, 100, raylib(BLUE)), #code draw_rectangle(20, 20, 200, 100, BLUE));
    compare(#code Raylib.DrawCircle(-100, 150, 40, raylib(GREEN)), #code draw_circle(-100, 150, 40, GREEN));
    compare(#code Raylib.DrawRectangleRounded(.{-200, -150, 150, 100}, 0.5, 6, raylib(VIOLET)), #code draw_rectangle_rounded(.{-200, -150, 150, 100}, 0.5, 6, VIOLET));
    compare(#code Raylib.DrawLineEx(.{40, -40}, .{200, -160}, 12, raylib(ORANGE)), #code draw_line(.{40, -40}, .{200, -160}, 12, ORANGE));
    compare(#code Raylib.DrawText("HUD".data, 30, 50, 60, raylib(WHITE)), #code draw_text("HUD", 30, 50, 60, WHITE));
    compare(#code Raylib.DrawCircleLines(-100, 150, 60, raylib(BLACK)), #code draw_circle_lines(-100, 150, 60, BLACK));
    compare(#code Raylib.DrawRectangleLines(20, 140, 200, 60, raylib(RED)), #code draw_rectangle_lines(20, 140, 200, 60, RED));
    compare(#code Raylib.DrawLine(0, 0, -300, 100, raylib(BLACK)), #code draw_line(0, 0, -300, 100, BLACK));
    if with_raylib { Raylib.rlDrawRenderBatchActive(); Raylib.rlEnableBackfaceCulling(); }
    compare(#code Raylib.EndMode2D(), #code end_mode_2d());
    end_both(with_raylib);
}

draw_clipped :: (with_raylib: bool) {
    compare(#code Raylib.BeginScissorMode(200, 100, 500, 250), #code begin_scissor_mode(200, 100, 500, 250));
    compare(#code Raylib.ClearBackground(raylib(SKYBLUE)), #code clear_background(SKYBLUE));
    draw_simulator(with_raylib);
    compare(#code Raylib.EndScissorMode(), #code end_scissor_mode());
}

their_picture :: (scene: Scene) -> [] Color {
    width, height := scene.size.width, scene.size.height;
    target := Raylib.LoadRenderTexture(width, height);
    defer Raylib.UnloadRenderTexture(target);
    Raylib.BeginTextureMode(target);
    Raylib.ClearBackground(raylib(RAYWHITE));
    scene.draw(with_raylib = true);
    Raylib.EndTextureMode();
    image := Raylib.LoadImageFromTexture(target.texture);
    defer Raylib.UnloadImage(image);
    check(image.data != null, "read raylib's picture");
    pixels := NewArray(width * height, Color);
    for y: 0..height - 1 memcpy(*pixels[y * width], cast(*Color) image.data + (height - 1 - y) * width, width * size_of(Color));
    return pixels;
}

our_picture :: (scene: Scene) -> Image {
    target, error := load_render_texture(scene.size.width, scene.size.height);
    check(!error, error);
    accept(#code begin_texture_mode(target));
    accept(#code clear_background(RAYWHITE));
    scene.draw(with_raylib = false);
    accept(#code end_texture_mode());
    image:, error = load_image_from_texture(target.texture);
    check(!error, error);
    accept(#code unload_render_texture(target));
    return image;
}

save :: (pixels: *void, size: Size, folder: string, name: string) {
    image := Image.{data = .{size.width * size.height * size_of(Color), xx pixels}, width = size.width, height = size.height};
    accept(#code export_image(image, tprint("%/%.png", folder, name)));
}

check_scene :: (scene: Scene, theirs: [] Color, folder: string) {
    ours := our_picture(scene);
    defer unload_image(ours);
    save(theirs.data, scene.size, folder, tprint("%-raylib", scene.name));
    save(ours.data.data, scene.size, folder, tprint("%-mrknlib", scene.name));
    pixels: [] Color = .{theirs.count, xx ours.data.data};
    moved, missing: s64;
    for pixels if !same_color(it, theirs[it_index]) {
        if has_color_nearby(pixels, scene.size, it_index, theirs[it_index]) && has_color_nearby(theirs, scene.size, it_index, it) {
            moved += 1;
        } else {
            missing += 1;
        }
    }
    print("%: % of % pixels lie one pixel away, % differ\n", scene.name, moved, pixels.count, missing);
    check(moved <= pixels.count / 1000 && missing <= 10, scene.name);
}

same_color :: (a: Color, b: Color) -> bool {
    return a.r == b.r && a.g == b.g && a.b == b.b;
}

has_color_nearby :: (pixels: [] Color, size: Size, index: s64, color: Color) -> bool {
    x, y := index % size.width, index / size.width;
    for row: max(y - 1, 0)..min(y + 1, size.height - 1) {
        for column: max(x - 1, 0)..min(x + 1, size.width - 1) {
            if same_color(pixels[row * size.width + column], color) return true;
        }
    }
    return false;
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: stereo_raylib.exe OUTPUT_DIRECTORY");
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    scenes := Scene.[
        .{"one-view", EXAMPLE, draw_one_view},
        .{"simulator", EXAMPLE, draw_simulator},
        .{"simulator-odd-width", .{801, 450}, draw_simulator},
        .{"mono-around", WINDOW, draw_mono_around},
        .{"kinds", .{1001, 600}, draw_kinds},
        .{"flat", .{1000, 600}, draw_flat},
        .{"clipped", WINDOW, draw_clipped}
    ];

    Raylib.SetTraceLogLevel(xx Raylib.LOG_WARNING);
    Raylib.SetConfigFlags(xx Raylib.FLAG_WINDOW_HIDDEN);
    Raylib.InitWindow(WINDOW.width, WINDOW.height, "raylib reference");
    check(Raylib.IsWindowReady(), "open raylib's hidden window");
    theirs: [scenes.count] [] Color;
    for scenes theirs[it_index] = their_picture(it);

    accept(#code init_window(WINDOW.width, WINDOW.height, "mrknlib stereo like raylib"));
    check_configs();
    for scenes check_scene(it, theirs[it_index], args[1]);
    check_renderer(DRAWING_RENDERER, renderer_info());
    close_window();
    print("PASS stereo mode like raylib\n");
}
