#import "Basic";
mrknlib :: #import "mrknlib";

upload_textures :: () -> string {
    ok, error := mrknlib.open_window("mrknlib textures", 400, 240);
    if !ok return error;
    defer mrknlib.close_window();

    pixels := u8.[255, 0, 0, 255, 0, 0, 255, 128];
    texture: mrknlib.Texture;
    texture, error = mrknlib.create_texture(2, 1, pixels);
    if error return error;
    if !mrknlib.release_texture(texture) return "Could not release the RGBA texture.";
    print("Released %x% RGBA texture.\n", texture.width, texture.height);

    texture, error = mrknlib.load_texture("verification/fixtures/texture.bmp");
    if error return error;
    if !mrknlib.release_texture(texture) return "Could not release the BMP texture.";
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
