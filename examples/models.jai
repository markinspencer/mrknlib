#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";

SCREEN_WIDTH :: 960;
SCREEN_HEIGHT :: 600;
MODEL_SIZE :: 4.5;
CAMERA_DISTANCE :: 8;
SIGN_PLACE :: Vector3.{3, 1, 0};
SIGN_HEIGHT :: 1.2;

Exhibit :: struct {
    model: Model;
    box: BoundingBox;
    turn: float32;
    with_box := true;
    message: string;
}

Look :: struct {
    around: float32 = 0.5;
    height: float32 = 3;
}

paint_cabin_walls :: () -> Texture2D, string {
    red :: Color.{245, 101, 78, 255};
    oak :: Color.{185, 104, 77, 255};
    tan :: Color.{255, 219, 160, 255};
    ink :: Color.{70, 46, 60, 255};
    sea :: Color.{24, 139, 143, 255};
    sun :: Color.{255, 232, 86, 255};
    pixels := Color.[
        red, red, red, red, red, red, red, red, red, red, red, red, red, red, red, red,
        oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak, oak,
        tan, tan, ink, ink, ink, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, ink, sun, sun, ink, sun, sun, ink, tan,
        tan, tan, ink, sea, sun, ink, tan, tan, ink, ink, ink, ink, ink, ink, ink, tan,
        tan, tan, ink, sea, sea, ink, tan, tan, tan, tan, tan, tan, tan, tan, tan, tan,
        ink, ink, ink, sea, sea, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink, ink
    ];
    texture, error := load_texture_from_image(.{data = .{size_of(type_of(pixels)), xx pixels.data}, width = 16, height = 8});
    return texture, error;
}

paint_sign :: () -> Texture2D, string {
    image, error := gen_image_color(48, 32, BEIGE);
    if error return .{}, error;
    defer unload_image(image);
    image_draw_rectangle_lines(*image, .{0, 0, 48, 32}, 3, BROWN);
    image_draw_rectangle(*image, 18, 13, 20, 6, MAROON);
    image_draw_triangle(*image, .{8, 16}, .{20, 25}, .{20, 7}, MAROON);
    texture:, error = load_texture_from_image(image);
    return texture, error;
}

unload_with_pictures :: (model: Model) {
    for material: model.materials for material.maps if it.texture.id unload_texture(it.texture);
    unload_model(model);
}

show_message :: (exhibit: *Exhibit, message: string) {
    free(exhibit.message);
    exhibit.message = copy_string(message);
}

show_file :: (exhibit: *Exhibit, path: string) {
    model, error := load_model(path);
    if error {
        unload_model(model);
        show_message(exhibit, error);
        return;
    }
    unload_with_pictures(exhibit.model);
    exhibit.model = model;
    exhibit.box = get_model_bounding_box(model);
    exhibit.turn = 0;
    show_message(exhibit, path_filename(path));
}

turn_model :: (exhibit: *Exhibit) {
    from, to := exhibit.box.min, exhibit.box.max;
    middle := (from + to) * 0.5;
    scale := MODEL_SIZE / max(distance(from, to), 0.001);
    on_the_floor := matrix_translate(-middle.x, -from.y, -middle.z);
    turned := matrix_multiply(matrix_scale(scale, scale, scale), matrix_rotate_y(exhibit.turn));
    exhibit.model.transform = matrix_multiply(on_the_floor, turned);
}

update :: (exhibit: *Exhibit, look: *Look) {
    if is_file_dropped() {
        files := load_dropped_files();
        if files show_file(exhibit, files[0]);
        unload_dropped_files(files);
    }
    if is_key_pressed(.B) exhibit.with_box = !exhibit.with_box;
    if is_key_down(.LEFT)  exhibit.turn -= 2 * get_frame_time();
    if is_key_down(.RIGHT) exhibit.turn += 2 * get_frame_time();
    turn_model(exhibit);

    if is_mouse_button_down(.LEFT) {
        look.around -= get_mouse_delta().x * 0.01;
        look.height = clamp(look.height + get_mouse_delta().y * 0.02, 0.5, 7);
    }
}

draw_scene :: (exhibit: *Exhibit, look: Look, sign: Texture2D) {
    camera := Camera3D.{
        position = .{sin(look.around) * CAMERA_DISTANCE, look.height, cos(look.around) * CAMERA_DISTANCE},
        target = .{0.5, 1, 0}
    };
    begin_mode_3d(camera);
    defer end_mode_3d();
    draw_grid(12, 1);
    drawn, error := draw_model(exhibit.model, .{0, 0, 0}, 1);
    if !drawn && error != exhibit.message show_message(exhibit, error);
    if exhibit.with_box draw_bounding_box(get_model_bounding_box(exhibit.model), LIME);
    draw_billboard(camera, sign, SIGN_PLACE, SIGN_HEIGHT);
}

run :: () -> error: string {
    walls, error := paint_cabin_walls();
    if error return error;
    sign:, error = paint_sign();
    if error return error;
    defer unload_texture(sign);

    exhibit: Exhibit;
    show_file(*exhibit, "assets/models/cabin.obj");
    defer {
        unload_with_pictures(exhibit.model);
        free(exhibit.message);
    }
    if exhibit.model.materials set_material_texture(*exhibit.model.materials[0], .DIFFUSE, walls);

    look: Look;
    while !window_should_close() {
        reset_temporary_storage();
        update(*exhibit, *look);
        begin_drawing();
        clear_background(DARKBLUE);
        draw_scene(*exhibit, look, sign);
        draw_text("Drop an .obj, .gltf, .glb, .iqm, .vox or .m3d file here", 16, 16, 30, WHITE);
        draw_text("Drag to look around. Left and right turn the model. B shows its box.", 16, 52, 20, SKYBLUE);
        size := ifx measure_text(exhibit.message, 20) < SCREEN_WIDTH - 32 then 20 else 10;
        draw_text(exhibit.message, 16, SCREEN_HEIGHT - 32, size, GOLD);
        end_drawing();
    }
    return "";
}

main :: () {
    opened, error := init_window(SCREEN_WIDTH, SCREEN_HEIGHT, "Models");
    if opened {
        defer close_window();
        set_target_fps(60);
        error = run();
    }
    if error {
        print("%\n", error);
        exit(1);
    }
}
