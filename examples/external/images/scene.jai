m :: #import "mrknlib";

IMAGE_WINDOW_WIDTH :: 400;
IMAGE_WINDOW_HEIGHT :: 240;
IMAGE_BACKGROUND_LEFT :: m.Color.{18, 36, 54, 255};
IMAGE_BACKGROUND_RIGHT :: m.Color.{222, 210, 198, 255};

Image_Scene :: struct {
    alpha, patches: m.Texture;
}

load_image_scene :: (alpha_override: string = "", patches_override: string = "") -> Image_Scene, string {
    alpha_path, error := m.package_asset_path("alpha.png", alpha_override);
    if error return .{}, error;
    patches_path, path_error := m.package_asset_path("patches.jpg", patches_override);
    if path_error return .{}, path_error;

    alpha, alpha_error := m.load_texture(alpha_path);
    if alpha_error return .{}, alpha_error;
    patches, patches_error := m.load_texture(patches_path);
    if patches_error {
        m.release_texture(alpha);
        return .{}, patches_error;
    }
    return .{alpha, patches}, "";
}

draw_image_scene :: (scene: Image_Scene) -> string {
    m.draw_rectangle(200, 0, 200, IMAGE_WINDOW_HEIGHT, IMAGE_BACKGROUND_RIGHT);
    for x: float32.[28, 228] {
        ok, error := m.draw_sprite(scene.alpha, .{x, 20}, scale = .{48, 48});
        if !ok return error;
        ok, error = m.draw_sprite(scene.patches, .{x, 128}, scale = .{3, 3});
        if !ok return error;
    }
    return "";
}

release_image_scene :: (scene: Image_Scene) -> bool {
    alpha_released := m.release_texture(scene.alpha);
    patches_released := m.release_texture(scene.patches);
    return alpha_released && patches_released;
}
