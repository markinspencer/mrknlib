#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "image_samples/checks.jai";
mrknlib :: #import "mrknlib";
Raylib :: #import "Extensions/Raylib";
File :: #import "File";
Temporary :: #import "Extensions/File";

RAYLIB_TYPES :: string.["png", "bmp", "qoi", "gif", "dds"];
OTHER_IN_RAYLIB :: string.["gif cleared frames", "gif restored frames", "gif background color",
    "gif frame past the edge", "dds 555", "dds bgr", "dds rgba", "dds bgrx"];

NON_ASCII_NAME :: "caf\xC3\xA9 \xE6\x97\xA5\xE6\x9C\xAC.png";

MASK_CORNERS :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 0}, .{0, 0, 255, 255},
    .{255, 255, 255, 0}, .{0, 0, 0, 255}, .{255, 255, 255, 255},
];
CORNERS_GRAY :: u8.[76, 150, 29, 255, 0, 255];
CORNERS_GRAY_ALPHA :: u8.[76, 255, 150, 0, 29, 255, 255, 0, 0, 255, 255, 255];
CORNERS_RGB :: u8.[255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255, 0, 0, 0, 255, 255, 255];
CORNERS_RGBA :: u8.[255, 0, 0, 255, 0, 255, 0, 0, 0, 0, 255, 255, 255, 255, 255, 0, 0, 0, 0, 255, 255, 255, 255, 255];

folder: Temporary.Temp_Dir;

remove_folder :: () {
    Temporary.remove_temp_dir(*folder);
}

in_folder :: (name: string) -> string {
    return tprint("%/%", folder.path, name);
}

expect_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(cast(string) actual == cast(string) expected, "% expected %, got %", name, expected, actual);
}

expect_error :: (name: string, error: string, part: string) {
    require(contains(error, part), "% gave the error \"%\" without \"%\"", name, error, part);
}

expect_refused :: (name: string, bytes: [] u8, file_type: string, reason: string, most_requested := 1 << 20) {
    before := live_allocations;
    largest_request = 0;
    image, error := load_image_from_memory(file_type, bytes);
    expect_error(name, error, reason);
    require(!image.data.data && live_allocations == before, "% left memory behind", name);
    require(largest_request < most_requested, "% allocated % bytes before it failed", name, largest_request);
}

expect_refused_animation :: (name: string, bytes: [] u8, reason: string, most_requested := 1 << 20) {
    before := live_allocations;
    largest_request = 0;
    delays: [..] float32;
    animation, frames, error := load_image_anim_from_memory("gif", bytes, *delays);
    expect_error(name, error, reason);
    require(!animation.data.data && !frames && !delays.data && live_allocations == before, "% left memory behind", name);
    require(largest_request < most_requested, "% allocated % bytes before it failed", name, largest_request);
}

raylib_image :: (image: Image) -> Raylib.Image {
    return .{image.data.data, image.width, image.height, image.mipmaps, xx image.format};
}

raylib_decode :: (bytes: [] u8, file_type: string) -> Raylib.Image {
    return Raylib.LoadImageFromMemory(temp_c_string(tprint(".%", file_type)), bytes.data, cast(s32) bytes.count);
}

raylib_pixels :: (image: Raylib.Image) -> [] u8 {
    format: PixelFormat = xx image.format;
    stores_every_level := bytes_per_pixel(format) != 0;
    return .{get_pixel_data_size(image.width, image.height, format, ifx stores_every_level then image.mipmaps else 1), image.data};
}

compare_with_raylib :: (sample: Image_Sample) {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    image := load_image_from_memory(sample.file_type, bytes);
    defer unload_image(image);
    reference := raylib_decode(bytes, sample.file_type);
    defer Raylib.UnloadImage(reference);

    require(reference.data != null, "raylib did not decode %", sample.name);
    require(reference.width == image.width && reference.height == image.height && reference.format == xx image.format
        && reference.mipmaps == image.mipmaps,
        "% is % by % % and raylib gives % by % %", sample.name, image.width, image.height, image.format,
        reference.width, reference.height, reference.format);
    worst := largest_difference(raylib_pixels(reference), image.data);
    require(worst <= sample.tolerance, "% differs from raylib by %", sample.name, worst);
}

compare_animation_with_raylib :: (sample: Image_Sample) {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    animation, frames := load_image_anim_from_memory(sample.file_type, bytes);
    defer unload_image(animation);
    count: s32;
    reference := Raylib.LoadImageAnimFromMemory(temp_c_string(tprint(".%", sample.file_type)), bytes.data, cast(s32) bytes.count, *count);
    defer Raylib.UnloadImage(reference);
    require(count == frames, "% has % frames and raylib gives %", sample.name, frames, count);
    frame := reference;
    for 0..frames - 1 {
        picture := picture_at(animation, it);
        worst := largest_difference(raylib_pixels(frame), picture.data);
        require(worst <= sample.tolerance, "% frame % differs from raylib by %", sample.name, it, worst);
        frame.data += picture.data.count;
    }
}

check_samples :: () {
    compared := 0;
    for IMAGE_SAMPLES {
        check_sample(it);
        if !array_find(RAYLIB_TYPES, it.file_type) || array_find(OTHER_IN_RAYLIB, it.name) continue;
        compare_with_raylib(it);
        compare_animation_with_raylib(it);
        compared += 1;
    }
    print("% samples, % compared with raylib\n", IMAGE_SAMPLES.count, compared);
}

check_every_damage :: () {
    accepted, refused: s64;
    for IMAGE_SAMPLES {
        more_accepted, more_refused := check_damage(it);
        accepted += more_accepted;
        refused += more_refused;
    }
    print("Damage: % changed bits refused, % still an image\n", refused, accepted);
}

with_bytes :: (hex: string, at: s64, change: string) -> [] u8 {
    bytes := from_hex(hex,, temp);
    patch := from_hex(change,, temp);
    for patch bytes[at + it_index] = it;
    return bytes;
}

png_of_zeros :: (width: s64, height: s64, depth: u8, color_type: u8, interlaced: bool, unfiltered_size: s64) -> [] u8 {
    image := gen_image_color(xx (unfiltered_size - 1), 1, BLANK);
    image_format(*image, .UNCOMPRESSED_GRAYSCALE);
    defer unload_image(image);
    bytes, error := export_image_to_memory(image, "png");
    require(!error, "% zeros did not encode: %", unfiltered_size, error);
    defer array_free(bytes);
    return png_with_header(bytes, width, height, depth, color_type, interlaced);
}

png_in_small_chunks :: (png: [] u8, chunk_size: s64, empty_chunks := 0) -> [] u8 {
    BEFORE_DATA :: 33;
    END_CHUNK :: 12;
    PNG_DATA :: "IDAT";
    data := array_view(png, BEFORE_DATA + 8, png.count - BEFORE_DATA - 12 - END_CHUNK);
    chunk_count := empty_chunks + (data.count + chunk_size - 1) / chunk_size;
    result := NewArray(BEFORE_DATA + data.count + 12 * chunk_count + END_CHUNK, u8,, temp);
    memcpy(result.data, png.data, BEFORE_DATA);
    at := BEFORE_DATA;
    for 0..chunk_count - 1 {
        start := max(it - empty_chunks, 0) * chunk_size;
        size := ifx it < empty_chunks then 0 else min(chunk_size, data.count - start);
        put_big32(result, at, size);
        memcpy(result.data + at + 4, PNG_DATA.data, 4);
        memcpy(result.data + at + 8, data.data + start, size);
        put_big32(result, at + 8 + size, compute_crc32(array_view(result, at + 4, 4 + size)));
        at += 12 + size;
    }
    memcpy(result.data + at, png.data + png.count - END_CHUNK, END_CHUNK);
    return result;
}

progressive_jpeg_of_zeros :: (units_across: s64, units_down: s64, components: u8, first_across: u8 = 1, first_down: u8 = 1,
                              pixels_cut_off := 0) -> [] u8 {
    width := units_across * 8 * first_across - pixels_cut_off;
    height := units_down * 8 * first_down - pixels_cut_off;
    builder: String_Builder;
    builder.allocator = temp;
    hex :: (builder: *String_Builder, text: string) {
        append(builder, cast(string) from_hex(text,, temp));
    }
    hex(*builder, "ffd8ffdb004300");
    for 1..64 hex(*builder, "01");
    hex(*builder, "ffc200");
    append(*builder, 8 + 3 * components);
    hex(*builder, "08");
    append(*builder, cast,trunc(u8) (height >> 8));
    append(*builder, cast,trunc(u8) height);
    append(*builder, cast,trunc(u8) (width >> 8));
    append(*builder, cast,trunc(u8) width);
    append(*builder, components);
    for 1..components {
        append(*builder, cast(u8) it);
        append(*builder, ifx it == 1 then (first_across << 4) | first_down else 0x11);
        hex(*builder, "00");
    }
    ONE_CODE_OF_ONE_BIT :: "ffc40014000100000000000000000000000000000000";
    hex(*builder, ONE_CODE_OF_ONE_BIT);
    hex(*builder, "ffda00");
    append(*builder, 6 + 2 * components);
    append(*builder, components);
    for 1..components {
        append(*builder, cast(u8) it);
        hex(*builder, "00");
    }
    hex(*builder, "000000");
    bits := units_across * units_down * (first_across * first_down + components - 1);
    for 1..bits / 8 hex(*builder, "00");
    hex(*builder, "ffd9");
    return cast([] u8) builder_to_string(*builder,, temp);
}

jpeg_of_scans :: (scan_count: s64) -> [] u8 {
    END_MARKER :: 2;
    CODE_FOR_NO_CHANGE :: "ffc40014100100000000000000000000000000000000";
    SCAN_OF_ONE_COEFFICIENT :: "ffda0008010100";
    FIRST_BIT_LEFT_OUT :: 0x01;
    LAST_BIT_ONLY :: 0x10;
    NO_CHANGE_IN_8_BLOCKS :: 0;
    bytes: [..] u8;
    bytes.allocator = temp;
    array_add(*bytes, ..progressive_jpeg_of_zeros(8, 1, 1));
    bytes.count -= END_MARKER;
    array_add(*bytes, ..from_hex(CODE_FOR_NO_CHANGE,, temp));
    for 0..scan_count - 2 {
        coefficient := cast(u8) (1 + it % 63);
        array_add(*bytes, ..from_hex(SCAN_OF_ONE_COEFFICIENT,, temp));
        array_add(*bytes, coefficient, coefficient, ifx it < 63 then cast(u8) FIRST_BIT_LEFT_OUT else LAST_BIT_ONLY, NO_CHANGE_IN_8_BLOCKS);
    }
    array_add(*bytes, 0xff, 0xd9);
    return bytes;
}

check_jpeg_scans :: () {
    image, error := load_image_from_memory("jpg", jpeg_of_scans(100));
    require(!error && image.width == 64 && image.height == 8, "a JPEG with 100 scans is % by % and gives the error \"%\"", image.width, image.height, error);
    unload_image(image);
    expect_refused("JPEG with 101 scans", jpeg_of_scans(101), "jpg", "at most 100 scans");
    print("JPEG scans\n");
}

sample_named :: (name: string) -> Image_Sample {
    for IMAGE_SAMPLES if it.name == name return it;
    require(false, "there is no sample %", name);
    return .{};
}

gif_of_dots :: (width: s64, height: s64, frame_count: s64) -> [] u8 {
    SIZE_AT :: 6;
    START :: "47494638396100000000800000000000ffffff";
    DOT :: "2c00000000010001000002024401003b";
    end_block := 1;
    start, dot := from_hex(START,, temp), from_hex(DOT,, temp);
    dot_size := dot.count - end_block;
    bytes := NewArray(start.count + frame_count * dot_size + end_block, u8,, temp);
    memcpy(bytes.data, start.data, start.count);
    for u16.[cast(u16) width, cast(u16) height] {
        bytes[SIZE_AT + 2 * it_index] = cast,trunc(u8) it;
        bytes[SIZE_AT + 2 * it_index + 1] = cast(u8) (it >> 8);
    }
    for 0..frame_count - 1 memcpy(bytes.data + start.count + it * dot_size, dot.data, dot.count);
    return bytes;
}

gif_of_large_frames :: (width: s64, height: s64, frame_count: s64) -> [] u8 {
    MOST_PIXELS_PER_BYTE :: 10922;
    BLOCK :: 255;
    builder: String_Builder;
    builder.allocator = temp;
    add :: (builder: *String_Builder, hex: string) { append(builder, cast(string) from_hex(hex,, temp)); }
    add(*builder, "47494638396101000100800000000000ffffff");
    for 1..frame_count {
        add(*builder, "2c00000000");
        for s64.[width, height] {
            append(*builder, cast,trunc(u8) it);
            append(*builder, cast(u8) (it >> 8));
        }
        add(*builder, "0002");
        for 1..1 + width * height / MOST_PIXELS_PER_BYTE / BLOCK {
            append(*builder, cast(u8) BLOCK);
            for 1..BLOCK append(*builder, cast(u8) 0);
        }
        add(*builder, "00");
    }
    add(*builder, "3b");
    return cast([] u8) builder_to_string(*builder,, temp);
}

check_gif_limits :: () {
    BLOCKS_IN_AN_EXTENSION :: "47494638396101000100800000000000ffffff21f904000000000c2c00000000ffffffff000200002c00000000010001000002024401003b";
    hidden_frame := from_hex(BLOCKS_IN_AN_EXTENSION,, temp);
    expect_refused("GIF with a frame in an extension", hidden_frame, "gif", "GIF", 2 << 20);
    expect_refused_animation("GIF animation with a frame in an extension", hidden_frame, "GIF", 2 << 20);

    budget := Memory_Budget.{context.allocator, 1 << 20, 0};
    push_allocator(spend_budget, *budget);
    for 1..16 {
        image, frames, error := load_image_anim_from_memory("gif", gif_of_dots(4096, 4096, it));
        require(!image.data.data && !frames, "% frames of 64 MiB fit in 1 MiB", it);
        expect_error(tprint("% GIF frames at the limit", it), error, "memory");
    }
    expect_refused_animation("GIF frames above the limit", gif_of_dots(4096, 4096, 17), "at most 1 GiB");
    expect_refused_animation("many GIF frames", gif_of_dots(1000, 1000, 269), "at most 1 GiB");
    for s64.[1, 2] {
        expect_refused("GIF above the limit", gif_of_dots(4096, 4097, it), "gif", "at most 16777216 pixels");
        expect_refused_animation("GIF animation above the limit", gif_of_dots(4097, 4096, it), "at most 16777216 pixels");
    }

    expect_refused("GIF with a frame at the limit", gif_of_large_frames(4096, 4096, 1), "gif", "memory");
    expect_refused("GIF with a frame above the limit", gif_of_large_frames(4097, 4096, 1), "gif", "at most 16777216 pixels");
    expect_refused("GIF with the largest frame", gif_of_large_frames(65535, 65535, 1), "gif", "at most 16777216 pixels");
    expect_refused_animation("GIF frames at the limit on one pixel", gif_of_large_frames(4096, 4096, 16), "memory");
    expect_refused_animation("GIF frames above the limit on one pixel", gif_of_large_frames(4096, 4096, 17), "at most 1 GiB");
    require(budget.used == 0, "GIF limits left % bytes", budget.used);
    print("GIF limits\n");
}

check_hostile_sizes :: () {
    png := sample_named("png rgba").bytes;
    expect_refused("huge PNG", with_bytes(png, 16, "7fffffff7fffffff080600000014c90b66"), "png", "PNG");
    expect_refused("PNG above the limit", with_bytes(png, 16, "00009c4000009c400806000000510c0e05"), "png", "2147483647");
    expect_refused("PNG without enough data", with_bytes(png, 16, "00004e2000004e200806000000e3704639"), "png", "too short");
    png_bytes := from_hex(png,, temp);
    png_header := array_view(png_bytes, 0, 33);
    expect_refused("tall PNG of 33 bytes", png_with_header(png_header, 1, S32_MAX, 1, 0), "png", "too short");
    expect_refused("wide PNG of 33 bytes", png_with_header(png_header, S32_MAX, 1, 1, 0), "png", "too short");
    expect_refused("PNG header without pixels", png_with_header(png_header, 20000, 20000, 8, 6), "png", "too short");
    expect_refused("PNG with too few bits", png_with_header(png_bytes, 20000, 20000, 1, 0), "png", "too short");
    expect_refused("PNG with too few bytes for 16-bit channels", png_with_header(png_bytes, 200, 200, 16, 6), "png", "too short");
    qoi := sample_named("qoi rgba").bytes;
    expect_refused("huge QOI", with_bytes(qoi, 4, "ffffffffffffffff"), "qoi", "QOI");
    expect_refused("long QOI", with_bytes(qoi, 4, "0000400000004000"), "qoi", "QOI");
    bmp := sample_named("bmp 24 bit").bytes;
    expect_refused("huge BMP", with_bytes(bmp, 18, "ffffff7fffffff7f"), "bmp", "BMP");
    expect_refused("lowest BMP height", with_bytes(bmp, 18, "0900000000000080"), "bmp", "BMP");
    expect_refused("BMP of two colors", with_bytes(sample_named("bmp palette 1 bit").bytes, 18, "204e0000204e0000"), "bmp", "BMP");
    expect_refused("tall BMP", with_bytes(bmp, 18, "0010000000100000"), "bmp", "BMP");
    expect_refused("run-length encoded BMP", with_bytes(sample_named("bmp palette 8 bit").bytes, 30, "01000000"), "bmp",
        "Run-length encoded");
    gif := sample_named("gif kept frames").bytes;
    expect_refused("huge GIF", with_bytes(gif, 6, "ffffffff"), "gif", "at most 16777216 pixels");
    expect_refused("empty GIF", with_bytes(gif, 6, "00000000"), "gif", "width and height");
    first_frame := find_index_from_left(gif, "2c00000000040003") / 2;
    expect_refused("huge GIF frame", with_bytes(gif, first_frame + 5, "ffffffff"), "gif", "too short");
    expect_refused("GIF without frames", from_hex(tprint("%%", slice(gif, 0, 25 * 2), "3b"),, temp), "gif", "no frames");
    tga := sample_named("tga rgb").bytes;
    expect_refused("huge TGA", with_bytes(tga, 12, "ffffffff"), "tga", "2147483647");
    expect_refused("long TGA", with_bytes(tga, 12, "00400040"), "tga", "cut short");
    expect_refused("long TGA with runs", with_bytes(sample_named("tga rgb with runs").bytes, 12, "00400040"), "tga", "cut short");
    expect_refused("TGA index outside the palette", with_bytes(sample_named("tga palette").bytes, 5, "0300"), "tga", "outside the palette");
    expect_refused("interleaved TGA", with_bytes(tga, 17, "40"), "tga", "Interleaved");
    expect_refused("TGA without a type", from_hex(tga,, temp), "", "do not start like");
    psd := sample_named("psd rgb").bytes;
    expect_refused("huge PSD", with_bytes(psd, 14, "ffffffffffffffff"), "psd", "30000");
    expect_refused("long PSD", with_bytes(psd, 14, "00004e2000004e20"), "psd", "cut short");
    expect_refused("long PSD with runs", with_bytes(sample_named("psd rgb with runs").bytes, 14, "00004e2000004e20"), "psd", "cut short");
    expect_refused("PSD in CMYK", with_bytes(psd, 24, "0004"), "psd", "RGB mode");
    expect_refused("PSD with a huge section", with_bytes(psd, 26, "ffffffff"), "psd", "cut short");
    pic := sample_named("pic rgb with mixed runs").bytes;
    expect_refused("huge PIC", with_bytes(pic, 92, "ffffffff"), "pic", "2147483647");
    expect_refused("long PIC", with_bytes(pic, 92, "40004000"), "pic", "cut short");
    expect_refused("huge HDR", cast([] u8) "#?RGBE\nFORMAT=32-bit_rle_rgbe\n\n-Y 99999 +X 99999\n0", "hdr", "2147483647");
    expect_refused("long HDR", cast([] u8) "#?RGBE\nFORMAT=32-bit_rle_rgbe\n\n-Y 9999 +X 9999\n\x02\x02\x27\x0f", "hdr", "cut short");
    expect_refused("overflowing HDR", cast([] u8) "#?RGBE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 99999999999999999999\n0", "hdr", "top left");
    expect_refused("HDR in XYZ", cast([] u8) "#?RADIANCE\nFORMAT=32-bit_rle_xyze\n\n-Y 1 +X 1\n0000", "hdr", "RGBE");
    dds := sample_named("dds bgra").bytes;
    expect_refused("huge DDS", with_bytes(dds, 12, "ffffffffffffffff"), "dds", "impossible size");
    expect_refused("DDS above the limit", with_bytes(dds, 12, "0000010000000100"), "dds", "2147483647");
    expect_refused("long DDS", with_bytes(dds, 12, "0040000000400000"), "dds", "cut short");
    expect_refused("DDS with too many levels", with_bytes(dds, 28, "ffffffff"), "dds", "impossible size");
    expect_refused("DDS with a level below one pixel", with_bytes(dds, 28, "04000000"), "dds", "level");
    expect_refused("DDS volume", with_bytes(dds, 112, "00002000"), "dds", "volume");
    expect_refused("DDS with another header", with_bytes(sample_named("dds dxt5 with 1 levels").bytes, 84, "44583130"), "dds", "DXT1");
    cube, cube_error := load_image_from_memory("dds", with_bytes(dds, 112, "00fe0000"));
    require(!cube_error && cube.width == 6, "the first face of a DDS cube did not decode: %", cube_error);
    unload_image(cube);
    masks := load_image_from_memory("bmp", with_bytes(sample_named("bmp 16 bit 565").bytes, 54, "ffffffffffffffffffffffff"));
    require(!masks.data.data, "a BMP with 32-bit masks for 16-bit pixels gave an image");
    jpeg := sample_named("jpeg gray");
    frame := find_index_from_left(jpeg.bytes, "ffc0000b08") / 2;
    expect_refused("huge JPEG", with_bytes(jpeg.bytes, frame + 5, "ffffffff"), "jpg", "JPEG");
    expect_refused("JPEG without enough data", with_bytes(jpeg.bytes, frame + 5, "40004000"), "jpg", "too short");
    expect_refused("huge PGM", cast([] u8) "P5 999999999 999999999 255\n0", "pgm", "PNM");
    expect_refused("long PGM", cast([] u8) "P2 40000 40000 255\n0", "pgm", "PNM");
    expect_refused("short PGM", cast([] u8) "P5 30000 30000 255\n0", "pgm", "PNM");
    expect_refused("short PPM", cast([] u8) "P6 20000 20000 255\n0", "ppm", "PNM");
    expect_refused("overflowing PGM", cast([] u8) "P5 99999999999999999999 1 255\n0", "pgm", "PNM");
    print("Hostile sizes\n");
}

expect_within_first_request :: (name: string, bytes: [] u8, file_type: string, most_per_pixel: s64) {
    largest_request = 0;
    image, error := load_image_from_memory(file_type, bytes);
    require(!error, "% did not decode: %", name, error);
    request := largest_request;
    pixel_count := cast(s64) image.width * image.height;
    require(request <= most_per_pixel * pixel_count + (1 << 20), "% asked for % bytes for % pixels", name, request, pixel_count);
    unload_image(image);

    budget := Memory_Budget.{context.allocator, request, 0};
    push_allocator(spend_budget, *budget);
    image, error = load_image_from_memory(file_type, bytes);
    require(!error, "% did not decode in the % bytes it asked for: %", name, request, error);
    unload_image(image);
    require(budget.used == 0, "% left % bytes", name, budget.used);
}

check_first_requests :: () {
    interlaced_rows := 1000 * 1000 * 8 + 1875;
    expect_within_first_request("interlaced PNG", png_of_zeros(1000, 1000, 16, 6, true, interlaced_rows), "png", 13);
    expect_within_first_request("PNG with 16 bits", png_of_zeros(1000, 1000, 16, 6, false, 1000 * 8001), "png", 13);
    expect_within_first_request("tall PNG", png_of_zeros(1, 2_000_000, 8, 0, false, 2 * 2_000_000), "png", 8);
    interlaced_rows = 2 * (3 * 250_000 + 2 * 500_000 + 2 * 1_000_000);
    expect_within_first_request("tall interlaced PNG", png_of_zeros(5, 2_000_000, 1, 0, true, interlaced_rows), "png", 3);
    expect_within_first_request("wide PNG", png_of_zeros(2_000_000, 1, 8, 0, false, 2_000_001), "png", 8);
    expect_within_first_request("wide interlaced PNG", png_of_zeros(1_000_000, 1, 16, 6, true, 8 * 1_000_000 + 4), "png", 25);
    expect_within_first_request("JPEG with 1 component", progressive_jpeg_of_zeros(176, 176, 1), "jpg", 5);
    expect_within_first_request("JPEG with 3 components", progressive_jpeg_of_zeros(176, 176, 3), "jpg", 13);
    expect_within_first_request("JPEG with 4 components", progressive_jpeg_of_zeros(176, 176, 4), "jpg", 16);
    expect_within_first_request("JPEG with a quarter of the colors", progressive_jpeg_of_zeros(88, 88, 3, 2, 2), "jpg", 8);
    expect_within_first_request("wide JPEG with colors for 4 by 1 pixels", progressive_jpeg_of_zeros(2044, 1, 3, 4, 1), "jpg", 9);
    expect_within_first_request("tall JPEG with colors for 1 by 4 pixels", progressive_jpeg_of_zeros(1, 2044, 3, 1, 4), "jpg", 9);
    expect_within_first_request("JPEG of 1 row", progressive_jpeg_of_zeros(8188, 1, 3, pixels_cut_off = 7), "jpg", 76);
    expect_within_first_request("JPEG of 1 column", progressive_jpeg_of_zeros(1, 8188, 3, pixels_cut_off = 7), "jpg", 76);
    LIST_LENGTH_THAT_JUST_GREW :: (1 << 17) + 1;
    pixel := gen_image_color(1, 1, BLANK);
    defer unload_image(pixel);
    pixel_png := export_image_to_memory(pixel, "png");
    defer array_free(pixel_png);
    expect_within_first_request("PNG with empty chunks", png_in_small_chunks(pixel_png, 100, LIST_LENGTH_THAT_JUST_GREW), "png", 8 << 20);
    noise := noise_image(500, 300, .UNCOMPRESSED_R8G8B8A8);
    defer unload_image(noise);
    noisy_png := export_image_to_memory(noise, "png");
    defer array_free(noisy_png);
    for chunk_size: s64.[1, 8, 100] {
        name := tprint("PNG in chunks of % bytes", chunk_size);
        expect_within_first_request(name, png_in_small_chunks(noisy_png, chunk_size), "png", 300);
    }
    image := gen_image_color(1000, 2000, BLANK);
    defer unload_image(image);
    for file_type: string.["bmp", "qoi"] {
        bytes := export_image_to_memory(image, file_type);
        defer array_free(bytes);
        expect_within_first_request(file_type, bytes, file_type, 8);
    }
    rows := gen_image_color(4000, 500, BLANK);
    image_format(*rows, .UNCOMPRESSED_R8G8B8);
    defer unload_image(rows);
    bmp := export_image_to_memory(rows, "bmp");
    defer array_free(bmp);
    WIDTH_FOR_32_BITS :: 4000 * 24 / 32;
    bmp[18] = cast,trunc(u8) WIDTH_FOR_32_BITS;
    bmp[19] = WIDTH_FOR_32_BITS >> 8;
    bmp[28] = 32;
    expect_within_first_request("BMP without an alpha mask", bmp, "bmp", 8);
    print("Memory within the first request\n");
}

check_animation_owner :: (bytes: [] u8, file_type: string, frame_count: s64) {
    owner := Memory_Budget.{context.allocator, 2 << 20, 0};
    other := Memory_Budget.{context.allocator, 2 << 20, 0};
    animation: Image;
    {
        push_allocator(spend_budget, *owner);
        frames: s32;
        error: string;
        animation, frames, error = load_image_anim_from_memory(file_type, bytes);
        require(!error && frames == frame_count, "% animation failed: %", file_type, error);
    }
    {
        push_allocator(spend_budget, *other);
        unload_image(animation);
    }
    require(owner.used == 0 && other.used == 0, "% release left % bytes with the owner and % with the caller",
        file_type, owner.used, other.used);
}

check_budgets_for_samples :: () {
    refusals := 0;
    for sample: IMAGE_SAMPLES {
        bytes := from_hex(sample.bytes);
        defer array_free(bytes);
        limit := 0;
        while true {
            budget := Memory_Budget.{context.allocator, limit, 0};
            push_allocator(spend_budget, *budget);
            delays: [..] float32;
            animation, frames, error := load_image_anim_from_memory(sample.file_type, bytes, *delays);
            if !error {
                require(frames == sample.frames && delays.count == sample.frames, "% in % bytes has % frames", sample.name, limit, frames);
                unload_image(animation);
                array_free(delays);
                require(budget.used == 0, "% leaked % bytes", sample.name, budget.used);
                break;
            }
            require(!animation.data.data && !delays.data && budget.used == 0, "% kept % bytes of %", sample.name, budget.used, limit);
            require(contains(error, "memory"), "% in % bytes gave the error %", sample.name, limit, error);
            require(limit < 2 << 20, "% does not decode in % bytes", sample.name, limit);
            limit += ifx limit < 8000 then 24 else 50000;
            refusals += 1;
            reset_temporary_storage();
        }
    }
    print("Memory budgets for samples, % refusals\n", refusals);
}

check_budgets_for_large_images :: () {
    WIDTH :: 301;
    HEIGHT :: 203;
    MOST :: (1 << 20) + 40 * WIDTH * HEIGHT;
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R32G32B32] {
        image := noise_image(WIDTH, HEIGHT, format);
        defer unload_image(image);
        for file_type: string.["png", "bmp", "qoi", "tga", "jpg", "raw"] {
            whole, whole_error := export_image_to_memory(image, file_type);
            defer array_free(whole);
            require(!whole_error, "% did not encode as %", format, file_type);
            has_encoded, has_decoded := false;
            limit := 0;
            while !has_encoded || !has_decoded {
                budget := Memory_Budget.{context.allocator, limit, 0};
                push_allocator(spend_budget, *budget);
                bytes, error := export_image_to_memory(image, file_type);
                require((bytes.data != null) == !error && (!error || contains(error, "memory")), "% as % in % bytes: %", format, file_type, limit, error);
                if bytes {
                    has_encoded = true;
                    require(cast(string) bytes == cast(string) whole, "% as % differs in % bytes", format, file_type, limit);
                }
                array_free(bytes);

                decoded, decode_error := load_image_from_memory(file_type, whole);
                has_decoded = has_decoded || file_type == "raw" || !decode_error;
                require(!decode_error || file_type == "raw" || contains(decode_error, "memory"), "a % of % in % bytes: %", file_type, format, limit, decode_error);
                unload_image(decoded);
                require(budget.used == 0, "% as % left % bytes", format, file_type, budget.used);
                require(limit < MOST, "% as % does not fit in % bytes", format, file_type, limit);
                limit += 30011;
                reset_temporary_storage();
            }
        }
    }
    print("Memory budgets for large images\n");
}

check_types :: () {
    png := from_hex(sample_named("png rgba").bytes);
    defer array_free(png);
    for file_type: string.["", "jpg", ".tga", "unknown", "png.gz"] {
        image, error := load_image_from_memory(file_type, png);
        require(!error && image.format == .UNCOMPRESSED_R8G8B8A8, "a PNG with the type \"%\" gave %", file_type, error);
        unload_image(image);
    }
    expect_refused("no bytes", .[], "png", "no bytes");
    expect_refused("text", cast([] u8) "not an image", "png", "do not start like");
    expect_refused("text without a type", cast([] u8) "not an image", "", "do not start like");
    print("Types\n");
}

corners :: (format: PixelFormat) -> Image {
    image, error := image_copy(.{data = .{24, cast(*u8) MASK_CORNERS.data}, width = 3, height = 2});
    converted, convert_error := image_format(*image, format);
    require(!error && converted, "the fixture could not make % pixels: % %", format, error, convert_error);
    return image;
}

expected_corners :: (format: PixelFormat) -> [] u8, PixelFormat {
    if format == {
        case .UNCOMPRESSED_GRAYSCALE;       return CORNERS_GRAY, .UNCOMPRESSED_GRAYSCALE;
        case .UNCOMPRESSED_R16;     return CORNERS_GRAY, .UNCOMPRESSED_GRAYSCALE;
        case .UNCOMPRESSED_R32;     return CORNERS_GRAY, .UNCOMPRESSED_GRAYSCALE;
        case .UNCOMPRESSED_GRAY_ALPHA; return CORNERS_GRAY_ALPHA, .UNCOMPRESSED_GRAY_ALPHA;
        case .UNCOMPRESSED_R8G8B8;        return CORNERS_RGB, .UNCOMPRESSED_R8G8B8;
        case .UNCOMPRESSED_R5G6B5;      return CORNERS_RGB, .UNCOMPRESSED_R8G8B8;
        case .UNCOMPRESSED_R16G16B16;      return CORNERS_RGB, .UNCOMPRESSED_R8G8B8;
        case .UNCOMPRESSED_R32G32B32;      return CORNERS_RGB, .UNCOMPRESSED_R8G8B8;
    }
    return CORNERS_RGBA, .UNCOMPRESSED_R8G8B8A8;
}

check_encoded_corners :: () {
    for format: PixelFormat.UNCOMPRESSED_GRAYSCALE..PixelFormat.UNCOMPRESSED_R16G16B16A16 {
        image := corners(format);
        defer unload_image(image);
        pixels, pixel_format := expected_corners(format);

        bytes, error := export_image_to_memory(image, "png");
        require(!error, "% did not encode as PNG: %", format, error);
        decoded := raylib_decode(bytes, "png");
        require(decoded.width == 3 && decoded.height == 2 && decoded.format == xx pixel_format,
            "raylib reads the PNG of % as % by % %", format, decoded.width, decoded.height, decoded.format);
        expect_bytes(tprint("PNG of %", format), raylib_pixels(decoded), pixels);
        Raylib.UnloadImage(decoded);
        array_free(bytes);
    }
    print("PNG from 13 formats\n");
}

noise_image :: (width: s32, height: s32, format: PixelFormat) -> Image {
    image := gen_image_color(width, height, BLANK);
    image_format(*image, format);
    seed: u32 = 12345;
    for * image.data {
        seed = seed * 1664525 + 1013904223;
        flat_area := it_index % 97 > 40;
        it.* = ifx flat_area then cast(u8) (it_index / 97 % 7) else cast,trunc(u8) (seed >> 27);
    }
    return image;
}

check_lossless_encoders :: () {
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8] {
        image := noise_image(67, 41, format);
        defer unload_image(image);
        for file_type: string.["png", ".BMP", "qoi"] {
            bytes, error := export_image_to_memory(image, file_type);
            require(!error, "% did not encode as %: %", format, file_type, error);
            decoded := raylib_decode(bytes, to_lower_copy(trim_left(file_type, "."),, temp));
            defer Raylib.UnloadImage(decoded);
            defer array_free(bytes);
            require(decoded.data != null, "raylib did not read a % of %", file_type, format);

            wanted := image_copy(image);
            defer unload_image(wanted);
            has_color_only := file_type != "png";
            if has_color_only && format == .UNCOMPRESSED_GRAYSCALE image_format(*wanted, .UNCOMPRESSED_R8G8B8);
            if has_color_only && format == .UNCOMPRESSED_GRAY_ALPHA image_format(*wanted, .UNCOMPRESSED_R8G8B8A8);
            require(decoded.width == 67 && decoded.height == 41 && decoded.format == xx wanted.format,
                "raylib reads the % of % as % by % %", file_type, format, decoded.width, decoded.height, decoded.format);
            expect_bytes(tprint("% of %", file_type, format), raylib_pixels(decoded), wanted.data);
        }
    }
    print("PNG, BMP and QOI from noise\n");
}

check_levels_and_raw_bytes :: () {
    pixels: [15 + 2 + 1] u8;
    for * pixels it.* = cast(u8) (it_index * 9);
    image := image_copy(.{data = pixels, width = 5, height = 3, mipmaps = 3, format = .UNCOMPRESSED_GRAYSCALE});
    defer unload_image(image);

    raw := export_image_to_memory(image, "raw");
    expect_bytes("raw bytes of the first level", raw, array_view(pixels, 0, 15));
    array_free(raw);
    png := export_image_to_memory(image, "png");
    decoded := raylib_decode(png, "png");
    expect_bytes("PNG of the first level", raylib_pixels(decoded), array_view(pixels, 0, 15));
    Raylib.UnloadImage(decoded);
    array_free(png);

    blocks := image_copy(.{data = array_view(pixels, 0, 16), width = 5, height = 3, format = .COMPRESSED_DXT1_RGB});
    defer unload_image(blocks);
    raw = export_image_to_memory(blocks, "raw");
    expect_bytes("raw blocks", raw, array_view(pixels, 0, 16));
    array_free(raw);
    for file_type: string.["png", "bmp", "qoi"] {
        bytes, error := export_image_to_memory(blocks, file_type);
        require(!bytes.data, "compressed pixels were written as %", file_type);
        expect_error("compressed pixels", error, "Compressed pixels");
    }
    for file_type: string.["", ".", "gif", "txt", "png "] {
        bytes, error := export_image_to_memory(image, file_type);
        require(!bytes.data, "the type \"%\" gave bytes", file_type);
        expect_error("an unknown type", error, "Cannot write");
    }
    bytes, error := export_image_to_memory(.{}, "png");
    require(!bytes.data && error, "an empty image was encoded");
    print("Levels and raw bytes\n");
}

place :: (name: string, content: [] u8) {
    require(File.write_entire_file(in_folder(name), content.data, content.count), "the fixture could not write %", name);
}

check_files :: () {
    image := corners(.UNCOMPRESSED_R8G8B8A8);
    defer unload_image(image);

    for name: string.[NON_ASCII_NAME, "UPPER.PNG", "picture.bmp", "picture.qoi", "a.b.png"] {
        path := in_folder(name);
        exported, error := export_image(image, path);
        require(exported && !error, "% was not exported: %", name, error);
        written, readable := File.read_entire_file(path);
        require(readable, "% is not on the disk", name);
        reference := raylib_decode(cast([] u8) written, to_lower_copy(slice(name, name.count - 3, 3),, temp));
        expect_bytes(tprint("raylib load of %", name), raylib_pixels(reference), CORNERS_RGBA);
        free(written);
        Raylib.UnloadImage(reference);
        loaded, load_error := load_image(path);
        require(!load_error && loaded.width == 3 && loaded.height == 2 && loaded.format == .UNCOMPRESSED_R8G8B8A8, "% did not load: %", name, load_error);
        expect_bytes(name, loaded.data, CORNERS_RGBA);
        unload_image(loaded);
    }

    png := export_image_to_memory(image, "png");
    defer array_free(png);
    place("really a png.jpg", png);
    loaded, load_error := load_image(in_folder("really a png.jpg"));
    require(!load_error && loaded.width == 3, "a PNG named .jpg did not load: %", load_error);
    unload_image(loaded);

    moving := sample_named("gif kept frames");
    gif := from_hex(moving.bytes);
    defer array_free(gif);
    place("moving.gif", gif);
    place("cut.gif", array_view(gif, 0, gif.count - 1));
    animation, frames, animation_error := load_image_anim(in_folder("moving.gif"));
    require(!animation_error && frames == 3 && animation.width == 4, "an animation did not load: %", animation_error);
    unload_image(animation);
    delays := float32.[1, 2, 3];
    still_delays: [..] float32;
    array_add(*still_delays, ..delays);
    animation, frames, animation_error = load_image_anim(in_folder("UPPER.PNG"), *still_delays);
    require(!animation_error && frames == 1 && still_delays.count == 1 && still_delays[0] == 0, "a still file has % frames", frames);
    expect_bytes("a still file as an animation", animation.data, CORNERS_RGBA);
    unload_image(animation);
    array_free(still_delays);

    place("empty.png", .[]);
    place("notes.txt", cast([] u8) "hello");
    place("cut.png", array_view(png, 0, png.count - 1));
    for Failure.[.{"missing.png", "Could not read"}, .{"empty.png", "no bytes"}, .{"notes.txt", "do not start like"},
        .{"cut.png", "PNG"}, .{"", "Could not read"}, .{"zero\0byte.png", "Could not read"}] {
        failed, error := load_image(in_folder(it.name));
        require(!failed.data.data, "\"%\" gave an image", it.name);
        expect_error(it.name, error, it.reason);
    }
    animation, frames, animation_error = load_image_anim(in_folder("missing.gif"));
    require(!animation.data.data && frames == 0, "a missing file gave an animation");
    expect_error("a missing animation", animation_error, "Could not read");
    _, named := load_image(in_folder("cut.png"));
    expect_error("a damaged file", named, "cut.png");
    animation, frames, animation_error = load_image_anim(in_folder("cut.gif"));
    require(!animation.data.data && frames == 0, "a cut file gave an animation");
    expect_error("a cut animation", animation_error, "cut.gif");
    expect_error("a cut animation", animation_error, "cut short");

    for Failure.[.{"none", "Cannot write"}, .{"picture.gif", "Cannot write"}, .{"missing folder/picture.png", "Could not write"},
        .{"", "Cannot write"}] {
        exported, error := export_image(image, in_folder(it.name));
        require(!exported, "% was exported", it.name);
        expect_error(it.name, error, it.reason);
    }
    place("kept.png", png);
    exported := export_image(.{}, in_folder("kept.png"));
    kept, readable := File.read_entire_file(in_folder("kept.png"));
    require(!exported && readable, "an empty image was exported");
    expect_bytes("a file after a failed export", cast([] u8) kept, png);
    free(kept);
    print("Files\n");
}

Failure :: struct {
    name: string;
    reason: string;
}

check_raw_files :: () {
    place("raw.bin", u8.[9, 9, 9, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 99]);
    path := in_folder("raw.bin");
    image, error := load_image_raw(path, 2, 3, .UNCOMPRESSED_GRAY_ALPHA, 3);
    require(!error && image.width == 2 && image.height == 3 && image.format == .UNCOMPRESSED_GRAY_ALPHA, "raw file: % %", image, error);
    expect_bytes("raw file after a header of 3 bytes", image.data, u8.[1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 99]);
    unload_image(image);

    reference := Raylib.LoadImageRaw(temp_c_string(path), 2, 2, 2, 3);
    image = load_image_raw(path, 2, 2, .UNCOMPRESSED_GRAY_ALPHA, 3);
    expect_bytes("raw file against raylib", image.data, raylib_pixels(reference));
    Raylib.UnloadImage(reference);
    unload_image(image);
    image, error = load_image_raw(path, 4, 4, .COMPRESSED_DXT1_RGB);
    expect_bytes("raw blocks", image.data, u8.[9, 9, 9, 1, 2, 3, 4, 5]);
    unload_image(image);

    attempt :: (width: s32, height: s32, header_size: s64, reason: string) {
        image, error := load_image_raw(in_folder("raw.bin"), width, height, .UNCOMPRESSED_GRAY_ALPHA, header_size);
        require(!image.data.data, "a % by % raw image after % bytes was loaded", width, height, header_size);
        expect_error("raw file", error, reason);
    }
    attempt(2, 3, 4, "need more");
    attempt(2, 4, 0, "need more");
    attempt(2, 2, S64_MAX, "need more");
    attempt(2, 2, -1, "header size");
    attempt(0, 2, 0, "width and height");
    attempt(-2, 2, 0, "width and height");
    attempt(65536, 65536, 0, "2147483647");
    SIDE :: 100;
    square := NewArray(SIDE * SIDE, u8,, temp);
    place("square.bin", square);
    {
        budget := Memory_Budget.{context.allocator, square.count * 3 / 2, 0};
        push_allocator(spend_budget, *budget);
        starved, starved_error := load_image_raw(in_folder("square.bin"), SIDE, SIDE, .UNCOMPRESSED_GRAYSCALE);
        require(!starved.data.data && !budget.used, "a raw file without memory for its pixels was loaded");
        expect_error("raw file without memory", starved_error, "square.bin");
        expect_error("raw file without memory", starved_error, "memory");
    }
    missing, missing_error := load_image_raw(in_folder("missing.bin"), 1, 1, .UNCOMPRESSED_GRAYSCALE);
    require(!missing.data.data, "a missing raw file was loaded");
    expect_error("missing raw file", missing_error, "Could not read");
    print("Raw files\n");
}

Virtual_File :: struct {
    path: string;
    bytes: [] u8;
    accepts := true;
}

supply :: (path: string, user_data: *void) -> data: [] u8, ok: bool {
    file := cast(*Virtual_File) user_data;
    if path != file.path return .[], false;
    return array_copy(file.bytes), true;
}

receive :: (path: string, data: [] u8, user_data: *void) -> bool {
    file := cast(*Virtual_File) user_data;
    if !file.accepts return false;
    file.path = tprint("%", path);
    file.bytes = array_copy(data,, temp);
    return true;
}

check_callbacks :: () {
    image := corners(.UNCOMPRESSED_R8G8B8);
    defer unload_image(image);
    file: Virtual_File;
    set_save_file_data_callback(receive, *file);
    exported, error := export_image(image, "pack:/corner.png");
    require(exported && file.path == "pack:/corner.png", "the write callback received \"%\": %", file.path, error);
    file.accepts = false;
    exported, error = export_image(image, "pack:/corner.png");
    require(!exported && error, "a declined write reported success");
    set_save_file_data_callback(null);

    set_load_file_data_callback(supply, *file);
    loaded, load_error := load_image("pack:/corner.png");
    require(!load_error, "the read callback did not supply the image: %", load_error);
    expect_bytes("image from the read callback", loaded.data, CORNERS_RGB);
    unload_image(loaded);
    raw := load_image_raw("pack:/corner.png", 4, 2, .UNCOMPRESSED_GRAYSCALE);
    expect_bytes("raw image from the read callback", raw.data, array_view(file.bytes, 0, 8));
    unload_image(raw);
    declined, declined_error := load_image("pack:/other.png");
    require(!declined.data.data && declined_error, "a declined read gave an image");
    set_load_file_data_callback(null);
    print("Callbacks\n");
}

cost_of_picture :: (bytes: [] u8, file_type: string) -> cost: s64, error: string {
    allowance: mrknlib.Allowance;
    image, error := mrknlib.decode_picture(*allowance, bytes, file_type);
    unload_image(image);
    return mrknlib.MOST_PICTURE_BYTES - allowance.picture_bytes, error;
}

expect_refusal_before_decoding :: (name: string, bytes: [] u8, file_type: string) {
    cost, error := cost_of_picture(bytes, file_type);
    require(!error, "%: %", name, error);
    allowance := mrknlib.Allowance.{picture_bytes = cost - 1};
    largest_request = 0;
    image, refusal := mrknlib.decode_picture(*allowance, bytes, file_type);
    require(contains(refusal, "4 GiB") && !image.data, "% with room for one byte less than it costs gives the error \"%\"", name, refusal);
    require(!largest_request, "% asks for % bytes before it is refused", name, largest_request);
}

check_cost_of_pictures :: () {
    Damage :: struct { sample: string; reason: string; }
    FOUND_WHILE_DECODING :: Damage.[
        .{"png rgba", "Could not decode the PNG data"}, .{"gif frame past the edge", "Could not decode the GIF data"},
        .{"tga rgb with runs", "The last TGA run is longer"}, .{"tga palette", "outside the palette"},
        .{"psd rgb with runs", "PSD data does not fit"}, .{"pic rgb with mixed runs", "PIC data does not fit"},
        .{"hdr with runs", "HDR data does not fit"},
    ];
    for damage: FOUND_WHILE_DECODING {
        sample := sample_named(damage.sample);
        bytes := from_hex(sample.bytes,, temp);
        healthy, error := cost_of_picture(bytes, sample.file_type);
        require(!error && healthy >= bytes.count + sample.pixels.count / 2 / sample.frames, "% costs % and gives the error \"%\"", sample.name, healthy, error);
        found := false;
        for < byte: bytes {
            bytes[it_index] = ~byte;
            damaged, reason := cost_of_picture(bytes, sample.file_type);
            bytes[it_index] = byte;
            if !contains(reason, damage.reason) continue;
            require(damaged == healthy, "% costs % and % with byte % damaged", sample.name, healthy, damaged, it_index);
            found = true;
            break;
        }
        require(found, "no damage of % gives the error \"%\"", sample.name, damage.reason);
    }
    for IMAGE_SAMPLES expect_refusal_before_decoding(it.name, from_hex(it.bytes,, temp), it.file_type);
    large_frame := gif_of_large_frames(1000, 1000, 1);
    cost := cost_of_picture(large_frame, "gif");
    require(cost == large_frame.count + 1000 * 1000 * size_of(Color), "a GIF of one pixel with a frame of a million costs %", cost);
    Scans :: struct { count: s64; times_the_pixels: s64; }
    for Scans.[.{1, 1}, .{24, 1}, .{25, 2}, .{100, 5}] {
        jpeg := jpeg_of_scans(it.count);
        cost = cost_of_picture(jpeg, "jpg");
        require(cost == jpeg.count + it.times_the_pixels * 64 * 8, "a JPEG of 64 by 8 gray pixels with % scans costs %", it.count, cost);
        expect_refusal_before_decoding(tprint("a JPEG with % scans", it.count), jpeg, "jpg");
    }
    print("Cost of pictures\n");
}

main :: () {
    original := context.allocator;
    context.allocator = .{count_allocations, *original};
    Raylib.SetTraceLogLevel(Raylib.LOG_NONE);
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-images-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    before_exit = remove_folder;
    before := live_allocations;

    check_animation_owner(cast([] u8) "P6\n1 1\n255\nABC", "ppm", 1);
    check_animation_owner(from_hex(sample_named("gif kept frames").bytes,, temp), "gif", 3);
    check_samples();
    check_every_damage();
    check_gif_limits();
    check_jpeg_scans();
    check_cost_of_pictures();
    check_hostile_sizes();
    check_first_requests();
    check_budgets_for_samples();
    check_budgets_for_large_images();
    check_types();
    check_encoded_corners();
    check_lossless_encoders();
    check_levels_and_raw_bytes();
    check_files();
    check_raw_files();
    check_callbacks();

    require(live_allocations == before, "% allocations are left", live_allocations - before);
    remove_folder();
    print("PASS image files\n");
}
