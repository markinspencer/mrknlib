#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "mrknlib";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
#load "arms.jai";

TITLE :: "mrknlib models";
WIDTH :: 512;
HEIGHT :: 384;
VULKAN :: #run DRAWING_RENDERER != .D3D12;
CABIN :: "assets/models/cabin.obj";
TINT :: Color.{100, 200, 50, 255};
SIN_60 :: 0.8660254;
ROOT_HALF :: 0.70710678;

Shown :: struct {
    arm: int;
    left, bottom, right, top: int;
}

UNTURNED :: Shown.[.{0, 0, 0, 6, 1}, .{1, 0, 1, 1, 4}, .{2, 0, 0, 1, 1}];
TURNED_X :: Shown.[.{0, 0, -1, 6, 0}, .{2, 0, -3, 1, -1}, .{1, 0, -1, 1, 0}];
TURNED_Y :: Shown.[.{0, 0, 0, 1, 1}, .{1, 0, 1, 1, 4}, .{2, 1, 0, 3, 1}];
TURNED_Z :: Shown.[.{0, -1, 0, 0, 6}, .{1, -4, 0, -1, 1}, .{2, -1, 0, 0, 1}];

arms: Model;
last_printed_error: string;

keep_error :: (message: string, data: *void, info: Log_Info) {
    if info.common_flags & .ERROR last_printed_error = copy_string(message,, temp);
}

expect_arms :: (x: int, y: int, cell: int, shown: [] Shown, colors: [] Color = .[ARMS[0].color, ARMS[1].color, ARMS[2].color]) {
    for shown paint(*expected, x + it.left * cell, y - it.top * cell, (it.right - it.left) * cell, (it.top - it.bottom) * cell, colors[it.arm]);
}

middle :: (x: float32, y: float32) -> Vector3 {
    return at(x, y, FAR_AWAY);
}

load :: (file_name: string) -> Model {
    model, error := load_model(file_name);
    check(!error, error);
    return model;
}

model_of :: (mesh: Mesh) -> Model {
    model, error := load_model_from_mesh(mesh);
    check(!error, error);
    return model;
}

check_quarter_turns :: () {
    start_frame();
    begin_view();
    accept(#code draw_model(arms, middle(20, 60), 10));
    accept(#code draw_model(arms, middle(100, 20), .{1, 0, 0}, 90, .{10, 10, 10}));
    accept(#code draw_model(arms, middle(180, 60), .{0, 1, 0}, 90, .{10, 10, 10}));
    accept(#code draw_model(arms, middle(270, 80), .{0, 0, 1}, 90, .{10, 10, 10}));
    accept(#code draw_model(arms, middle(300, 60), .{0, 0, 0}, 90, .{10, 10, 10}));
    accept(#code draw_model(arms, middle(100, 180), .{0, 0, 3}, 90, .{10, 20, 5}));
    accept(#code draw_model(arms, middle(320, 160), 10, TINT));
    accept(#code draw_model(arms, middle(440, 160), 0));
    placed := arms;
    placed.transform = matrix_translate(2, 0, 0);
    accept(#code draw_model(placed, middle(200, 180), .{0, 0, 1}, 90, .{10, 10, 10}));
    placed.transform = matrix_rotate_x(PI / 2);
    accept(#code draw_model(placed, middle(260, 180), .{0, 0, 1}, 90, .{10, 10, 10}));
    end_view();

    expect_arms(20, 60, 10, UNTURNED);
    expect_arms(100, 20, 10, TURNED_X);
    expect_arms(180, 60, 10, TURNED_Y);
    expect_arms(270, 80, 10, TURNED_Z);
    expect_arms(300, 60, 10, UNTURNED);
    expect_arms(100, 180, 10, Shown.[.{0, -2, 0, 0, 6}, .{1, -8, 0, -2, 1}, .{2, -2, 0, 0, 1}]);
    expect_arms(320, 160, 10, UNTURNED, Color.[.{80, 40, 10, 255}, .{20, 160, 20, 255}, .{20, 80, 40, 255}]);
    expect_arms(200, 160, 10, TURNED_Z);
    expect_arms(260, 180, 10, Shown.[.{0, 0, 0, 1, 6}, .{2, 1, 0, 3, 1}, .{1, 0, 0, 1, 1}]);
    show("quarter-turns");
}

check_files :: () {
    models: [3] Model;
    for string.["arms.obj", "arms.GLB", "arms.iqm"] models[it_index] = load(tprint("%/%", output, it));
    start_frame();
    begin_view();
    for models {
        check(it.meshes.count == 3 && is_model_valid(it), "each file has three meshes");
        y := 70 + 100 * it_index;
        accept(#code draw_model(it, middle(40, xx y), 10));
        accept(#code draw_model(it, middle(160, xx y), .{0, 1, 0}, 90, .{10, 10, 10}));
        expect_arms(40, y, 10, UNTURNED);
        expect_arms(160, y, 10, TURNED_Y);
    }
    end_view();
    show("three-kinds-of-files");
    for models accept(#code unload_model(it));

    wave, error := load_model_animations(tprint("%/arms.iqm", output));
    check(!error && wave.count == 1 && wave[0].name == "wave", error);
    accept(#code unload_model_animations(wave));
}

check_animations_of_a_file :: () {
    file := tprint("%/arms.GLB", output);
    model := load(file);
    turns, error := load_model_animations(file);
    check(!error && turns.count == 3 && turns[0].name == "x" && turns[2].keyframe_poses.count == 61, error);
    if turns.count != 3 return;

    start_frame();
    begin_view();
    accept(#code draw_model(model, middle(20, 60), 10));
    expect_arms(20, 60, 10, UNTURNED);
    if VULKAN {
        for turns {
            accept(#code update_model_animation(model, it, 60));
            accept(#code draw_model(model, middle(xx (100 + 100 * it_index), 60), 10));
        }
        expect_arms(100, 60, 10, TURNED_X);
        expect_arms(200, 60, 10, TURNED_Y);
        expect_arms(300, 60, 10, TURNED_Z);
        accept(#code update_model_animation(model, turns[0], 0));
    } else {
        refuse("update_model_animation() needs the Vulkan renderer. Direct3D 12 does not support it yet.", #code update_model_animation(model, turns[0], 60));
    }
    accept(#code draw_model(model, middle(20, 160), 10));
    expect_arms(20, 160, 10, UNTURNED);
    end_view();
    show("animations-of-a-file");
    accept(#code unload_model_animations(turns));
    accept(#code unload_model(model));
}

CABIN_COLORS :: Color.[
    .{240, 48, 48, 255},  .{48, 208, 112, 255},
    .{252, 176, 64, 255}, .{24, 199, 211, 255},
    .{169, 96, 224, 255}, .{252, 216, 72, 255},
    .{72, 128, 240, 255}, .{224, 88, 160, 255}
];

inside_wall :: (x: int, y: int) -> bool {
    return 160 <= x && x < 352 && 160 <= y && y < 256;
}

front_of_cabin :: (x: int, y: int) -> Color {
    if y < 160 && x + y >= 319 && x <= 2 * y + 32 return CABIN_COLORS[2];
    if !inside_wall(x, y) return BACKGROUND;
    return CABIN_COLORS[2 * ((y - 160) / 24) + (x - 160) / 96];
}

back_of_cabin :: (x: int, y: int) -> Color {
    if inside_wall(x, y) || (y < 160 && x + 2 * y >= 479 && x < y + 192) return CABIN_COLORS[0];
    return BACKGROUND;
}

check_cabin :: () {
    look :: (name: string, cabin: Model, z: float32, color_at: (x: int, y: int) -> Color) {
        start_frame();
        accept(#code begin_mode_3d(.{position = .{0, 0, z}, fovy = 90}));
        accept(#code draw_model(cabin, .{0, 0, 0}, 1));
        end_view();
        for * expected.pixels it.* = color_at(it_index % WIDTH, it_index / WIDTH);
        show(name);
    }
    cabin := load(CABIN);
    texture := new_picture(2, CABIN_COLORS);
    accept(#code set_material_texture(*cabin.materials[0], .DIFFUSE, texture));
    look("front-of-the-cabin", cabin, 4, front_of_cabin);
    look("back-of-the-cabin", cabin, -4, back_of_cabin);
    accept(#code unload_model(cabin));
    accept(#code unload_texture(texture));
}

new_picture :: (width: int, colors: [] Color) -> Texture2D {
    image := Image.{data = .{colors.count * size_of(Color), xx colors.data}, width = xx width, height = xx (colors.count / width)};
    texture, error := load_texture_from_image(image);
    check(!error, error);
    return texture;
}

plain :: (color: Color) -> Material {
    maps := NewArray(1, MaterialMap, allocator = temp);
    maps[0].color = color;
    return .{maps = maps};
}

check_materials :: () {
    start_frame();
    begin_view();
    accept(#code set_model_mesh_material(*arms, 0, 2));
    accept(#code draw_model(arms, middle(20, 60), 10));
    accept(#code set_model_mesh_material(*arms, 0, 0));
    materials := Material.[plain(GOLD), .{}];
    numbers := s64.[1, 0, 1];
    own := Model.{meshes = arms.meshes, materials = materials, mesh_material = numbers};
    check(is_model_valid(own), "a model that the program put together is valid");
    accept(#code draw_model(own, middle(120, 60), 10));
    accept(#code set_model_mesh_material(*own, 1, 1));
    accept(#code draw_model(own, middle(220, 60), 10));
    accept(#code draw_model(own, middle(320, 60), 10, TINT));
    end_view();
    blue := ARMS[2].color;
    expect_arms(20, 60, 10, UNTURNED, Color.[blue, ARMS[1].color, blue]);
    expect_arms(120, 60, 10, UNTURNED, Color.[WHITE, GOLD, WHITE]);
    expect_arms(220, 60, 10, UNTURNED, Color.[WHITE, WHITE, WHITE]);
    expect_arms(320, 60, 10, UNTURNED, Color.[TINT, TINT, TINT]);
    show("materials-of-a-model");

    refuse("The model has no mesh with this number.", #code set_model_mesh_material(*arms, 3, 0));
    refuse("The model has no mesh with this number.", #code set_model_mesh_material(*arms, -1, 0));
    refuse("The model has no material with this number.", #code set_model_mesh_material(*arms, 0, 3));
    refuse("The model has no material with this number.", #code set_model_mesh_material(*arms, 0, -1));
}

UNLOADED :: "This model is already unloaded.";
NOT_FINITE :: "The position, rotation and scale of a model must be finite.";
WRONG_MATERIAL :: "Model.mesh_material names a material that the model does not have.";

check_refused_models :: () {
    NOT_A_NUMBER :: FLOAT32_NAN;
    refuse("Call begin_mode_3d() before draw_model().", #code draw_model(arms, .{}, 1));
    unloaded := load(CABIN);
    accept(#code unload_model(unloaded));
    refuse("Provide a loaded model to unload_model(). This one was never loaded or is already unloaded.", #code unload_model(unloaded));
    refuse(UNLOADED, #code set_model_mesh_material(*unloaded, 0, 0));
    check(!is_model_valid(unloaded) && !is_model_valid(.{}), "an unloaded and an empty model are not valid");

    gone := new_picture(1, Color.[WHITE]);
    accept(#code unload_texture(gone));
    materials := Material.[plain(HIDDEN), plain(HIDDEN), plain(HIDDEN)];
    materials[2].maps[0].texture = gone;
    numbers := s64.[0, 1, 2];
    last_part_fails := Model.{meshes = arms.meshes, materials = materials, mesh_material = numbers};
    without_mesh := load(CABIN);
    accept(#code unload_mesh(without_mesh.meshes[0]));
    check(!is_model_valid(without_mesh), "a model with an unloaded mesh is not valid");
    without_material := load(tprint("%/arms.obj", output));
    accept(#code unload_material(without_material.materials[2]));
    without_material.materials[2].maps.data = null;
    check(!is_model_valid(without_material), "a model that uses an unloaded material is not valid");

    accept(#code begin_drawing());
    begin_view();
    draw_box(0, 0, 200, 200, 100, HIDDEN);
    end_view();
    accept(#code end_drawing());

    start_frame();
    begin_view();
    refuse("Provide a live texture. This one is already unloaded.", #code draw_model(last_part_fails, middle(20, 60), 10));
    accept(#code draw_model(arms, at(20, 60, 400), 10));
    refuse("Provide a live texture. This one is already unloaded.", #code draw_model(last_part_fails, at(30, 60, 300), 10));
    accept(#code draw_model(arms, at(30, 60, 450), 10));
    refuse(UNLOADED, #code draw_model(unloaded, middle(100, 60), 10));
    refuse(NOT_FINITE, #code draw_model(arms, middle(NOT_A_NUMBER, 60), 10, HIDDEN));
    refuse(NOT_FINITE, #code draw_model(arms, middle(100, 60), NOT_A_NUMBER, HIDDEN));
    numbers[2] = 3;
    refuse(WRONG_MATERIAL, #code draw_model(last_part_fails, middle(100, 60), 10));
    check(!is_model_valid(last_part_fails), "a model with a wrong material number is not valid");
    numbers[2] = -1;
    refuse(WRONG_MATERIAL, #code draw_model(last_part_fails, middle(100, 60), 10));
    last_part_fails.mesh_material.count = 2;
    refuse("Model.mesh_material needs one number for each mesh.", #code draw_model(last_part_fails, middle(100, 60), 10));
    refuse("Provide an uploaded mesh. This one was never uploaded or is already unloaded.", #code draw_model(without_mesh, middle(100, 60), 10));
    refuse("This material is already unloaded.", #code draw_model(without_material, middle(100, 60), 10));
    accept(#code set_model_mesh_material(*without_material, 2, 0));
    check(is_model_valid(without_material), "an unloaded material that no mesh uses does no harm");
    accept(#code draw_model(without_material, middle(200, 60), 10));
    accept(#code draw_model(.{}, middle(100, 60), 10));
    end_view();
    accept(#code unload_model(without_mesh));
    accept(#code unload_model(without_material));
    expect_arms(30, 60, 10, UNTURNED);
    expect_arms(20, 60, 10, UNTURNED);
    expect_arms(200, 60, 10, UNTURNED, Color.[ARMS[0].color, ARMS[1].color, ARMS[0].color]);
    show("refused-models");
}

check_transparent_models :: () {
    #if VULKAN {
        start_frame();
        begin_view();
        draw_box(20, 20, 60, 40, 600, BLACK);
        accept(#code draw_model(arms, middle(20, 60), 10, .{255, 255, 255, 51}));
        end_view();
        paint(*expected, 20, 20, 60, 40, BLACK);
        expect_arms(20, 60, 10, UNTURNED, Color.[.{41, 10, 10, 255}, .{10, 41, 20, 255}, HIDDEN]);
        paint(*expected, 20, 50, 10, 10, .{43, 28, 49, 255});
        show("transparent-model");
    } else {
        start_frame();
        begin_view();
        materials := Material.[plain(HIDDEN), plain(HIDDEN), plain(.{255, 0, 255, 128})];
        numbers := s64.[0, 1, 2];
        last_part_fails := Model.{meshes = arms.meshes, materials = materials, mesh_material = numbers};
        ok, error := draw_model(last_part_fails, middle(20, 60), 10);
        check(!ok && begins_with(error, "draw_mesh() with a transparent color needs the Vulkan renderer."), error);
        end_view();
        show("refused-on-direct3d12");
    }
}

check_model_boxes :: () {
    expect_box :: (name: string, box: BoundingBox, from: Vector3, to: Vector3) {
        close := distance(box.min, from) < 0.00001 && distance(box.max, to) < 0.00001;
        check(close, tprint("% reaches from % to %", name, box.min, box.max));
    }
    expect_box("the box of the arms", get_model_bounding_box(arms), .{0, 0, 0}, .{6, 4, 3});
    blue_arm := Model.{meshes = .{1, *arms.meshes[2]}};
    expect_box("the box of the blue arm", get_model_bounding_box(blue_arm), .{0, 0, 1}, .{1, 1, 3});
    placed := arms;
    placed.transform = matrix_multiply(matrix_rotate_z(PI / 4), matrix_translate(10, 0, -5));
    expect_box("the box of the turned arms", get_model_bounding_box(placed), .{10 - 4 * ROOT_HALF, 0, -5}, .{10 + 6 * ROOT_HALF, 10 * ROOT_HALF, -2});
    cabin := load(CABIN);
    expect_box("the box of the cabin", get_model_bounding_box(cabin), .{-1.5, -1, -1}, .{1.5, 1.5, 1});
    accept(#code unload_model(cabin));
    expect_box("the box of an unloaded model", get_model_bounding_box(cabin), .{}, .{});
    empty := Model.{transform = matrix_translate(1, 2, 3)};
    expect_box("the box of a model without meshes", get_model_bounding_box(empty), .{1, 2, 3}, .{1, 2, 3});

    corners := float32.[1, 1, 1, 3, 1, 1, 1, 3, 1];
    shared := Mesh.{vertex_count = 3, triangle_count = 1, vertices = corners};
    accept(#code upload_mesh(*shared, false));
    first, second := model_of(shared), model_of(shared);
    second.transform = matrix_translate(1, 2, 3);
    expect_box("the box of a shared mesh", get_model_bounding_box(second), .{2, 3, 4}, .{4, 5, 4});
    accept(#code unload_model(first));
    expect_box("the box of a model with an unloaded mesh", get_model_bounding_box(second), .{}, .{});
    expect_box("the box of the red arm and an unloaded mesh", get_model_bounding_box(.{meshes = Mesh.[arms.meshes[0], shared]}), .{}, .{});
    accept(#code unload_model(second));

    NOT_A_NUMBER :: FLOAT32_NAN;
    refuse("Call begin_mode_3d() before draw_bounding_box().", #code draw_bounding_box(.{}, HIDDEN));
    start_frame();
    begin_view();
    accept(#code draw_bounding_box(.{at(20.5, 90.5, 520), at(80.5, 30.5, 480)}, LIME));
    accept(#code draw_bounding_box(.{at(160.5, 30.5, 480), at(120.5, 50.5, 520)}, GOLD));
    refuse("The positions, sizes and angles of a 3D shape must be finite.", #code draw_bounding_box(.{at(20.5, 90.5, 520), .{NOT_A_NUMBER, 0, 0}}, HIDDEN));
    end_view();
    expect_outline(20, 30, 61, 61, LIME);
    expect_outline(120, 30, 41, 21, GOLD);
    show("bounding-boxes");
}

expect_outline :: (x: int, y: int, width: int, height: int, color: Color) {
    paint(*expected, x, y, width, height, color);
    paint(*expected, x + 1, y + 1, width - 2, height - 2, BACKGROUND);
}

PICTURE :: Color.[
    .{204, 51, 51, 255},   .{51, 204, 102, 255},  .{51, 102, 204, 255}, .{255, 204, 51, 255},
    .{255, 255, 255, 255}, .{102, 102, 102, 255}, .{51, 204, 204, 255}, .{204, 102, 255, 255}
];
PICTURE_WIDTH :: 4;

paint_picture :: (x: int, y: int, cell_width: int, cell_height: int, columns: [] int = .[0, 1, 2, 3], rows: [] int = .[0, 1]) {
    for row, row_index: rows for column, column_index: columns {
        paint(*expected, x + column_index * cell_width, y + row_index * cell_height, cell_width, cell_height, PICTURE[row * PICTURE_WIDTH + column]);
    }
}

Side :: struct {
    direction, right, up: Vector3;
    cell_height: int;
}

SIDES :: Side.[
    .{.{0, 0, 1},             .{1, 0, 0},      .{0, 1, 0}, 10},
    .{.{0, 0, -1},            .{-1, 0, 0},     .{0, 1, 0}, 10},
    .{.{1, 0, 0},             .{0, 0, -1},     .{0, 1, 0}, 10},
    .{.{-1, 0, 0},            .{0, 0, 1},      .{0, 1, 0}, 10},
    .{.{0.6, 0, 0.8},         .{0.8, 0, -0.6}, .{0, 1, 0}, 10},
    .{.{0, SIN_60, 0.5},      .{1, 0, 0},      .{0, 0.5, -SIN_60}, 5},
    .{.{0, -SIN_60, -0.5},    .{-1, 0, 0},     .{0, 0.5, -SIN_60}, 5}
];

check_billboards_from_all_sides :: (picture: Texture2D) {
    start_frame();
    for SIDES {
        camera := Camera3D.{position = it.direction * FAR_AWAY, fovy = HEIGHT, projection = .ORTHOGRAPHIC};
        x, y := 40 + 60 * it_index, 60;
        position := it.right * cast(float32) (x - WIDTH / 2) + it.up * cast(float32) (HEIGHT / 2 - y);
        accept(#code begin_mode_3d(camera));
        accept(#code draw_billboard(camera, picture, position, 20));
        accept(#code draw_billboard(camera, picture, .{1, 0, 2, 2}, position - it.up * 60, .{40, 20}));
        end_view();
        paint_picture(x - 20, y - it.cell_height, 10, it.cell_height);
        paint_picture(x - 20, y + 60 - it.cell_height, 20, it.cell_height, int.[1, 2]);
    }

    above := Camera3D.{position = .{0, FAR_AWAY, 0}, up = .{0, 0, -1}, fovy = HEIGHT, projection = .ORTHOGRAPHIC};
    accept(#code begin_mode_3d(above));
    accept(#code draw_billboard(above, picture, .{-100, 0, 0}, 40, HIDDEN));
    accept(#code draw_billboard(above, picture, .{0, 0, 4, 2}, .{100, 0, 50}, .{0, 0, -1}, .{40, 20}, .{20, 10}, 0));
    end_view();
    paint_picture(WIDTH / 2 + 80, HEIGHT / 2 + 40, 10, 10);
    show("billboards-from-all-sides");
}

check_billboard_parts :: (picture: Texture2D) {
    UP :: Vector3.{0, 1, 0};
    WHOLE :: Rectangle.{0, 0, 4, 2};
    camera := window_camera();
    start_frame();
    begin_view();
    accept(#code draw_billboard(camera, picture, WHOLE, middle(40, 40), .{-40, 20}));
    accept(#code draw_billboard(camera, picture, WHOLE, middle(100, 40), .{40, -20}));
    accept(#code draw_billboard(camera, picture, .{4, 0, -4, 2}, middle(160, 40), .{40, 20}));
    accept(#code draw_billboard(camera, picture, .{0, 0, -4, 2}, middle(220, 40), .{40, 20}));
    accept(#code draw_billboard(camera, picture, .{2, 1, 1, 1}, middle(280, 40), .{40, 20}));
    accept(#code draw_billboard(camera, picture, middle(340, 40), 20, TINT));
    accept(#code draw_billboard(camera, picture, WHOLE, middle(40, 120), UP, .{40, 20}, .{0, 0}, 0));
    accept(#code draw_billboard(camera, picture, WHOLE, middle(140, 120), UP, .{40, 20}, .{10, 10}, 90));
    accept(#code draw_billboard(camera, picture, WHOLE, middle(200, 120), .{0, 2, 0}, .{40, 20}, .{0, 10}, 0));
    accept(#code draw_billboard(camera, picture, WHOLE, middle(300, 120), .{0, 0, 0}, .{40, 20}, .{0, 0}, 0, HIDDEN));
    accept(#code draw_billboard(camera, picture, middle(300, 120), 0, HIDDEN));
    end_view();

    paint_picture(20, 30, 10, 10, int.[3, 2, 1, 0]);
    paint_picture(80, 30, 10, 10, rows = int.[1, 0]);
    paint_picture(140, 30, 10, 10, int.[3, 2, 1, 0]);
    paint_picture(200, 30, 10, 10, int.[3, 2, 1, 0]);
    paint(*expected, 260, 30, 40, 20, PICTURE[6]);
    TINTED :: Color.[.{80, 40, 10, 255}, .{20, 160, 20, 255}, .{20, 80, 40, 255}, .{100, 160, 10, 255},
                     .{100, 200, 50, 255}, .{40, 80, 20, 255}, .{20, 160, 40, 255}, .{80, 80, 50, 255}];
    for TINTED paint(*expected, 320 + 10 * (it_index % 4), 30 + 10 * (it_index / 4), 10, 10, it);
    paint_picture(40, 100, 10, 10);
    for PICTURE paint(*expected, 130 + 10 * (it_index / 4), 120 - 10 * (it_index % 4), 10, 10, it);
    paint_picture(200, 90, 10, 20);
    show("parts-of-a-picture");
}

check_hundred_parts :: () {
    PARTS :: 100;
    colors: [PARTS] Color;
    for * colors it.* = .{xx (2 * it_index), xx (255 - 2 * it_index), 128, 255};
    strip := new_picture(PARTS, colors);
    camera := window_camera();
    start_frame();
    begin_view();
    for row: 0..1 for colors {
        accept(#code draw_billboard(camera, strip, .{xx it_index, 0, 1, 1}, middle(xx (6 + 4 * it_index), xx (20 + 10 * row)), .{4, 8}));
        paint(*expected, 4 + 4 * it_index, 16 + 10 * row, 4, 8, it);
    }
    end_view();
    show("hundred-parts");
    accept(#code unload_texture(strip));
}

check_billboard_of_a_render_texture :: () {
    target := new_target(20, 20);
    start_frame();
    begin_target(target, PICTURE[0]);
    accept(#code draw_rectangle(0, 10, 20, 10, PICTURE[1]));
    accept(#code end_texture_mode());
    begin_view();
    accept(#code draw_billboard(window_camera(), target.texture, middle(40, 40), 40));
    end_view();
    paint(*expected, 20, 20, 40, 20, PICTURE[0]);
    paint(*expected, 20, 40, 40, 20, PICTURE[1]);
    show("billboard-of-a-render-texture");
    accept(#code unload_render_texture(target));
}

check_depth_of_billboards :: (picture: Texture2D) {
    camera := window_camera();
    start_frame();
    begin_view();
    accept(#code draw_billboard(camera, picture, at(60, 60, 300), 40));
    accept(#code draw_billboard(camera, picture, at(80, 60, 400), 40));
    draw_box(20, 40, 60, 40, 500, HIDDEN);
    end_view();
    #if VULKAN {
        half_clear := new_picture(2, Color.[ORANGE, .{255, 0, 255, 0}]);
        sheer := new_picture(1, Color.[.{255, 255, 255, 51}]);
        begin_view();
        accept(#code draw_billboard(camera, half_clear, at(200, 60, 300), 20));
        draw_box(180, 50, 40, 20, 500, HIDDEN);
        draw_box(280, 50, 40, 20, 500, LIME);
        accept(#code draw_billboard(camera, half_clear, at(300, 60, 300), 20));
        draw_box(380, 40, 40, 40, 500, BLACK);
        accept(#code draw_billboard(camera, sheer, at(400, 60, 300), 20));
        end_view();
    }
    paint_picture(40, 40, 20, 20);
    paint_picture(20, 40, 20, 20);
    #if VULKAN {
        paint(*expected, 180, 50, 20, 20, ORANGE);
        paint(*expected, 280, 50, 20, 20, ORANGE);
        paint(*expected, 300, 50, 20, 20, LIME);
        paint(*expected, 380, 40, 40, 40, BLACK);
        paint(*expected, 390, 50, 20, 20, .{51, 51, 51, 255});
    }
    show("depth-of-billboards");
    #if VULKAN {
        accept(#code unload_texture(half_clear));
        accept(#code unload_texture(sheer));
    }
}

check_refused_billboards :: (picture: Texture2D) {
    NOT_A_NUMBER :: FLOAT32_NAN;
    NO_PICTURE :: "Provide a live texture. This one is empty or already unloaded.";
    camera := window_camera();
    refuse("Call begin_mode_3d() before draw_billboard().", #code draw_billboard(camera, picture, middle(40, 40), 20));
    gone := new_picture(1, Color.[HIDDEN]);
    accept(#code unload_texture(gone));
    start_frame();
    begin_view();
    refuse(NO_PICTURE, #code draw_billboard(camera, gone, middle(40, 40), 20));
    refuse(NO_PICTURE, #code draw_billboard(camera, .{}, middle(40, 40), 20));
    refuse("The source, position, size and rotation of a billboard must be finite.", #code draw_billboard(camera, picture, middle(NOT_A_NUMBER, 40), 20));
    refuse("The source, position, size and rotation of a billboard must be finite.", #code draw_billboard(camera, picture, .{0, 0, NOT_A_NUMBER, 1}, middle(40, 40), .{20, 20}));
    refuse("Camera position and target must differ.", #code draw_billboard(.{fovy = 45}, picture, middle(40, 40), 20));
    #if !VULKAN {
        sheer := new_picture(1, Color.[.{255, 0, 255, 128}]);
        ok, error := draw_billboard(camera, sheer, middle(40, 40), 20);
        check(!ok && begins_with(error, "draw_billboard() with a transparent picture needs the Vulkan renderer."), error);
        ok, error = draw_billboard(camera, picture, middle(40, 40), 20, .{255, 255, 255, 128});
        check(!ok && begins_with(error, "draw_billboard() with a transparent color needs the Vulkan renderer."), error);
        accept(#code unload_texture(sheer));
    }
    end_view();
    show("refused-billboards");
}

check_refused_files :: () {
    refuse_file :: (name: string, reason: string) {
        model, error := load_model(name);
        check(error == reason, tprint("% gives the error '%'", name, error));
        check(last_printed_error == reason, tprint("% prints '%'", name, last_printed_error));
        check(!model.meshes.count && model.materials.count == 1 && is_material_valid(model.materials[0]), "a model after an error has one material");
        check(!is_model_valid(model), "a model after an error is not valid");
        accept(#code unload_model(model));
    }
    for string.["castle.vox", "castle.M3D"] refuse_file(it, tprint("Could not load %. mrknlib cannot read .vox and .m3d files yet.", it));
    for string.["castle.fbx", "castle", "folder.obj/castle"] {
        refuse_file(it, tprint("Could not load %. load_model() reads files that end with .gltf, .glb, .iqm or .obj.", it));
    }
    refuse_file("", "Provide the file name of a model to load_model().");
    model, error := load_model("missing.obj");
    check(contains(error, "missing.obj") && !model.meshes.count && model.materials.count == 1, error);
    accept(#code unload_model(model));
    list:, error = load_model_animations("missing.gltf");
    check(!list && contains(error, "missing.gltf"), error);
    list, error = load_model_animations("wave.M3D");
    check(!list && error == "Could not load wave.M3D. mrknlib cannot read .m3d files yet.", error);
    list, error = load_model_animations("");
    check(!list && error == "Provide a file name to load_model_animations().", error);
    check(last_printed_error == error, "a failed load_model_animations prints its error");
    list, error = load_model_animations("wave.obj");
    check(!list && error == "Could not load wave.obj. load_model_animations() reads files that end with .gltf, .glb or .iqm.", error);
}

check_twenty_rounds :: () {
    rounds :: () {
        auto_release_temp();
        for 1..20 for file: string.[CABIN, tprint("%/arms.obj", output), tprint("%/arms.GLB", output), tprint("%/arms.iqm", output)] {
            model := load(file);
            accept(#code begin_drawing());
            begin_view();
            accept(#code draw_model(model, middle(100, 100), 10));
            end_view();
            meshes := array_copy(model.meshes,, temp);
            pictures: [..] Texture2D;
            pictures.allocator = temp;
            for model.materials if it.maps[0].texture.id array_add(*pictures, it.maps[0].texture);
            accept(#code unload_model(model));
            accept(#code end_drawing());
            for meshes refuse("Provide an uploaded mesh to unload_mesh(). This one was never uploaded or is already unloaded.", #code unload_mesh(it));
            for pictures accept(#code unload_texture(it));
        }
    }
    rounds();
    allocations_before_this_call_will_not_be_considered_leaks();
    rounds();
    report := make_leak_report();
    defer deinit(*report);
    for report.sorted_summaries check(false, tprint("% arrays with % bytes were never released", it.count, it.bytes));
}

check_all :: (name: string) {
    round = name;
    arms = load(tprint("%/arms.obj", output));
    picture := new_picture(PICTURE_WIDTH, PICTURE);
    check_quarter_turns();
    check_files();
    check_animations_of_a_file();
    check_cabin();
    check_materials();
    check_refused_models();
    check_transparent_models();
    check_model_boxes();
    check_billboards_from_all_sides(picture);
    check_billboard_parts(picture);
    check_hundred_parts();
    check_billboard_of_a_render_texture();
    check_depth_of_billboards(picture);
    check_refused_billboards(picture);
    check_refused_files();
    accept(#code unload_model(arms));
    accept(#code unload_texture(picture));
    reset_temporary_storage();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: models_3d.exe OUTPUT_DIRECTORY");
    output = args[1];
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    set_trace_log_level(.ERROR);
    context.logger = keep_error;
    write_arms(output);
    early, error := load_model(CABIN);
    check(!early.meshes.count && error == "Call init_window() before load_model().", error);
    accept(#code unload_model(early));

    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("first");
    check_renderer(DRAWING_RENDERER, renderer_info());
    check_twenty_rounds();
    old := load(CABIN);
    close_window();
    check(!is_model_valid(old), "a model of the closed window is not valid");
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    check_all("reopened");
    close_window();
    array_free(expected.pixels);
    print("PASS models\n");
}

#import "String";
