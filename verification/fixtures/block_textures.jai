#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#import "dxgi";
Win :: #import "Windows";
#load "mesh_shared.jai";

SWAPPED_CHANNELS :: #string GLSL
#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
out vec4 finalColor;
uniform sampler2D texture0;
void main() { finalColor = (texture(texture0, fragTexCoord)*fragColor).bgra; }
GLSL

MOST_DIFFERENCE :: 8;
KEEPS_BLOCKS :: "keeps its compressed blocks";

MODEL :: #string END
mtllib %1.mtl
v -1 -1 0
v 1 -1 0
v 1 1 0
v -1 1 0
vt 0 0
vt 1 0
vt 1 1
vt 0 1
usemtl tile
f 1/1 2/2 3/3 4/4
END

FONT :: #string END
info face="Tile" size=32 bold=0 italic=0
common lineHeight=32 base=32 scaleW=32 scaleH=32 pages=1 packed=0
page id=0 file="%1.ktx"
chars count=1
char id=65 x=0 y=0 width=32 height=32 xoffset=0 yoffset=0 xadvance=32 page=0 chnl=15
END

Draw_From :: #type (kind: string) -> Image;

swapped_channels: Shader;
quad: Mesh;
shared_blocks, shared_colors: Image;

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    close_window();
    exit(1);
}

check_refused :: (refused: bool, error: string, words: string) {
    check(refused && contains(error, words), tprint("expected an error with '%', got '%'", words, error));
}

patterned_blocks :: (format: PixelFormat, width: s64, height: s64, mipmaps: s64) -> Image {
    size, error := get_pixel_data_size(width, height, format, mipmaps);
    check(!error, error);
    image := Image.{NewArray(size, u8), xx width, xx height, xx mipmaps, format, context.allocator};
    state: u32 = 0x2545_f491;
    for * image.data {
        state ^= state << 13;
        state ^= state >> 17;
        state ^= state << 5;
        it.* = cast(u8) (state >> 24);
    }
    return image;
}

unpacked_from :: (image: Image) -> Image {
    unpacked, error := image_copy(image);
    check(!error, error);
    done:, error = image_decompress(*unpacked);
    check(done, error);
    return unpacked;
}

texture_from :: (image: Image) -> Texture2D {
    texture, error := load_texture_from_image(image);
    check(is_texture_valid(texture) && texture.width == image.width && texture.height == image.height && texture.mipmaps == image.mipmaps,
          tprint("% became % (%)", image.format, texture, error));
    return texture;
}

Way_To_Draw :: #type (texture: Texture2D, target: Rectangle);

draw_sprite :: (texture: Texture2D, target: Rectangle) {
    ok, error := draw_texture(texture, .{0, 0, xx texture.width, xx texture.height}, target, .{}, 0);
    check(ok, error);
}

draw_through_shader :: (texture: Texture2D, target: Rectangle) {
    begin_shader_mode(swapped_channels);
    draw_sprite(texture, target);
    end_shader_mode();
}

draw_on_mesh :: (texture: Texture2D, target: Rectangle) {
    ok, error := begin_mode_3d(.{position = .{0, 0, 1}, up = .{0, 1, 0}, fovy = 2, projection = .ORTHOGRAPHIC});
    check(ok, error);
    pose := Pose.{x_axis = .{target.width / target.height, 0, 0}};
    ok, error = draw_mesh(quad, showing(texture), matrix_of(pose));
    check(ok, error);
    end_mode_3d();
}

picture_of :: (texture: Texture2D, level: s64, background: Color, draw: Way_To_Draw) -> Image {
    width, height := max(texture.width >> level, 1), max(texture.height >> level, 1);
    target := begin_picture(width, height, background);
    draw(texture, .{0, 0, xx width, xx height});
    return end_picture(target);
}

begin_picture :: (width: s64, height: s64, background: Color) -> RenderTexture2D {
    target, error := load_render_texture(width, height);
    check(!error, error);
    ok:, error = begin_texture_mode(target);
    check(ok, error);
    clear_background(background);
    return target;
}

end_picture :: (target: RenderTexture2D) -> Image {
    defer unload_render_texture(target);
    ok, error := end_texture_mode();
    check(ok, error);
    image:, error = load_image_from_texture(target.texture);
    check(!error, error);
    return image;
}

largest_difference :: (a: Texture2D, b: Texture2D, draw: Way_To_Draw) -> s64 {
    worst: s64;
    for background: Color.[BLACK, WHITE] for level: 0..a.mipmaps-1 {
        first, second := picture_of(a, level, background, draw), picture_of(b, level, background, draw);
        worst = max(worst, difference_of(first, second));
        reset_temporary_storage();
    }
    return worst;
}

difference_of :: (first: Image, second: Image) -> s64 {
    worst: s64;
    for first.data worst = max(worst, abs(cast(s64) it - second.data[it_index]));
    unload_image(first);
    unload_image(second);
    return worst;
}

check_same_picture :: (format: PixelFormat, width: s64, height: s64, mipmaps: s64) -> stays: bool, worst: s64 {
    image := patterned_blocks(format, width, height, mipmaps);
    defer unload_image(image);
    unpacked := unpacked_from(image);
    defer unload_image(unpacked);
    texture, reference := texture_from(image), texture_from(unpacked);
    defer { unload_texture(texture); unload_texture(reference); }

    stays := texture.format == format;
    is_dxt := format <= .COMPRESSED_DXT5_RGBA;
    is_on_vulkan := renderer_info().backend == .VULKAN;
    fills_blocks := width % 4 == 0 && height % 4 == 0;
    can_be_unpacked := !is_dxt || (!is_on_vulkan && !fills_blocks);
    check(stays || (can_be_unpacked && texture.format == .UNCOMPRESSED_R8G8B8A8), tprint("% became %", format, texture.format));
    check(!stays || is_dxt || is_on_vulkan, tprint("% stays compressed on Direct3D 12", format));

    worst: s64;
    for draw: Way_To_Draw.[draw_sprite, draw_through_shader, draw_on_mesh] worst = max(worst, largest_difference(texture, reference, draw));
    if stays check_calls_on(texture, image);
    return stays, worst;
}

check_calls_on :: (texture: Texture2D, image: Image) {
    first_level := image_level(image, 0);
    stored, error := load_image_from_texture(texture);
    check(!error && stored.format == image.format && stored.mipmaps == 1 && stored.data.count == first_level.data.count,
          tprint("reading % gave % (%)", texture, stored.format, error));
    check(!memcmp(stored.data.data, first_level.data.data, stored.data.count), tprint("the blocks of % changed", texture));
    unload_image(stored);

    ok:, error = update_texture(texture, first_level.data);
    check_refused(!ok, error, KEEPS_BLOCKS);
    ok, error = update_texture(texture, .{0, 0, 1, 1}, u8.[1, 2, 3, 4]);
    check_refused(!ok, error, KEEPS_BLOCKS);
    changed := texture;
    ok, error = gen_texture_mipmaps(*changed);
    check_refused(!ok && changed.mipmaps == texture.mipmaps, error, KEEPS_BLOCKS);
    for filter: TextureFilter.[.POINT, .ANISOTROPIC_16X, .BILINEAR, ifx texture.mipmaps > 1 then .TRILINEAR else .BILINEAR] {
        ok, error = set_texture_filter(texture, filter);
        check(ok, error);
    }
    ok, error = set_texture_wrap(texture, .MIRROR_REPEAT);
    check(ok, error);
    ok, error = set_texture_wrap(texture, .REPEAT);
    check(ok, error);
}

check_formats :: () {
    Size :: struct { width, height, mipmaps: s64; }
    for format: PixelFormat.[.COMPRESSED_DXT1_RGB, .COMPRESSED_DXT1_RGBA, .COMPRESSED_DXT3_RGBA, .COMPRESSED_DXT5_RGBA,
                             .COMPRESSED_ETC1_RGB, .COMPRESSED_ETC2_RGB, .COMPRESSED_ETC2_EAC_RGBA] {
        worst: s64;
        stays := true;
        for Size.[.{64, 64, 1}, .{64, 64, 7}, .{20, 12, 5}, .{13, 7, 4}, .{1, 1, 1}] {
            this_stays, difference := check_same_picture(format, it.width, it.height, it.mipmaps);
            stays &= this_stays;
            worst = max(worst, difference);
        }
        print("% % and differs by at most % of 255\n", format, ifx stays then "stays compressed" else "is unpacked", worst);
        check(worst <= MOST_DIFFERENCE, tprint("% differs by %", format, worst));
    }
}

single_color_block :: (color: Color) -> [16] u8 {
    return .[0xfc, 0xfd, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
             color.r, color.r, color.g, color.g, color.b, color.b, color.a, color.a];
}

check_astc :: () {
    COLORS :: Color.[.{255, 0, 0, 255}, .{0, 255, 0, 255}, .{0, 0, 255, 255}, .{51, 102, 153, 255}];
    for format: PixelFormat.[.COMPRESSED_ASTC_4x4_RGBA, .COMPRESSED_ASTC_8x8_RGBA] {
        edge := ifx format == .COMPRESSED_ASTC_4x4_RGBA then 4 else 8;
        blocks: [COLORS.count] [16] u8;
        for color, index: COLORS blocks[index] = single_color_block(color);
        image := Image.{.{size_of(type_of(blocks)), cast(*u8) blocks.data}, xx (2 * edge), xx (2 * edge), 1, format, .{}};
        done, reason := image_decompress(*image);
        check_refused(!done, reason, "cannot unpack");
        texture, error := load_texture_from_image(image);
        if !texture.id {
            check_refused(true, error, "This graphics card cannot read the texture");
            print("% gives an error: %\n", format, error);
            continue;
        }
        check(texture.format == format, tprint("% became %", format, texture.format));
        picture := picture_of(texture, 0, BLACK, draw_sprite);
        for color, index: COLORS {
            shown := get_image_color(picture, (index % 2) * edge + 1, (index / 2) * edge + 1);
            check(!memcmp(*shown, *color, size_of(Color)), tprint("% shows % instead of %", format, shown, color));
        }
        check_calls_on(texture, image);
        unload_image(picture);
        unload_texture(texture);
        print("% stays compressed\n", format);
    }
}

check_refused_formats :: () {
    pixels: [32] u8;
    for format: PixelFormat.[.COMPRESSED_PVRT_RGB, .COMPRESSED_PVRT_RGBA] {
        texture, error := load_texture_from_image(.{width = 8, height = 8, format = format, data = pixels});
        check_refused(!texture.id, error, "This graphics card cannot read the texture");
    }
}

check_cubemap :: () {
    image := patterned_blocks(.COMPRESSED_DXT1_RGB, 8, 48, 1);
    defer unload_image(image);
    cubemap, error := load_texture_cubemap(image, .AUTO_DETECT);
    check(cubemap.id != 0 && cubemap.width == 8 && cubemap.format == .UNCOMPRESSED_R8G8B8A8, tprint("% %", cubemap, error));
    unload_texture(cubemap);
}

supply_file :: (name: string, state: *void) -> data: [] u8, ok: bool {
    found, kind, type := split_from_left(name, #char ".");
    if !found return .[], false;
    if type == {
        case "obj"; return cast([] u8) copy_string(tprint(MODEL, kind)), true;
        case "mtl"; return cast([] u8) copy_string(tprint("newmtl tile\nmap_Kd %.ktx\n", kind)), true;
        case "fnt"; return cast([] u8) copy_string(tprint(FONT, kind)), true;
        case "ktx"; {
            bytes, error := export_image_to_memory(ifx kind == "blocks" then shared_blocks else shared_colors, "ktx");
            return bytes, !error;
        }
    }
    return .[], false;
}

draw_model_from :: (kind: string) -> Image {
    model, error := load_model(tprint("%.obj", kind));
    check(!error, tprint("the model with % gave %", kind, error));
    defer unload_model(model);
    target := begin_picture(shared_blocks.width, shared_blocks.height, BLACK);
    ok:, error = begin_mode_3d(.{position = .{0, 0, 1}, up = .{0, 1, 0}, fovy = 2, projection = .ORTHOGRAPHIC});
    check(ok, error);
    ok, error = draw_model(model, .{0, 0, 0}, 1);
    check(ok, error);
    end_mode_3d();
    return end_picture(target);
}

draw_text_from :: (kind: string) -> Image {
    font, error := load_font(tprint("%.fnt", kind));
    check(!error, tprint("the font with % gave %", kind, error));
    defer unload_font(font);
    target := begin_picture(shared_blocks.width, shared_blocks.height, BLACK);
    ok:, error = draw_text(font, "A", .{0, 0}, 32, 0, WHITE);
    check(ok, error);
    return end_picture(target);
}

check_model_and_font :: () {
    shared_blocks = patterned_blocks(.COMPRESSED_DXT5_RGBA, 32, 32, 1);
    shared_colors = unpacked_from(shared_blocks);
    defer { unload_image(shared_blocks); unload_image(shared_colors); }
    set_load_file_data_callback(supply_file);
    defer set_load_file_data_callback(null);
    for draw: Draw_From.[draw_model_from, draw_text_from] {
        blank := end_picture(begin_picture(shared_blocks.width, shared_blocks.height, BLACK));
        change := difference_of(draw("colors"), blank);
        check(change > 200, tprint("only % of 255 appear", change));
        worst := difference_of(draw("blocks"), draw("colors"));
        check(worst <= MOST_DIFFERENCE, tprint("blocks differ by %", worst));
        print("% with blocks differs by at most % of 255\n", ifx it_index then "A font" else "A model", worst);
    }
}

used_video_memory :: () -> s64, known: bool {
    factory_iid := Win.GUID.{0x1bc6ea02, 0xef36, 0x464f, .[0xbf, 0x0c, 0x21, 0xca, 0x39, 0xe5, 0x16, 0x8a]};
    adapter_iid := Win.GUID.{0x645967a4, 0x1392, 0x4310, .[0xa7, 0x98, 0x80, 0x53, 0xce, 0x3e, 0x93, 0xfd]};
    factory: *IDXGIFactory4;
    if CreateDXGIFactory1(*factory_iid, xx *factory) < 0 return 0, false;
    for index: 0..15 {
        adapter: *IDXGIAdapter1;
        if IDXGIFactory1_EnumAdapters1(xx factory, xx index, *adapter) < 0 break;
        desc: DXGI_ADAPTER_DESC1;
        IDXGIAdapter1_GetDesc1(adapter, *desc);
        name: [512] u8;
        Win.WideCharToMultiByte(Win.CP_UTF8, 0, xx desc.Description.data, -1, name.data, name.count, null, null);
        if to_string(name.data) != renderer_info().device_name continue;
        newer: *IDXGIAdapter3;
        if Win.IUnknown_QueryInterface(xx adapter, *adapter_iid, xx *newer) < 0 return 0, false;
        info: DXGI_QUERY_VIDEO_MEMORY_INFO;
        if IDXGIAdapter3_QueryVideoMemoryInfo(newer, 0, .LOCAL, *info) < 0 return 0, false;
        return xx info.CurrentUsage, true;
    }
    return 0, false;
}

show_nothing_new :: () {
    begin_drawing();
    ok, error := end_drawing();
    check(ok, error);
}

memory_of_textures :: (image: Image) -> s64, known: bool {
    COUNT :: 32;
    before, known := used_video_memory();
    textures: [COUNT] Texture2D;
    for * textures it.* = texture_from(image);
    after, still_known := used_video_memory();
    for textures unload_texture(it);
    for 1..3 show_nothing_new();
    return (after - before) / COUNT, known && still_known;
}

check_memory :: () {
    EDGE :: 2048;
    blocks := patterned_blocks(.COMPRESSED_DXT1_RGB, EDGE, EDGE, 1);
    defer unload_image(blocks);
    unpacked := unpacked_from(blocks);
    defer unload_image(unpacked);
    compressed_bytes, known := memory_of_textures(blocks);
    if !known {
        print("The memory of this graphics card is unknown\n");
        return;
    }
    unpacked_bytes:, known = memory_of_textures(unpacked);
    check(known, "the memory of this graphics card became unknown");
    print("A texture of % by % pixels uses % bytes as DXT1 (% in its blocks) and % bytes unpacked\n",
          EDGE, EDGE, compressed_bytes, blocks.data.count, unpacked_bytes);
    check(abs(compressed_bytes - blocks.data.count) <= blocks.data.count / 20, "the texture takes another amount of memory than its blocks");
    check(abs(unpacked_bytes - unpacked.data.count) <= unpacked.data.count / 20, "the memory of unpacked textures is not counted");
}

main :: () {
    check(Win.SetEnvironmentVariableA("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0") != 0, "disable window activation");
    ok, error := init_window(320, 200, "mrknlib block textures");
    check(ok, error);
    swapped_channels, error = load_shader_from_memory("", SWAPPED_CHANNELS);
    check(!error, error);
    quad, error = mesh_from(WIDE_QUAD, QUAD_INDICES);
    check(!error, error);

    check_formats();
    check_astc();
    check_refused_formats();
    check_cubemap();
    check_model_and_font();
    check_memory();
    show_nothing_new();
    print("PASS block textures on %\n", renderer_info().device_name);
    close_window();
}
