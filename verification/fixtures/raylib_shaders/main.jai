#load "scenes.jai";
#import "Math";
#import "mrknlib";

FEW_PIXELS :: 16;
MANY_READS :: 1000;
MANY_STEPS :: 64;

check :: (ok: bool, reason: string) {
    if ok return;
    print("FAIL %\n", reason);
    close_window();
    exit(1);
}

draws_3d :: () -> bool {
    return renderer_info().backend == .VULKAN;
}

open_window :: (width: int, height: int, title: string) {
    ok, error := init_window(width, height, title);
    check(ok, error);
}

shader_of :: (vertex: string, fragment: string) -> Shader {
    shader, error := load_shader(vertex, fragment);
    check(!error, error);
    return shader;
}

place_of :: (shader: Shader, name: string) -> s32 {
    place, error := get_shader_location(shader, name);
    check(!error, error);
    return place;
}

set_floats :: (shader: Shader, name: string, values: [] float32) {
    TYPES :: ShaderUniformDataType.[.FLOAT, .VEC2, .VEC3, .VEC4];
    ok, error := set_shader_value(shader, place_of(shader, name), values.data, TYPES[values.count - 1]);
    check(ok, error);
}

set_triples :: (shader: Shader, name: string, values: [] s32) {
    ok, error := set_shader_value(shader, place_of(shader, name), values, .IVEC3);
    check(ok, error);
}

set_second_texture :: (shader: Shader, name: string, texture: Texture2D) {
    ok, error := set_shader_value_texture(shader, place_of(shader, name), texture);
    check(ok, error);
}

load_picture :: (name: string) -> Texture2D {
    texture, error := load_texture(tprint("%/%", resources, name));
    check(!error, error);
    return texture;
}

plain_texture :: (width: int, height: int, color: Color) -> Texture2D {
    texture, error := load_texture_from_image(gen_image_color(width, height, color));
    check(!error, error);
    return texture;
}

load_target :: (width: int, height: int) -> RenderTexture2D {
    target, error := load_render_texture(width, height);
    check(!error, error);
    return target;
}

stored_from_the_top :: (target: RenderTexture2D) -> Texture2D {
    return target.texture;
}

allowed_pixels :: (name: string) -> int {
    if name == "bloom" return MANY_READS;
    if name == "raymarching" && renderer_info().backend != .VULKAN return MANY_STEPS;
    return FEW_PIXELS;
}

save :: (name: string) {
    ours, error := load_image_from_screen();
    check(!error, error);
    defer unload_image(ours);
    theirs:, error = load_image(tprint("%/%.png", output, name));
    check(!error, error);
    defer unload_image(theirs);
    check(ours.width == theirs.width && ours.height == theirs.height, "the pictures have different sizes");
    different, largest := 0, 0;
    for 0..ours.width * ours.height - 1 {
        a, b := get_image_color(ours, it % ours.width, it / ours.width), get_image_color(theirs, it % ours.width, it / ours.width);
        difference := max(abs(cast(s64) a.r - b.r), abs(cast(s64) a.g - b.g), abs(cast(s64) a.b - b.b));
        if difference > 1 different += 1;
        largest = max(largest, difference);
    }
    print("%: % pixels differ by more than 1, the largest difference is %\n", name, different, largest);
    check(different <= allowed_pixels(name), "too many different pixels");
    reset_temporary_storage();
}

main :: () {
    run_scenes();
    print("PASS raylib's shaders\n");
}
