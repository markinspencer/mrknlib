#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "image_samples/checks.jai";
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

expect_refused :: (name: string, bytes: [] u8, file_type: string, reason: string) {
    before := live_allocations;
    largest_request = 0;
    image, error := decode_image(bytes, file_type);
    expect_error(name, error, reason);
    require(!image.pixels.data && live_allocations == before, "% left memory behind", name);
    require(largest_request < 1 << 20, "% allocated % bytes before it failed", name, largest_request);
}

raylib_image :: (image: Image) -> Raylib.Image {
    return .{image.pixels.data, image.width, image.height, image.mip_levels, xx image.format};
}

raylib_decode :: (bytes: [] u8, file_type: string) -> Raylib.Image {
    return Raylib.LoadImageFromMemory(temp_c_string(tprint(".%", file_type)), bytes.data, cast(s32) bytes.count);
}

raylib_pixels :: (image: Raylib.Image) -> [] u8 {
    format: Pixel_Format = xx image.format;
    stores_every_level := bytes_per_pixel(format) != 0;
    return .{pixel_data_size(image.width, image.height, format, ifx stores_every_level then image.mipmaps else 1), image.data};
}

compare_with_raylib :: (sample: Image_Sample) {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    image := decode_image(bytes, sample.file_type);
    defer release_image(*image);
    reference := raylib_decode(bytes, sample.file_type);
    defer Raylib.UnloadImage(reference);

    require(reference.data != null, "raylib did not decode %", sample.name);
    require(reference.width == image.width && reference.height == image.height && reference.format == xx image.format
        && reference.mipmaps == image.mip_levels,
        "% is % by % % and raylib gives % by % %", sample.name, image.width, image.height, image.format,
        reference.width, reference.height, reference.format);
    worst := largest_difference(raylib_pixels(reference), image.pixels);
    require(worst <= sample.tolerance, "% differs from raylib by %", sample.name, worst);
}

compare_animation_with_raylib :: (sample: Image_Sample) {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    animation := decode_image_animation(bytes, sample.file_type);
    defer release_image_animation(*animation);
    count: s32;
    reference := Raylib.LoadImageAnimFromMemory(temp_c_string(tprint(".%", sample.file_type)), bytes.data, cast(s32) bytes.count, *count);
    defer Raylib.UnloadImage(reference);
    require(count == animation.frames.count, "% has % frames and raylib gives %", sample.name, animation.frames.count, count);
    frame := reference;
    for animation.frames {
        worst := largest_difference(raylib_pixels(frame), it.pixels);
        require(worst <= sample.tolerance, "% frame % differs from raylib by %", sample.name, it_index, worst);
        frame.data += it.pixels.count;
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
    bytes := from_hex(hex);
    patch := from_hex(change);
    for patch bytes[at + it_index] = it;
    return bytes;
}

sample_named :: (name: string) -> Image_Sample {
    for IMAGE_SAMPLES if it.name == name return it;
    require(false, "there is no sample %", name);
    return .{};
}

check_hostile_sizes :: () {
    push_allocator(temp);
    png := sample_named("png rgba").bytes;
    expect_refused("huge PNG", with_bytes(png, 16, "7fffffff7fffffff080600000014c90b66"), "png", "PNG");
    expect_refused("PNG above the limit", with_bytes(png, 16, "00009c4000009c400806000000510c0e05"), "png", "2147483647");
    expect_refused("PNG without enough data", with_bytes(png, 16, "00004e2000004e200806000000e3704639"), "png", "too short");
    qoi := sample_named("qoi rgba").bytes;
    expect_refused("huge QOI", with_bytes(qoi, 4, "ffffffffffffffff"), "qoi", "QOI");
    expect_refused("long QOI", with_bytes(qoi, 4, "0000400000004000"), "qoi", "QOI");
    bmp := sample_named("bmp 24 bit").bytes;
    expect_refused("huge BMP", with_bytes(bmp, 18, "ffffff7fffffff7f"), "bmp", "BMP");
    expect_refused("lowest BMP height", with_bytes(bmp, 18, "0900000000000080"), "bmp", "BMP");
    expect_refused("tall BMP", with_bytes(bmp, 18, "0010000000100000"), "bmp", "BMP");
    expect_refused("run-length encoded BMP", with_bytes(sample_named("bmp palette 8 bit").bytes, 30, "01000000"), "bmp",
        "Run-length encoded");
    gif := sample_named("gif kept frames").bytes;
    expect_refused("huge GIF", with_bytes(gif, 6, "ffffffff"), "gif", "2147483647");
    expect_refused("empty GIF", with_bytes(gif, 6, "00000000"), "gif", "width and height");
    first_frame := find_index_from_left(gif, "2c00000000040003") / 2;
    expect_refused("huge GIF frame", with_bytes(gif, first_frame + 5, "ffffffff"), "gif", "too short");
    expect_refused("GIF without frames", from_hex(tprint("%%", slice(gif, 0, 25 * 2), "3b")), "gif", "no frames");
    before := live_allocations;
    largest_request = 0;
    animation, animation_error := decode_image_animation(with_bytes(gif, 6, "0050a050"), "gif");
    expect_error("GIF frames above the limit", animation_error, "at most 2147483647");
    require(!animation.frames.data && live_allocations == before && largest_request < 1 << 20, "GIF frames above the limit used memory");
    tga := sample_named("tga rgb").bytes;
    expect_refused("huge TGA", with_bytes(tga, 12, "ffffffff"), "tga", "2147483647");
    expect_refused("long TGA", with_bytes(tga, 12, "00400040"), "tga", "cut short");
    expect_refused("long TGA with runs", with_bytes(sample_named("tga rgb with runs").bytes, 12, "00400040"), "tga", "cut short");
    expect_refused("TGA index outside the palette", with_bytes(sample_named("tga palette").bytes, 5, "0300"), "tga", "outside the palette");
    expect_refused("interleaved TGA", with_bytes(tga, 17, "40"), "tga", "Interleaved");
    expect_refused("TGA without a type", from_hex(tga), "", "do not start like");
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
    cube, cube_error := decode_image(with_bytes(dds, 112, "00fe0000"), "dds");
    require(!cube_error && cube.width == 6, "the first face of a DDS cube did not decode: %", cube_error);
    masks := decode_image(with_bytes(sample_named("bmp 16 bit 565").bytes, 54, "ffffffffffffffffffffffff"), "bmp");
    require(!masks.pixels.data, "a BMP with 32-bit masks for 16-bit pixels gave an image");
    jpeg := sample_named("jpeg gray");
    frame := find_index_from_left(jpeg.bytes, "ffc0000b08") / 2;
    expect_refused("huge JPEG", with_bytes(jpeg.bytes, frame + 5, "ffffffff"), "jpg", "JPEG");
    expect_refused("JPEG without enough data", with_bytes(jpeg.bytes, frame + 5, "40004000"), "jpg", "too short");
    expect_refused("huge PGM", cast([] u8) "P5 999999999 999999999 255\n0", "pgm", "PNM");
    expect_refused("long PGM", cast([] u8) "P2 40000 40000 255\n0", "pgm", "PNM");
    expect_refused("overflowing PGM", cast([] u8) "P5 99999999999999999999 1 255\n0", "pgm", "PNM");
    print("Hostile sizes\n");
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
            animation, error := decode_image_animation(bytes, sample.file_type);
            if !error {
                require(animation.frames.count == sample.frames, "% in % bytes has % frames", sample.name, limit, animation.frames.count);
                release_image_animation(*animation);
                require(budget.used == 0, "% leaked % bytes", sample.name, budget.used);
                break;
            }
            require(!animation.frames.data && budget.used == 0, "% kept % bytes of %", sample.name, budget.used, limit);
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
    for format: Pixel_Format.[.GRAY8, .RGBA8, .RGB32F] {
        image := noise_image(WIDTH, HEIGHT, format);
        defer release_image(*image);
        for file_type: string.["png", "bmp", "qoi", "tga", "jpg", "raw"] {
            whole, whole_error := encode_image(image, file_type);
            defer array_free(whole);
            require(!whole_error, "% did not encode as %", format, file_type);
            has_encoded, has_decoded := false;
            limit := 0;
            while !has_encoded || !has_decoded {
                budget := Memory_Budget.{context.allocator, limit, 0};
                push_allocator(spend_budget, *budget);
                bytes, error := encode_image(image, file_type);
                require((bytes.data != null) == !error && (!error || contains(error, "memory")), "% as % in % bytes: %", format, file_type, limit, error);
                if bytes {
                    has_encoded = true;
                    require(cast(string) bytes == cast(string) whole, "% as % differs in % bytes", format, file_type, limit);
                }
                array_free(bytes);

                decoded, decode_error := decode_image(whole, file_type);
                has_decoded = has_decoded || file_type == "raw" || !decode_error;
                require(!decode_error || file_type == "raw" || contains(decode_error, "memory"), "a % of % in % bytes: %", file_type, format, limit, decode_error);
                release_image(*decoded);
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
        image, error := decode_image(png, file_type);
        require(!error && image.format == .RGBA8, "a PNG with the type \"%\" gave %", file_type, error);
        release_image(*image);
    }
    expect_refused("no bytes", .[], "png", "no bytes");
    expect_refused("text", cast([] u8) "not an image", "png", "do not start like");
    expect_refused("text without a type", cast([] u8) "not an image", "", "do not start like");
    print("Types\n");
}

corners :: (format: Pixel_Format) -> Image {
    image, error := image_from_pixels(3, 2, .{24, cast(*u8) MASK_CORNERS.data});
    converted, convert_error := convert_image(*image, format);
    require(!error && converted, "the fixture could not make % pixels: % %", format, error, convert_error);
    return image;
}

expected_corners :: (format: Pixel_Format) -> [] u8, Pixel_Format {
    if format == {
        case .GRAY8;       return CORNERS_GRAY, .GRAY8;
        case .GRAY16F;     return CORNERS_GRAY, .GRAY8;
        case .GRAY32F;     return CORNERS_GRAY, .GRAY8;
        case .GRAY_ALPHA8; return CORNERS_GRAY_ALPHA, .GRAY_ALPHA8;
        case .RGB8;        return CORNERS_RGB, .RGB8;
        case .R5G6B5;      return CORNERS_RGB, .RGB8;
        case .RGB16F;      return CORNERS_RGB, .RGB8;
        case .RGB32F;      return CORNERS_RGB, .RGB8;
    }
    return CORNERS_RGBA, .RGBA8;
}

check_encoded_corners :: () {
    for format: Pixel_Format.GRAY8..Pixel_Format.RGBA16F {
        image := corners(format);
        defer release_image(*image);
        pixels, pixel_format := expected_corners(format);

        bytes, error := encode_image(image, "png");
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

noise_image :: (width: s32, height: s32, format: Pixel_Format) -> Image {
    image := create_image(width, height, format = format);
    seed: u32 = 12345;
    for * image.pixels {
        seed = seed * 1664525 + 1013904223;
        flat_area := it_index % 97 > 40;
        it.* = ifx flat_area then cast(u8) (it_index / 97 % 7) else cast,trunc(u8) (seed >> 27);
    }
    return image;
}

check_lossless_encoders :: () {
    for format: Pixel_Format.[.GRAY8, .GRAY_ALPHA8, .RGB8, .RGBA8] {
        image := noise_image(67, 41, format);
        defer release_image(*image);
        for file_type: string.["png", ".BMP", "qoi"] {
            bytes, error := encode_image(image, file_type);
            require(!error, "% did not encode as %: %", format, file_type, error);
            decoded := raylib_decode(bytes, to_lower_copy(trim_left(file_type, "."),, temp));
            defer Raylib.UnloadImage(decoded);
            defer array_free(bytes);
            require(decoded.data != null, "raylib did not read a % of %", file_type, format);

            wanted := copy_image(image);
            defer release_image(*wanted);
            has_color_only := file_type != "png";
            if has_color_only && format == .GRAY8 convert_image(*wanted, .RGB8);
            if has_color_only && format == .GRAY_ALPHA8 convert_image(*wanted, .RGBA8);
            require(decoded.width == 67 && decoded.height == 41 && decoded.format == xx wanted.format,
                "raylib reads the % of % as % by % %", file_type, format, decoded.width, decoded.height, decoded.format);
            expect_bytes(tprint("% of %", file_type, format), raylib_pixels(decoded), wanted.pixels);
        }
    }
    print("PNG, BMP and QOI from noise\n");
}

check_levels_and_raw_bytes :: () {
    pixels: [15 + 2 + 1] u8;
    for * pixels it.* = cast(u8) (it_index * 9);
    image := image_from_pixels(5, 3, pixels, .GRAY8, 3);
    defer release_image(*image);

    raw := encode_image(image, "raw");
    expect_bytes("raw bytes of the first level", raw, array_view(pixels, 0, 15));
    array_free(raw);
    png := encode_image(image, "png");
    decoded := raylib_decode(png, "png");
    expect_bytes("PNG of the first level", raylib_pixels(decoded), array_view(pixels, 0, 15));
    Raylib.UnloadImage(decoded);
    array_free(png);

    blocks := image_from_pixels(5, 3, array_view(pixels, 0, 16), .DXT1_RGB);
    defer release_image(*blocks);
    raw = encode_image(blocks, "raw");
    expect_bytes("raw blocks", raw, array_view(pixels, 0, 16));
    array_free(raw);
    for file_type: string.["png", "bmp", "qoi"] {
        bytes, error := encode_image(blocks, file_type);
        require(!bytes.data, "compressed pixels were written as %", file_type);
        expect_error("compressed pixels", error, "Compressed pixels");
    }
    for file_type: string.["", ".", "gif", "txt", "png "] {
        bytes, error := encode_image(image, file_type);
        require(!bytes.data, "the type \"%\" gave bytes", file_type);
        expect_error("an unknown type", error, "Cannot write");
    }
    bytes, error := encode_image(.{}, "png");
    require(!bytes.data && error, "an empty image was encoded");
    print("Levels and raw bytes\n");
}

place :: (name: string, content: [] u8) {
    require(File.write_entire_file(in_folder(name), content.data, content.count), "the fixture could not write %", name);
}

check_files :: () {
    image := corners(.RGBA8);
    defer release_image(*image);

    for name: string.[NON_ASCII_NAME, "UPPER.PNG", "picture.bmp", "picture.qoi", "a.b.png"] {
        path := in_folder(name);
        exported, error := export_image(path, image);
        require(exported && !error, "% was not exported: %", name, error);
        written, readable := File.read_entire_file(path);
        require(readable, "% is not on the disk", name);
        reference := raylib_decode(cast([] u8) written, to_lower_copy(slice(name, name.count - 3, 3),, temp));
        expect_bytes(tprint("raylib load of %", name), raylib_pixels(reference), CORNERS_RGBA);
        free(written);
        Raylib.UnloadImage(reference);
        loaded, load_error := load_image(path);
        require(!load_error && loaded.width == 3 && loaded.height == 2 && loaded.format == .RGBA8, "% did not load: %", name, load_error);
        expect_bytes(name, loaded.pixels, CORNERS_RGBA);
        release_image(*loaded);
    }

    png := encode_image(image, "png");
    defer array_free(png);
    place("really a png.jpg", png);
    loaded, load_error := load_image(in_folder("really a png.jpg"));
    require(!load_error && loaded.width == 3, "a PNG named .jpg did not load: %", load_error);
    release_image(*loaded);

    moving := sample_named("gif kept frames");
    gif := from_hex(moving.bytes);
    defer array_free(gif);
    place("moving.gif", gif);
    animation, animation_error := load_image_animation(in_folder("moving.gif"));
    require(!animation_error && animation.frames.count == 3 && animation.frames[2].width == 4, "an animation did not load: %", animation_error);
    release_image_animation(*animation);
    animation, animation_error = load_image_animation(in_folder("UPPER.PNG"));
    require(!animation_error && animation.frames.count == 1 && animation.delays[0] == 0, "a still file has % frames", animation.frames.count);
    expect_bytes("a still file as an animation", animation.frames[0].pixels, CORNERS_RGBA);
    release_image_animation(*animation);

    place("empty.png", .[]);
    place("notes.txt", cast([] u8) "hello");
    place("cut.png", array_view(png, 0, png.count - 1));
    for Failure.[.{"missing.png", "Could not read"}, .{"empty.png", "no bytes"}, .{"notes.txt", "do not start like"},
        .{"cut.png", "PNG"}, .{"", "Could not read"}, .{"zero\0byte.png", "Could not read"}] {
        failed, error := load_image(in_folder(it.name));
        require(!failed.pixels.data, "\"%\" gave an image", it.name);
        expect_error(it.name, error, it.reason);
    }
    animation, animation_error = load_image_animation(in_folder("missing.gif"));
    require(!animation.frames.data, "a missing file gave an animation");
    expect_error("a missing animation", animation_error, "Could not read");
    _, named := load_image(in_folder("cut.png"));
    expect_error("a damaged file", named, "cut.png");

    for Failure.[.{"none", "Cannot write"}, .{"picture.gif", "Cannot write"}, .{"missing folder/picture.png", "Could not write"},
        .{"", "Cannot write"}] {
        exported, error := export_image(in_folder(it.name), image);
        require(!exported, "% was exported", it.name);
        expect_error(it.name, error, it.reason);
    }
    place("kept.png", png);
    exported := export_image(in_folder("kept.png"), .{});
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
    image, error := load_raw_image(path, 2, 3, .GRAY_ALPHA8, 3);
    require(!error && image.width == 2 && image.height == 3 && image.format == .GRAY_ALPHA8, "raw file: % %", image, error);
    expect_bytes("raw file after a header of 3 bytes", image.pixels, u8.[1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 99]);
    release_image(*image);

    reference := Raylib.LoadImageRaw(temp_c_string(path), 2, 2, 2, 3);
    image = load_raw_image(path, 2, 2, .GRAY_ALPHA8, 3);
    expect_bytes("raw file against raylib", image.pixels, raylib_pixels(reference));
    Raylib.UnloadImage(reference);
    release_image(*image);
    image, error = load_raw_image(path, 4, 4, .DXT1_RGB);
    expect_bytes("raw blocks", image.pixels, u8.[9, 9, 9, 1, 2, 3, 4, 5]);
    release_image(*image);

    attempt :: (width: s32, height: s32, header_size: s64, reason: string) {
        image, error := load_raw_image(in_folder("raw.bin"), width, height, .GRAY_ALPHA8, header_size);
        require(!image.pixels.data, "a % by % raw image after % bytes was loaded", width, height, header_size);
        expect_error("raw file", error, reason);
    }
    attempt(2, 3, 4, "need more");
    attempt(2, 4, 0, "need more");
    attempt(2, 2, S64_MAX, "need more");
    attempt(2, 2, -1, "header size");
    attempt(0, 2, 0, "width and height");
    attempt(-2, 2, 0, "width and height");
    attempt(65536, 65536, 0, "2147483647");
    missing, missing_error := load_raw_image(in_folder("missing.bin"), 1, 1, .GRAY8);
    require(!missing.pixels.data, "a missing raw file was loaded");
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
    image := corners(.RGB8);
    defer release_image(*image);
    file: Virtual_File;
    set_write_file_callback(receive, *file);
    exported, error := export_image("pack:/corner.png", image);
    require(exported && file.path == "pack:/corner.png", "the write callback received \"%\": %", file.path, error);
    file.accepts = false;
    exported, error = export_image("pack:/corner.png", image);
    require(!exported && error, "a declined write reported success");
    set_write_file_callback(null);

    set_read_file_callback(supply, *file);
    loaded, load_error := load_image("pack:/corner.png");
    require(!load_error, "the read callback did not supply the image: %", load_error);
    expect_bytes("image from the read callback", loaded.pixels, CORNERS_RGB);
    release_image(*loaded);
    raw := load_raw_image("pack:/corner.png", 4, 2, .GRAY8);
    expect_bytes("raw image from the read callback", raw.pixels, array_view(file.bytes, 0, 8));
    release_image(*raw);
    declined, declined_error := load_image("pack:/other.png");
    require(!declined.pixels.data && declined_error, "a declined read gave an image");
    set_read_file_callback(null);
    print("Callbacks\n");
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

    check_samples();
    check_every_damage();
    check_hostile_sizes();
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
