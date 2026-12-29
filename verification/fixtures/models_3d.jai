#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "mrknlib";
File :: #import "File";
Win :: #import "Windows";
#load "renderer_check.jai";
#load "pictures_3d.jai";
#load "arms.jai";

TITLE :: "mrknlib models";
WIDTH :: 512;
HEIGHT :: 384;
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
last_warning: string;
warnings: s64;

keep_warning :: (level: TraceLogLevel, message: string) {
    if level != .WARNING return;
    last_warning = copy_string(message,, temp);
    warnings += 1;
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

Arms_File :: struct {
    name: string;
    meshes := 3;
    scale: float32 = 10;
}

ARMS_FILES :: Arms_File.[.{name = "arms.obj"}, .{name = "arms.GLB"}, .{name = "arms.iqm"}, .{"arms.vox", 1, 40}, .{name = "arms.m3d"}];

check_files :: () {
    ROWS :: 3;
    models: [ARMS_FILES.count] Model;
    for ARMS_FILES models[it_index] = load(tprint("%/%", output, it.name));
    start_frame();
    begin_view();
    for file, i: ARMS_FILES {
        check(models[i].meshes.count == file.meshes && is_model_valid(models[i]), tprint("% has % meshes", file.name, models[i].meshes.count));
        x, y, scale := 40 + 240 * (i / ROWS), 70 + 100 * (i % ROWS), file.scale;
        accept(#code draw_model(models[i], middle(xx x, xx y), scale));
        accept(#code draw_model(models[i], middle(xx (x + 120), xx y), .{0, 1, 0}, 90, .{scale, scale, scale}));
        expect_arms(x, y, 10, UNTURNED);
        expect_arms(x + 120, y, 10, TURNED_Y);
    }
    end_view();
    show("kinds-of-files");
    for models accept(#code unload_model(it));

    wave, error := load_model_animations(tprint("%/arms.iqm", output));
    check(!error && wave.count == 1 && wave[0].name == "wave", error);
    accept(#code unload_model_animations(wave));
}

supply_once :: (path: string, user_data: *void) -> data: [] u8, ok: bool {
    supplied := cast(*[..] string) user_data;
    for supplied.* if it == path return .[], false;
    array_add(supplied, copy_string(path,, temp));
    content, ok := File.read_entire_file(path);
    return cast([] u8) content, ok;
}

load_with_files_supplied_once :: (name: string) -> Model {
    supplied: [..] string;
    supplied.allocator = temp;
    set_load_file_data_callback(supply_once, *supplied);
    defer set_load_file_data_callback(null);
    return load(tprint("%/%", output, name));
}

check_shared_pictures :: () {
    before := warnings;
    model := load_with_files_supplied_once("painted.m3d");
    check(warnings == before + 1 && contains(last_warning, "The picture \"broken.png\" is left out."), tprint("% warnings, the last is '%'", warnings - before, last_warning));

    start_frame();
    begin_view();
    accept(#code draw_model(model, middle(20, 60), 10));
    accept(#code set_model_mesh_material(*model, 0, 2));
    accept(#code unload_material(model.materials[1]));
    accept(#code draw_model(model, middle(120, 60), 10));
    end_view();
    for s64.[20, 120] expect_arms(it, 60, 10, UNTURNED, Color.[PAINT, PAINT, PAINT]);
    show("shared-pictures");
    for s64.[2, 3] accept(#code unload_material(model.materials[it]));
    accept(#code unload_model(model));
}

check_named_pictures :: () {
    before := warnings;
    model := load_with_files_supplied_once("pictured.m3d");
    missing := 0;
    for NAMED_PICTURES {
        texture := model.materials[it_index + 1].maps[MaterialMapIndex.DIFFUSE].texture;
        check((texture.id != 0) == (it.color.a != 0), tprint("the picture '%' gives the texture %. The last warning is '%'", it.name, texture.id, last_warning));
        if !texture.id {
            missing += 1;
            continue;
        }
        image, error := load_image_from_texture(texture);
        check(!error && get_image_color(image, 0, 0) == it.color, tprint("the picture '%' has the color %. %", it.name, get_image_color(image, 0, 0), error));
        unload_image(image);
    }
    check(warnings == before + missing && contains(last_warning, "outside the folder"), tprint("% warnings for % missing pictures, the last is '%'", warnings - before, missing, last_warning));
    for 1..model.materials.count - 1 accept(#code unload_material(model.materials[it]));
    accept(#code unload_model(model));
}

check_animations_of_files :: () {
    start_frame();
    begin_view();
    draw_turns("arms.GLB", 60);
    draw_turns("arms.m3d", 250);
    end_view();
    show("animations-of-files");
}

draw_turns :: (name: string, y: int) {
    file := tprint("%/%", output, name);
    model := load(file);
    turns, error := load_model_animations(file);
    check(!error && turns.count == 3 && turns[0].name == "x" && turns[2].keyframe_poses.count == 61, tprint("% has % animations. %", name, turns.count, error));
    if turns.count != 3 return;

    accept(#code draw_model(model, middle(20, xx y), 10));
    expect_arms(20, y, 10, UNTURNED);
    for turns {
        accept(#code update_model_animation(model, it, 60));
        accept(#code draw_model(model, middle(xx (100 + 100 * it_index), xx y), 10));
    }
    expect_arms(100, y, 10, TURNED_X);
    expect_arms(200, y, 10, TURNED_Y);
    expect_arms(300, y, 10, TURNED_Z);
    accept(#code update_model_animation(model, turns[0], 0));
    accept(#code draw_model(model, middle(20, xx (y + 100)), 10));
    expect_arms(20, y + 100, 10, UNTURNED);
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

check_material_files :: () {
    PAINTS :: "newmtl painted\nmap_Kd four by two.png\nnewmtl plain\nKd 1 0.8 0.2\nKs 0 1 0\nNs 5\nbump gone.png\n";
    accept(#code save_file_text(tprint("%/paints.mtl", output), PAINTS));
    accept(#code export_image(.{width = PICTURE_WIDTH, height = 2, data = .{PICTURE.count * size_of(Color), xx PICTURE.data}}, tprint("%/four by two.png", output)));
    square := Mesh.{vertex_count = 4, triangle_count = 2, vertices = .[0, 0, 0, 40, 0, 0, 40, 20, 0, 0, 20, 0], texcoords = .[0, 1, 1, 1, 1, 0, 0, 0], indices = .[0, 1, 2, 0, 2, 3]};
    accept(#code upload_mesh(*square, false));
    materials, error := load_materials(tprint("%/paints.mtl", output));
    check(!error && materials.count == 2, error);
    plain := materials[1].maps;
    check(plain[MaterialMapIndex.SPECULAR].color == .{0, 255, 0, 255} && plain[MaterialMapIndex.NORMAL].value == 5, "the material has the other values of the file");
    check(!plain[MaterialMapIndex.NORMAL].texture.id, "a missing picture leaves its map empty");
    start_frame();
    begin_view();
    for materials accept(#code draw_mesh(square, it, matrix_translate(xx (20 + 60 * it_index), -60, 0)));
    end_view();
    paint_picture(20, 40, 10, 10);
    paint(*expected, 80, 40, 40, 20, PICTURE[3]);
    show("materials-of-a-file");
    picture := materials[0].maps[MaterialMapIndex.DIFFUSE].texture;
    for materials accept(#code unload_material(it));
    check(!is_texture_valid(picture), "unload_material releases the picture of a loaded material");
    array_free(materials);
    accept(#code unload_mesh(square));

    refuse_file :: (name: string, text: string, reason: string) {
        file_name := tprint("%/%", output, name);
        if text accept(#code save_file_text(file_name, text));
        materials, error := load_materials(file_name);
        check(!materials.count && error == tprint("Could not load %. %", file_name, reason), tprint("% gives % materials and the error '%'", name, materials.count, error));
        check(last_warning == error, tprint("% warns with '%'", name, last_warning));
    }
    refuse_file("damaged.mtl", "newmtl painted\nmap_Kd four by two.png\nnewmtl plain\nKd 1 0.8 blue\n", "Line 4: \"blue\" is not a finite number.");
    refuse_file("nameless.mtl", "Kd 1 0 0\n", "It has no materials.");
    refuse_file("arms.obj", "", "load_materials() reads files that end with .mtl.");
    gone:, error = load_materials(tprint("%/gone.mtl", output));
    check(!gone && contains(error, "gone.mtl"), error);
}

FOLDED :: Mesh.{
    vertex_count = 5,
    triangle_count = 3,
    vertices = .[0, 0, 0, 40, 0, 0, 40, 20, 0, 0, 20, 0, 40, 40, 0],
    texcoords = .[0, 1, 1, 1, 1, 0, 0, 0, 1, 0],
    indices = .[0, 1, 2, 0, 2, 3, 3, 2, 4]
};

folded_source :: () -> string {
    keep :: (path: string, text: string, user_data: *void) -> bool {
        (cast(*string) user_data).* = copy_string(text);
        return true;
    }
    source: string;
    set_save_file_text_callback(keep, *source);
    defer set_save_file_text_callback(null);
    export_mesh_as_code(FOLDED, "folded.jai");
    return source;
}

check_exported_meshes :: (picture: Texture2D) {
    loaded_again :: (mesh: Mesh) -> Model {
        file_name := tprint("%/exported.obj", output);
        accept(#code export_mesh(mesh, file_name));
        return load(file_name);
    }
    draw :: (model: Model, picture: Texture2D, x: float32) {
        accept(#code set_material_texture(*model.materials[0], .DIFFUSE, picture));
        accept(#code draw_model(model, middle(x, 60), 1));
    }
    cube, error := gen_mesh_cube(40, 20, 2);
    check(!error, error);
    folded, compiled := FOLDED, FOLDED_MESH;
    accept(#code upload_mesh(*folded, false));
    accept(#code upload_mesh(*compiled, false));
    models := Model.[model_of(folded), loaded_again(folded), model_of(compiled), model_of(cube), loaded_again(cube)];

    start_frame();
    begin_view();
    for models draw(it, picture, xx (20 + 100 * it_index));
    end_view();
    for 0..2 {
        x := 20 + 100 * it;
        paint_picture(x, 40, 10, 10);
        for row: 20..39 for column: 2 * (39 - row) + 1..39 paint(*expected, x + column, row, 1, 1, PICTURE[column / 10]);
    }
    for 3..4 paint_picture(100 * it, 50, 10, 10, rows = .[1, 0]);
    show("exported-meshes");
    for models accept(#code unload_model(it));
    refuse("Could not export gone.obj. This mesh is already unloaded.", #code export_mesh(cube, "gone.obj"));
    refuse("Could not export gone.jai. This mesh is already unloaded.", #code export_mesh_as_code(cube, "gone.jai"));
}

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
    start_frame();
    begin_view();
    draw_box(20, 20, 60, 40, 600, BLACK);
    accept(#code draw_model(arms, middle(20, 60), 10, .{255, 255, 255, 51}));
    end_view();
    paint(*expected, 20, 20, 60, 40, BLACK);
    expect_arms(20, 60, 10, UNTURNED, Color.[.{41, 10, 10, 255}, .{10, 41, 20, 255}, HIDDEN]);
    paint(*expected, 20, 50, 10, 10, .{43, 28, 49, 255});
    show("transparent-model");
}

EDGES :: 41;
MARGIN :: 0.25;

expect_edges :: (x: int, y: int, color: Color) {
    LAST :: EDGES - 1;
    for int.[y, y + LAST] paint(*expected, x, it, EDGES, 1, color);
    for int.[x, x + LAST] paint(*expected, it, y, 1, EDGES, color);
    for 0..LAST paint(*expected, x + it, y + LAST - it, 1, 1, color);
}

sheet_model :: () -> Model {
    FIRST :: MARGIN;
    LAST :: EDGES - MARGIN;
    sheet := Mesh.{vertex_count = 4, triangle_count = 2, vertices = .[FIRST, FIRST, 0, LAST, FIRST, 0, LAST, LAST, 0, FIRST, LAST, 0],
                   texcoords = .[0.375, 0.25, 0.375, 0.25, 0.375, 0.25, 0.375, 0.25], indices = .[0, 1, 2, 0, 2, 3]};
    accept(#code upload_mesh(*sheet, false));
    return model_of(sheet);
}

check_edges_of_models :: (picture: Texture2D) {
    sheet, textured := sheet_model(), sheet_model();
    accept(#code set_material_texture(*textured.materials[0], .DIFFUSE, picture));
    cube, error := gen_mesh_cube(EDGES - 2 * MARGIN, EDGES - 2 * MARGIN, 20);
    check(!error, error);
    file_name := tprint("%/cube.obj", output);
    accept(#code export_mesh(cube, file_name));
    generated, loaded := model_of(cube), load(file_name);
    target := new_target(60, 60);

    start_frame();
    begin_view();
    accept(#code draw_model_wires(sheet, middle(20, 61), 1, GOLD));
    accept(#code draw_model_wires(sheet, middle(120, 61), .{0, 1, 0}, 180, .{1, 1, 1}, HIDDEN));
    accept(#code draw_model_wires(textured, middle(140, 61), .{0, 0, 1}, 0, .{1, 1, 1}, TINT));
    accept(#code draw_model(textured, middle(200, 61), 1));
    draw_box(260, 20, 21, 41, 400, BLACK);
    accept(#code draw_model_wires(sheet, at(260, 61, 500), 1, LIME));
    draw_box(281, 20, 20, 41, 600, BLACK);
    accept(#code draw_model_wires(generated, middle(340.5, 40.5), 1, ORANGE));
    accept(#code draw_model_wires(loaded, middle(400.5, 40.5), 1, SKYBLUE));
    accept(#code begin_scissor_mode(20, 100, 41, 10));
    accept(#code draw_model_wires(sheet, middle(20, 141), 1));
    accept(#code end_scissor_mode());
    end_view();
    begin_target(target, BLACK);
    begin_target_view(target);
    accept(#code draw_model_wires(sheet, middle(10, 51), 1, RED));
    end_view();
    accept(#code end_texture_mode());
    accept(#code draw_texture(target.texture, 100, 100));

    expect_edges(20, 20, GOLD);
    expect_edges(140, 20, .{20, 160, 20, 255});
    paint(*expected, 200, 20, EDGES, EDGES, PICTURE[1]);
    expect_edges(260, 20, LIME);
    paint(*expected, 260, 20, 21, 41, BLACK);
    paint(*expected, 281, 20, 20, 41, BLACK);
    for int.[20, 60] paint(*expected, 281, it, 20, 1, LIME);
    paint(*expected, 300, 20, 1, EDGES, LIME);
    for 21..EDGES - 1 paint(*expected, 260 + it, 60 - it, 1, 1, LIME);
    expect_edges(320, 20, ORANGE);
    expect_edges(380, 20, SKYBLUE);
    expect_edges(20, 100, WHITE);
    paint(*expected, 20, 110, EDGES, 31, BACKGROUND);
    paint(*expected, 100, 100, 60, 60, BLACK);
    expect_edges(110, 110, RED);
    show("edges-of-models");
    for Model.[sheet, textured, generated, loaded] accept(#code unload_model(it));
    accept(#code unload_render_texture(target));
}

check_refused_edges :: () {
    refuse("Call begin_mode_3d() before draw_model_wires().", #code draw_model_wires(arms, .{}, 1));
    unloaded := load(CABIN);
    accept(#code unload_model(unloaded));
    gone := new_picture(1, Color.[WHITE]);
    accept(#code unload_texture(gone));
    materials := Material.[plain(HIDDEN), plain(HIDDEN), plain(HIDDEN)];
    materials[2].maps[0].texture = gone;
    last_part_fails := Model.{meshes = arms.meshes, materials = materials, mesh_material = .[0, 1, 2]};
    start_frame();
    begin_view();
    refuse(UNLOADED, #code draw_model_wires(unloaded, middle(100, 60), 10));
    refuse(NOT_FINITE, #code draw_model_wires(arms, middle(FLOAT32_NAN, 60), 10));
    refuse("Provide a live texture. This one is already unloaded.", #code draw_model_wires(last_part_fails, middle(20, 60), 10));
    accept(#code draw_model(arms, middle(20, 60), 10));
    end_view();
    expect_arms(20, 60, 10, UNTURNED);
    show("refused-edges");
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

check_billboards_around_a_reading :: (picture: Texture2D) {
    target := new_target(20, 20);
    one :: (picture: Texture2D, camera: Camera3D, column: int, position: Vector3) {
        accept(#code begin_mode_3d(camera));
        accept(#code draw_billboard(camera, picture, .{xx column, 0, 1, 1}, position, .{20, 20}));
        end_view();
    }
    start_frame();
    begin_view();
    accept(#code draw_model(arms, middle(200, 60), 10));
    end_view();
    one(picture, window_camera(), 0, middle(40, 40));
    begin_target(target, HIDDEN);
    one(picture, pixel_camera(20, 20), 1, middle(10, 10));
    accept(#code end_texture_mode());
    one(picture, window_camera(), 2, middle(80, 40));
    image, error := load_image_from_texture(target.texture);
    check(!error, error);
    shown := get_image_color(image, 10, 10);
    check(shown == PICTURE[1], tprint("the billboard in the render texture is %", shown));
    unload_image(image);
    one(picture, window_camera(), 3, middle(120, 40));
    expect_arms(200, 60, 10, UNTURNED);
    for int.[0, 2, 3] paint(*expected, 30 + 40 * it_index, 30, 20, 20, PICTURE[it]);
    show("billboards-around-a-reading");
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
    paint_picture(40, 40, 20, 20);
    paint_picture(20, 40, 20, 20);
    paint(*expected, 180, 50, 20, 20, ORANGE);
    paint(*expected, 280, 50, 20, 20, ORANGE);
    paint(*expected, 300, 50, 20, 20, LIME);
    paint(*expected, 380, 40, 40, 40, BLACK);
    paint(*expected, 390, 50, 20, 20, .{51, 51, 51, 255});
    show("depth-of-billboards");
    accept(#code unload_texture(half_clear));
    accept(#code unload_texture(sheer));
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
    refuse("The source, position, size and rotation of a billboard must be finite.", #code draw_billboard(camera, picture, .{3.0e38, 0, 3.0e38, 1}, middle(40, 40), .{20, 20}));
    refuse("Camera position and target must differ.", #code draw_billboard(.{fovy = 45}, picture, middle(40, 40), 20));
    end_view();
    show("refused-billboards");
}

check_refused_files :: () {
    refuse_file :: (name: string, reason: string) {
        model, error := load_model(name);
        check(error == reason, tprint("% gives the error '%'", name, error));
        check(last_warning == reason, tprint("% warns with '%'", name, last_warning));
        check(!model.meshes.count && model.materials.count == 1 && is_material_valid(model.materials[0]), "a model after an error has one material");
        check(!is_model_valid(model), "a model after an error is not valid");
        accept(#code unload_model(model));
    }
    for string.["castle.fbx", "castle", "folder.obj/castle"] {
        refuse_file(it, tprint("Could not load %. load_model() reads files that end with .gltf, .glb, .iqm, .obj, .vox or .m3d.", it));
    }
    refuse_file("", "Provide the file name of a model to load_model().");
    for string.["missing.obj", "missing.vox", "missing.M3D"] {
        model, error := load_model(it);
        check(contains(error, it) && !model.meshes.count && model.materials.count == 1, error);
        accept(#code unload_model(model));
    }
    for string.["missing.gltf", "missing.M3D"] {
        list, error := load_model_animations(it);
        check(!list && contains(error, it), error);
    }
    list, error := load_model_animations("");
    check(!list && error == "Provide a file name to load_model_animations().", error);
    check(last_warning == error, "a failed load_model_animations warns with its error");
    list, error = load_model_animations("wave.obj");
    check(!list && error == "Could not load wave.obj. load_model_animations() reads files that end with .gltf, .glb, .iqm or .m3d.", error);
}

check_twenty_rounds :: () {
    rounds :: () {
        auto_release_temp();
        for 1..20 for number: 0..ARMS_FILES.count {
            model := load(ifx number == ARMS_FILES.count then CABIN else tprint("%/%", output, ARMS_FILES[number].name));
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
        for 1..20 {
            materials, error := load_materials(tprint("%/paints.mtl", output));
            check(!error, error);
            for materials accept(#code unload_material(it));
            array_free(materials);
            load_materials(tprint("%/damaged.mtl", output));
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
    check_shared_pictures();
    check_named_pictures();
    check_animations_of_files();
    check_cabin();
    check_materials();
    check_material_files();
    check_exported_meshes(picture);
    check_refused_models();
    check_transparent_models();
    check_edges_of_models(picture);
    check_refused_edges();
    check_model_boxes();
    check_billboards_from_all_sides(picture);
    check_billboard_parts(picture);
    check_hundred_parts();
    check_billboard_of_a_render_texture();
    check_billboards_around_a_reading(picture);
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
    set_trace_log_callback(keep_warning);
    write_arms(output);
    early, error := load_model(CABIN);
    check(!early.meshes.count && error == "Call init_window() before load_model().", error);
    accept(#code unload_model(early));
    none:, error = load_materials(tprint("%/arms.mtl", output));
    check(!none && error == "Call init_window() before load_materials().", error);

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
#insert #run folded_source();
