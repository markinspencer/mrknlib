#import "mrknlib";

motion: [] ModelAnimation;

accept :: (call: Code) #expand {
    ok, error := #insert call;
    require(ok && !error, error);
}

checks :: (tint: Color, side: s32 = 16, cell: s32 = 4) -> Texture2D {
    image, error := gen_image_checked(side, side, cell, cell, tint, INK);
    require(!error, error);
    defer unload_image(image);
    result:, error = load_texture_from_image(image);
    require(!error, error);
    return result;
}

box :: (side: float32) -> Model {
    mesh, error := gen_mesh_cube(side, side, side);
    require(!error && mesh.triangle_count == 12, "make cube");
    model:, error = load_model_from_mesh(mesh);
    require(!error, error);
    return model;
}

prepare_models :: () {
    error: string;
    target, error = load_render_texture(WIDTH, HEIGHT);
    require(!error, error);
    cube = box(2);
    instances = load_material_default();
    instances.shader, error = load_shader_from_memory(INSTANCE_VERTEX, INSTANCE_FRAGMENT);
    require(!error, error);
    lamp = box(14);
    lamp.transform = matrix_rotate_x(TILT);
    lamp.materials[0].shader, error = load_shader_from_memory(LIT_VERTEX, LIT_FRAGMENT);
    require(!error, error);
    motion, error = load_model_animations(MOTION);
    require(!error && motion.count > 0, error);
    for * actors {
        it.*, error = load_model(ACTOR);
        require(!error, error);
        it.transform = matrix_rotate_x(-90 * DEG2RAD);
    }
}

release_models :: () {
    for textures accept(#code unload_texture(it));
    accept(#code unload_texture(sheet));
    accept(#code unload_render_texture(target));
    accept(#code unload_material(instances));
    accept(#code unload_shader(lamp.materials[0].shader));
    accept(#code unload_model(cube));
    accept(#code unload_model(lamp));
    for actors accept(#code unload_model(it));
    unload_model_animations(motion);
}

open_window :: () {
    accept(#code clear_window_state(.VSYNC_HINT));
    accept(#code init_window(WIDTH, HEIGHT, TITLE));
    require(!is_window_state(.VSYNC_HINT), "vertical sync");
}

check_window :: () {
    require(!is_window_state(.VSYNC_HINT) && !window_should_close() && get_render_width() == WIDTH && get_render_height() == HEIGHT, "window changed");
}

#if PICTURES {
    picture :: (path: string) {
        accept(#code end_drawing());
        image, error := load_image_from_screen();
        require(!error, error);
        defer unload_image(image);
        require(File.write_entire_file(path, image.data.data, image.data.count), path);
    }
}
