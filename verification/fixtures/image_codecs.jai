#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
#load "image_samples/checks.jai";
Stb :: #import "stb_image";

OTHER_TYPES :: string.["png", "bmp", "qoi", "gif", "dds", "hdr", "pic"];
OTHER_IN_STB :: string.[
    "pnm gray text", "pnm color text", "jpeg color progressive", "jpeg gray progressive",
    "tga rgb from the right", "tga rgb with runs from the right", "tga rgba from the bottom right",
    "tga rgba with runs from the bottom right", "tga palette that starts at 3", "tga palette with runs that starts at 3",
    "psd rgb 16 bit with runs",
];

Decoded :: struct {
    width: s32;
    height: s32;
    channels: s32;
    pixels: [] u8;
}

stb_decode :: (bytes: [] u8) -> Decoded {
    decoded: Decoded;
    using decoded;
    pixels.data = Stb.stbi_load_from_memory(bytes.data, cast(s32) bytes.count, *width, *height, *channels, 0);
    if pixels.data pixels.count = cast(s64) width * height * channels;
    return decoded;
}

compare_with_stb :: (sample: Image_Sample) {
    bytes := from_hex(sample.bytes);
    defer array_free(bytes);
    image := load_image_from_memory(sample.file_type, bytes);
    defer unload_image(image);
    reference := stb_decode(bytes);
    defer Stb.stbi_image_free(reference.pixels.data);

    require(reference.pixels.data != null, "stb did not decode %: %", sample.name, to_string(Stb.stbi_failure_reason()));
    require(reference.width == image.width && reference.height == image.height && reference.pixels.count == image.data.count,
        "% is % by % % and stb gives % by % with % channels", sample.name, image.width, image.height, image.format,
        reference.width, reference.height, reference.channels);
    worst := largest_difference(image.data, reference.pixels);
    require(worst <= sample.tolerance, "% differs from stb by %", sample.name, worst);
}

check_samples :: () {
    compared := 0;
    for IMAGE_SAMPLES {
        if array_find(OTHER_TYPES, it.file_type) || array_find(OTHER_IN_STB, it.name) continue;
        compare_with_stb(it);
        compared += 1;
    }
    print("% samples compared with stb\n", compared);
}

Picture :: enum {
    SMOOTH;
    NOISE;
    CHECKS;
}

paint :: (picture: Picture, x: s32, y: s32, seed: *u32) -> Color {
    if picture == {
        case .SMOOTH;
            return .{cast(u8) (20 + x * 2), cast(u8) (240 - y * 5), cast(u8) (40 + x + y), cast(u8) (255 - x)};
        case .CHECKS;
            return ifx (x + y) & 1 then YELLOW else BLACK;
    }
    seed.* = seed.* * 1664525 + 1013904223;
    return .{cast,trunc(u8) (seed.* >> 24), cast,trunc(u8) (seed.* >> 16), cast,trunc(u8) (seed.* >> 8), 255};
}

painted_image :: (picture: Picture, width: s32, height: s32, format: PixelFormat) -> Image {
    image := gen_image_color(width, height, BLANK);
    image_format(*image, format);
    seed: u32 = 7;
    for y: 0..height-1 for x: 0..width-1 {
        set_pixel_color(array_view(image_row(image, y), x * bytes_per_pixel(format)), paint(picture, x, y, *seed), format);
    }
    return image;
}

mean_difference :: (a: [] u8, b: [] u8) -> float64 {
    total: s64;
    for a total += abs(cast(s64) it - b[it_index]);
    return total / cast(float64) a.count;
}

check_jpeg_encoder :: () {
    Limit :: struct { picture: Picture; most: s64; mean: float64; }
    for limit: Limit.[.{.SMOOTH, 4, 1}, .{.NOISE, 40, 7}, .{.CHECKS, 30, 3}] {
        for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R32G32B32] {
            image := painted_image(limit.picture, 83, 37, format);
            defer unload_image(image);
            bytes, error := export_image_to_memory(image, "jpg");
            defer array_free(bytes);
            require(!error, "% did not encode as JPEG: %", format, error);
            decoded := stb_decode(bytes);
            defer Stb.stbi_image_free(decoded.pixels.data);
            is_gray := format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_GRAY_ALPHA;
            require(decoded.width == 83 && decoded.height == 37 && decoded.channels == ifx is_gray then 1 else 3,
                "stb reads the JPEG of % as % by % with % channels", format, decoded.width, decoded.height, decoded.channels);
            image_format(*image, ifx is_gray then PixelFormat.UNCOMPRESSED_GRAYSCALE else .UNCOMPRESSED_R8G8B8);
            most := largest_difference(decoded.pixels, image.data);
            mean := mean_difference(decoded.pixels, image.data);
            require(most <= limit.most && mean <= limit.mean, "the JPEG of % % is off by % and % on average",
                limit.picture, format, most, mean);
        }
    }
    print("JPEG encoder\n");
}

check_tga_encoder :: () {
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8] {
        image := painted_image(.NOISE, 13, 7, format);
        defer unload_image(image);
        bytes, error := export_image_to_memory(image, "tga");
        defer array_free(bytes);
        require(!error, "% did not encode as TGA: %", format, error);
        decoded := stb_decode(bytes);
        defer Stb.stbi_image_free(decoded.pixels.data);
        require(decoded.width == 13 && decoded.height == 7 && decoded.channels == bytes_per_pixel(format),
            "stb reads the TGA of % as % by % with % channels", format, decoded.width, decoded.height, decoded.channels);
        require(largest_difference(decoded.pixels, image.data) == 0, "the TGA of % has other pixels", format);
    }
    print("TGA encoder\n");
}

check_edge_limits :: () {
    for file_type: string.["jpg", "tga"] {
        for long: s32.[65535, 65536] {
            image := gen_image_color(long, 1, SKYBLUE);
            image_format(*image, .UNCOMPRESSED_R8G8B8);
            defer unload_image(image);
            bytes, error := export_image_to_memory(image, file_type);
            defer array_free(bytes);
            require((long == 65535) == (error == ""), "% pixels in a % file gave \"%\"", long, file_type, error);
            if error continue;
            decoded := stb_decode(bytes);
            require(decoded.width == 65535 && decoded.height == 1, "a % file with 65535 pixels has %", file_type, decoded.width);
            Stb.stbi_image_free(decoded.pixels.data);
        }
    }
    print("Edge limits\n");
}

main :: () {
    original := context.allocator;
    context.allocator = .{count_allocations, *original};
    check_samples();
    check_jpeg_encoder();
    check_tga_encoder();
    check_edge_limits();
    require(live_allocations == 0, "% allocations are left", live_allocations);
    print("PASS image codecs\n");
}
