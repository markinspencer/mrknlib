#import "Basic";
mrknlib :: #import "mrknlib";

upload_textures :: () -> string {
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, "mrknlib textures");
    if !ok return error;
    defer mrknlib.close_window();

    pixels := u8.[255, 0, 0, 255, 0, 0, 255, 128];
    texture: mrknlib.Texture2D;
    texture, error = mrknlib.load_texture_from_image(.{data = pixels, width = 2, height = 1});
    if error return error;
    mrknlib.unload_texture(texture);
    if mrknlib.is_texture_valid(texture) return "Could not release the RGBA texture.";
    print("Released %x% RGBA texture.\n", texture.width, texture.height);

    texture, error = mrknlib.load_texture("verification/fixtures/texture.bmp");
    if error return error;
    mrknlib.unload_texture(texture);
    if mrknlib.is_texture_valid(texture) return "Could not release the BMP texture.";
    print("Released %x% BMP texture.\n", texture.width, texture.height);
    return "";
}

main :: () {
    error := upload_textures();
    if error {
        print("%\n", error);
        exit(1);
    }
}
