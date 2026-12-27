#import "Basic"()(MEMORY_DEBUGGER = true);
#import "Math";
#import "String";
#import "mrknlib";
#load "image_samples/checks.jai";
File :: #import "File";
Environment :: #import "Windows";

FONT_FILE :: "assets/fonts/6x13.bdf";
OUTLINE_FILE :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
PICTURE_FILE :: "assets/images/alpha.png";
MODEL_FILE :: "assets/models/cabin.obj";
PICTURE_RGBA :: u8.[241, 25, 52, 255, 31, 223, 104, 0, 60, 171, 231, 85, 21, 72, 249, 170, 227, 179, 43, 255, 180, 57, 126, 85];
FOUR_SAMPLES :: "RIFF\x2c\0\0\0WAVEfmt \x10\0\0\0\x01\0\x01\0\x40\x1f\0\0\x80\x3e\0\0\x02\0\x10\0data\x08\0\0\0\0\x80\xff\xff\0\0\xff\x7f";
RED_STAGE :: "#version 330\nout vec4 finalColor;\nvoid main() { finalColor = vec4(1.0, 0.0, 0.0, 1.0); }\n";

CORNERS :: float32.[0, 0, 0, 2, 0, 0, 0, 3, 0];

OBJ_TEXT :: #string END
mtllib red paint.mtl # hull
mtllib green.mtl blue.mtl
v 0 0 0
v 2 0 0
v 0 3 0
usemtl Red
f 1 2 3
usemtl Blue
f 3 2 1
END

GLTF_TEXT :: #string END
{"asset": {"version": "2.0"},
"buffers": [{"uri": "corners.bin", "byteLength": 36}], "bufferViews": [{"buffer": 0, "byteLength": 36}],
"accessors": [{"bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3"}],
"images": [{"uri": "paint/alpha.png"}], "textures": [{"source": 0}],
"materials": [{"pbrMetallicRoughness": {"baseColorTexture": {"index": 0}}}],
"meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "material": 0}]}], "nodes": [{"mesh": 0}]}
END

PICTURES :: string.["png gray 1 bit", "png palette 8 bit with alpha", "png rgba 16 bit", "bmp 24 bit os2", "bmp 16 bit 565",
    "bmp palette 4 bit", "bmp 32 bit with masks", "jpeg gray", "qoi rgba", "pnm color text", "gif kept frames", "tga gray alpha",
    "tga rgb with runs", "psd rgb", "hdr small", "pic rgba in packets", "dds rgb", "dds bgra"];

Pack :: struct {
    names: [..] string;
    contents: [..] string;
}

pack: Pack;
failures: s64;

expect :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    failures += 1;
    print("FAIL %\n", tprint(format, ..args));
}

put :: (name: string, content: string) {
    array_add(*pack.names, copy_string(name));
    array_add(*pack.contents, copy_string(content));
}

put_file :: (name: string, path: string) {
    content, ok := File.read_entire_file(path);
    require(ok, "the fixture could not read %", path);
    put(name, content);
}

find :: (name: string) -> content: string, found: bool {
    for pack.names if it == name return copy_string(pack.contents[it_index]), true;
    return "", false;
}

supply_data :: (file_name: string, user_data: *void) -> data: [] u8, ok: bool {
    content, found := find(file_name);
    return cast([] u8) content, found;
}

supply_text :: (file_name: string, user_data: *void) -> text: string, ok: bool {
    content, found := find(file_name);
    return content, found;
}

use_pack :: (used: bool) {
    set_load_file_data_callback(ifx used then supply_data else null);
    set_load_file_text_callback(ifx used then supply_text else null);
}

sample_named :: (name: string) -> Image_Sample {
    for IMAGE_SAMPLES if it.name == name return it;
    require(false, "there is no sample named %", name);
    return .{};
}

rgba_of :: (sample: Image_Sample) -> [] u8 {
    pixels := from_hex(sample.pixels,, temp);
    colors := NewArray(cast(s64) sample.width * sample.height, Color,, temp);
    for * color: colors {
        if sample.format == {
            case .UNCOMPRESSED_GRAYSCALE;
                gray := pixels[it_index];
                color.* = .{gray, gray, gray, 255};
            case .UNCOMPRESSED_GRAY_ALPHA;
                gray := pixels[it_index * 2];
                color.* = .{gray, gray, gray, pixels[it_index * 2 + 1]};
            case .UNCOMPRESSED_R8G8B8;
                color.* = .{pixels[it_index * 3], pixels[it_index * 3 + 1], pixels[it_index * 3 + 2], 255};
            case .UNCOMPRESSED_R32G32B32;
                light := cast(*float32) pixels.data + it_index * 3;
                byte :: (value: float32) -> u8 { return cast(u8) (clamp(value, 0, 1) * 255 + 0.5); }
                color.* = .{byte(light[0]), byte(light[1]), byte(light[2]), 255};
            case;
                color.* = (cast(*Color) pixels.data)[it_index];
        }
    }
    return .{colors.count * size_of(Color), cast(*u8) colors.data};
}

expect_texture :: (name: string, width: s32, height: s32, levels: s32, expected: [] u8, tolerance: s64) {
    before := live_allocations;
    texture, error := load_texture(name);
    expect(!error && texture.width == width && texture.height == height && texture.mipmaps == levels,
        "load_texture(\"%\") gives % and \"%\"", name, texture, error);
    if error return;
    image, unreadable := load_image_from_texture(texture);
    require(!unreadable, unreadable);
    expect(largest_difference(image.data, expected) <= tolerance, "\"%\" shows % instead of %", name, image.data, expected);
    unload_image(image);
    unload_texture(texture);
    expect(live_allocations == before, "\"%\" leaves % allocations", name, live_allocations - before);
}

check_pictures :: () {
    for PICTURES {
        sample := sample_named(it);
        path := tprint("pack:/%.%", it, sample.file_type);
        put(path, cast(string) from_hex(sample.bytes,, temp));
        rounding := ifx sample.format == .UNCOMPRESSED_R32G32B32 then 1 else 0;
        expect_texture(path, sample.width, sample.height, sample.levels, rgba_of(sample), sample.tolerance + rounding);
    }
    print("% kinds of pictures\n", PICTURES.count);
}

expect_font :: (name: string, font_size: s64, base_size: s32, text: string, width: float32) {
    before := live_allocations;
    font, error := load_font(name, font_size);
    expect(!error && font.base_size == base_size, "load_font(\"%\") gives % and \"%\"", name, font, error);
    if error return;
    measured := measure_text(font, text, xx base_size, 0).x;
    expect(abs(measured - width) < 0.001, "\"%\" is % wide in \"%\" instead of %", text, measured, name, width);
    unload_font(font);
    expect(live_allocations == before, "\"%\" leaves % allocations", name, live_allocations - before);
}

check_fonts :: () {
    FONT_HEIGHT :: 13;
    FONT_ADVANCE :: 6;
    put_file("pack:/letters", FONT_FILE);
    put_file("pack:/outlines", OUTLINE_FILE);
    expect_font("pack:/letters", 40, FONT_HEIGHT, "four", 4 * FONT_ADVANCE);
    use_pack(false);
    outlines, error := load_font(OUTLINE_FILE, 18);
    use_pack(true);
    require(!error, error);
    expect_font("pack:/outlines", 18, 18, "four", measure_text(outlines, "four", 18, 0).x);
    unload_font(outlines);
}

check_sounds :: () {
    put("pack:/click.wav", FOUR_SAMPLES);
    before := live_allocations;
    sound, error := load_sound("pack:/click.wav");
    expect(!error && sound.frame_count == 4 && sound.stream.channels == 1 && sound.stream.sample_rate == 8000,
        "load_sound() gives % and \"%\"", sound, error);
    unload_sound(sound);
    expect(live_allocations == before, "a sound leaves % allocations", live_allocations - before);
}

check_shaders :: () {
    put("pack:/red.fs", RED_STAGE);
    shader, error := load_shader("", "pack:/red.fs");
    if renderer_info().backend != .VULKAN return;
    expect(!error && is_shader_valid(shader), "load_shader() gives \"%\"", error);
    unload_shader(shader);
}

expect_material :: (label: string, material: Material, red: u8, green: u8, blue: u8, has_picture: bool) {
    map := material.maps[MaterialMapIndex.DIFFUSE];
    expect(map.color.r == red && map.color.g == green && map.color.b == blue, "% has the color %", label, map.color);
    expect((map.texture.id != 0) == has_picture, "% has the texture %", label, map.texture);
    if !map.texture.id return;
    image, unreadable := load_image_from_texture(map.texture);
    require(!unreadable, unreadable);
    expect(largest_difference(image.data, PICTURE_RGBA) == 0, "% shows %", label, image.data);
    unload_image(image);
}

expect_corners :: (label: string, model: Model, meshes: s64) {
    expect(model.meshes.count == meshes, "% has % meshes", label, model.meshes.count);
    size := get_model_bounding_box(model);
    expect(size.max.x == 2 && size.max.y == 3 && size.max.z == 0, "% fills %", label, size);
}

heap_blocks :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

release :: (model: Model) {
    for material: model.materials for material.maps if it.texture.id unload_texture(it.texture);
    unload_model(model);
}

check_models :: () {
    put("pack:/ship/ship.obj", OBJ_TEXT);
    put("pack:/ship/red paint.mtl", "newmtl Red\nKd 1 0 0\nmap_Kd alpha.png # chips\n");
    put("pack:/ship/green.mtl", "newmtl Green\nKd 0 1 0\n");
    put("pack:/ship/blue.mtl", "newmtl Blue\nKd 0 0 1\nmap_Kd alpha.png\n");
    put("pack:/ship/ship.gltf", GLTF_TEXT);
    put("pack:/ship/corners.bin", string.{36, cast(*u8) CORNERS.data});
    put_file("pack:/ship/alpha.png", PICTURE_FILE);
    put_file("pack:/ship/paint/alpha.png", PICTURE_FILE);

    check_packed_models();
    before := heap_blocks();
    check_packed_models();
    expect(heap_blocks() == before, "the models leave % blocks", heap_blocks() - before);
}

check_packed_models :: () {
    model, error := load_model("pack:/ship/ship.obj");
    expect(!error, "load_model() gives \"%\"", error);
    expect_corners("the OBJ model", model, 2);
    expect(model.materials.count == 3, "the OBJ model has % materials", model.materials.count);
    if model.materials.count == 3 {
        expect_material("Red", model.materials[0], 255, 255, 255, has_picture = true);
        expect_material("Green", model.materials[1], 0, 255, 0, has_picture = false);
        expect_material("Blue", model.materials[2], 255, 255, 255, has_picture = true);
    }
    release(model);

    materials, materials_error := load_materials("pack:/ship/red paint.mtl");
    expect(!materials_error && materials.count == 1, "load_materials() gives % and \"%\"", materials.count, materials_error);
    if materials.count == 1 {
        expect_material("Red alone", materials[0], 255, 255, 255, has_picture = true);
        for materials[0].maps if it.texture.id unload_texture(it.texture);
        unload_material(materials[0]);
    }
    array_free(materials);

    model, error = load_model("pack:/ship/ship.gltf");
    expect(!error, "load_model() gives \"%\"", error);
    expect_corners("the glTF model", model, 1);
    if model.materials.count == 2 expect_material("the glTF material", model.materials[1], 255, 255, 255, has_picture = true);
    expect(model.materials.count == 2, "the glTF model has % materials", model.materials.count);
    release(model);
}

expect_model_refused :: (name: string, reason: string) {
    model, error := load_model(name);
    expect_named("load_model()", name, error, reason);
    expect(model.meshes.count == 0, "a refused model has % meshes", model.meshes.count);
}

expect_named :: (loader: string, name: string, error: string, reason: string) {
    expect(contains(error, name) && contains(error, reason), "% gives \"%\" without \"%\" or \"%\"", loader, error, name, reason);
}

check_refusals :: (reason: string, picture: string, letters: string) {
    before := live_allocations;
    texture, texture_error := load_texture(picture);
    expect_named("load_texture()", picture, texture_error, reason);
    expect(texture.id == 0 && texture.width == 0, "a refused texture is %", texture);
    font, font_error := load_font(letters);
    expect_named("load_font()", letters, font_error, reason);
    expect(font.id == get_font_default().id, "a refused font is %", font);
    sound, sound_error := load_sound(letters);
    expect_named("load_sound()", letters, sound_error, reason);
    expect(!is_sound_valid(sound), "a refused sound is %", sound);
    expect(live_allocations == before, "refused files leave % allocations", live_allocations - before);
}

check_damage :: () {
    put("pack:/noise", "These bytes are neither a picture nor letters nor a sound.");
    check_refusals("Could not load", "pack:/noise", "pack:/noise");
}

main :: () {
    Environment.SetEnvironmentVariableA("SDL_AUDIO_DRIVER", "dummy");
    Environment.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0");
    set_config_flags(.WINDOW_HIDDEN);
    opened, error := init_window(64, 48, "mrknlib loaders");
    require(opened, error);
    opened, error = init_audio_device();
    require(opened, error);

    original := context.allocator;
    context.allocator = .{count_allocations, *original};
    use_pack(true);
    check_pictures();
    check_fonts();
    check_sounds();
    check_shaders();
    check_models();
    check_damage();
    check_refusals("declined", PICTURE_FILE, FONT_FILE);
    expect_model_refused(MODEL_FILE, "declined");

    use_pack(false);
    expect_texture(PICTURE_FILE, 3, 2, 1, PICTURE_RGBA, 0);
    check_refusals("does not exist", "assets/images/absent.png", "assets/fonts/absent.bdf");
    expect_model_refused("assets/models/absent.obj", "does not exist");
    check_refusals("is a directory", "assets/images", "assets/fonts");
    close_audio_device();
    close_window();
    if failures {
        print("% checks failed\n", failures);
        exit(1);
    }
    print("PASS files of all loaders\n");
}
