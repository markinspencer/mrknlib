#import "Basic";
#import "Math";
#import "String";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

Tracker :: struct {
    original: Allocator;
    live: s64;
    requests: s64;
    refuse: bool;
    refused_request: s64;
}

Pair :: struct {
    format: PixelFormat;
    channels: s64;
}

UNCOMPRESSED :: Pair.[
    .{.UNCOMPRESSED_GRAYSCALE, 1}, .{.UNCOMPRESSED_GRAY_ALPHA, 2}, .{.UNCOMPRESSED_R5G6B5, 1}, .{.UNCOMPRESSED_R8G8B8, 3}, .{.UNCOMPRESSED_R5G5B5A1, 1}, .{.UNCOMPRESSED_R4G4B4A4, 1}, .{.UNCOMPRESSED_R8G8B8A8, 4},
    .{.UNCOMPRESSED_R32, 1}, .{.UNCOMPRESSED_R32G32B32, 3}, .{.UNCOMPRESSED_R32G32B32A32, 4}, .{.UNCOMPRESSED_R16, 1}, .{.UNCOMPRESSED_R16G16B16, 3}, .{.UNCOMPRESSED_R16G16B16A16, 4},
];

CORNERS :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 128}, .{0, 0, 255, 0},
    .{51, 102, 204, 51}, .{0, 0, 0, 255}, .{255, 255, 255, 50},
];

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

expect_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(cast(string) actual == cast(string) expected, "% expected %, got %", name, expected, actual);
}

expect_colors :: (name: string, actual: [] Color, expected: [] Color) {
    require(actual.count == expected.count, "% has % colors instead of %", name, actual.count, expected.count);
    for actual require(it == expected[it_index], "% color % is % instead of %", name, it_index, it, expected[it_index]);
}

color_bytes :: (colors: [] Color) -> [] u8 {
    return .{colors.count * 4, cast(*u8) colors.data};
}

track :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    tracker := cast(*Tracker) data;
    if mode == .ALLOCATE || mode == .RESIZE {
        tracker.requests += 1;
        if tracker.refuse || tracker.requests == tracker.refused_request return null;
    }
    makes_memory := mode == .ALLOCATE || (mode == .RESIZE && !old_memory);
    if makes_memory tracker.live += 1;
    if mode == .FREE && old_memory tracker.live -= 1;
    return tracker.original.proc(mode, size, old_size, old_memory, tracker.original.data);
}

image_of :: (width: s32, height: s32, pixels: [] u8, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8, mip_levels: s32 = 1) -> Image {
    image, error := image_from_pixels(width, height, pixels, format, mip_levels);
    require(!error, "% by % % image failed: %", width, height, format, error);
    return image;
}

convert :: (image: *Image, format: PixelFormat) {
    from := image.format;
    ok, error := convert_image(image, format);
    require(ok && !error && image.format == format, "% to % failed: %", from, format, error);
    require(image_is_valid(image.*), "% to % left an invalid image", from, format);
}

same_image :: (a: Image, b: Image) -> bool {
    return a.width == b.width && a.height == b.height && a.format == b.format && a.mip_levels == b.mip_levels &&
        a.pixels.data == b.pixels.data && a.pixels.count == b.pixels.count && a.allocator.data == b.allocator.data;
}

check_creation :: () {
    image, error := create_image(3, 2, .{1, 2, 3, 4});
    require(!error && image.width == 3 && image.height == 2 && image.format == .UNCOMPRESSED_R8G8B8A8 && image.mip_levels == 1,
        "create_image gave % %", image, error);
    expect_bytes("filled image", image.pixels, u8.[1, 2, 3, 4, 1, 2, 3, 4, 1, 2, 3, 4, 1, 2, 3, 4, 1, 2, 3, 4, 1, 2, 3, 4]);
    reference := Raylib.GenImageColor(3, 2, .{1, 2, 3, 4});
    expect_bytes("GenImageColor", image.pixels, .{24, cast(*u8) reference.data});
    Raylib.UnloadImage(reference);
    release_image(*image);

    image, error = create_image(5, 3, .{255, 0, 0, 255}, .UNCOMPRESSED_R5G6B5, 3);
    require(!error && image.pixels.count == 36, "filled mip levels take % bytes %", image.pixels.count, error);
    for image.pixels require(it == ifx it_index % 2 then cast(u8) 0xf8 else 0, "filled byte % is %", it_index, it);
    release_image(*image);

    image, error = create_image(2, 1);
    expect_bytes("default color", image.pixels, u8.[0, 0, 0, 0, 0, 0, 0, 0]);
    release_image(*image);
    print("Creation\n");
}

check_ownership :: () {
    maker, user := Tracker.{original = context.allocator}, Tracker.{original = context.allocator};
    image, copy: Image;
    {
        push_allocator(track, *maker);
        image = image_of(3, 2, color_bytes(CORNERS));
        copy = copy_image(image);
    }
    require(maker.live == 2, "making and copying an image left % allocations", maker.live);
    {
        push_allocator(track, *user);
        convert(*image, .UNCOMPRESSED_R32G32B32);
        require(maker.live == 2 && user.requests == 0, "an edit used the caller's allocator");
        expect_bytes("copy after editing its source", copy.pixels, color_bytes(CORNERS));
        larger, error := create_replacement(image, 7, 5, .UNCOMPRESSED_R16, 3);
        require(!error && larger.width == 7 && larger.height == 5 && larger.format == .UNCOMPRESSED_R16 && larger.mip_levels == 3,
            "a replacement is % %", larger, error);
        for larger.pixels require(it == 0, "a replacement starts with byte %", it);
        require(maker.live == 3 && user.requests == 0, "a replacement used the caller's allocator");
        release_image(*larger);
        copy.pixels[0] = 7;
        require(read_pixel(image, 0, 0) == RED_CORNER, "editing the copy changed its source");
        release_image(*image);
        require(maker.live == 1, "release left % allocations", maker.live);
        require(same_image(image, .{}), "release did not reset the image: %", image);
        release_image(*image);
        require(maker.live == 1 && user.live == 0, "a second release freed something");
        release_image(*copy);
    }
    require(maker.live == 0 && user.live == 0 && user.requests == 0, "% and % allocations are left", maker.live, user.live);

    empty: Image;
    release_image(*empty);
    print("Ownership\n");
}

RED_CORNER :: Color.{255, 0, 0, 255};

check_allocation_counts :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    image := image_of(3, 2, color_bytes(CORNERS));
    for UNCOMPRESSED convert(*image, it.format);
    convert(*image, .UNCOMPRESSED_R8G8B8A8);
    require(tracker.live == 1, "conversions left % allocations", tracker.live);
    red := image_from_channel(image, .RED);
    colors := image_colors(image);
    palette := image_palette(image, 16);
    require(tracker.live == 4, "a channel, a color array and a palette left % allocations", tracker.live);
    release_image(*red);
    array_free(colors);
    array_free(palette);
    release_image(*image);
    require(tracker.live == 0, "% allocations are left", tracker.live);
    print("Allocation counts\n");
}

expect_error :: (name: string, image: Image, error: string) {
    require(error.count > 0, "% gave no error", name);
    require(same_image(image, .{}), "% gave an image with its error", name);
}

check_failed_allocations :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    image := image_of(3, 2, color_bytes(CORNERS));
    before := image;
    tracker.refuse = true;
    ok, error := convert_image(*image, .UNCOMPRESSED_GRAYSCALE);
    require(!ok && error.count > 0 && same_image(image, before), "a refused conversion changed the image");
    expect_bytes("image after a refused conversion", image.pixels, color_bytes(CORNERS));

    failed: Image;
    failed, error = copy_image(image);
    expect_error("a refused copy", failed, error);
    failed, error = create_image(3, 2, RED);
    expect_error("a refused creation", failed, error);
    failed, error = image_from_channel(image, .RED);
    expect_error("a refused channel", failed, error);
    colors: [] Color;
    colors, error = image_colors(image);
    require(!colors && error.count > 0, "a refused color array gave % colors", colors.count);
    tracker.refuse = false;
    release_image(*image);
    require(tracker.live == 0, "% allocations are left after refusals", tracker.live);
    print("Failed allocations\n");
}

check_palette_allocations :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    image := create_image(100, 3);
    colors: [] Color = .{300, cast(*Color) image.pixels.data};
    for * colors it.* = .{cast,trunc(u8) it_index, cast(u8) (it_index / 256), 9, 255};

    refusals := 0;
    while true {
        before := tracker.live;
        tracker.requests = 0;
        tracker.refused_request = refusals + 1;
        palette, complete, error := image_palette(image, 1000);
        tracker.refused_request = 0;
        if !error {
            require(complete && palette.count == 300, "the palette has % colors", palette.count);
            for palette require(it == colors[it_index], "palette color % is %", it_index, it);
            array_free(palette);
            break;
        }
        require(!palette && !complete, "refused allocation % gave % colors", refusals + 1, palette.count);
        require(tracker.live == before, "refused allocation % left % allocations", refusals + 1, tracker.live - before);
        refusals += 1;
    }
    require(refusals >= 3, "a palette made only % allocations", refusals);
    release_image(*image);
    require(tracker.live == 0, "% allocations are left after refused palettes", tracker.live);
    print("Refused palettes, % allocations\n", refusals);
}

expect_unusable :: (name: string, broken: Image) {
    image := broken;
    require(!image_is_valid(image), "% is valid", name);
    for format: PixelFormat.[.UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_R32G32B32] {
        ok, error := convert_image(*image, format);
        require(!ok && error.count > 0 && same_image(image, broken), "% was converted to %", name, format);
    }
    copy, copy_error := copy_image(image);
    expect_error(tprint("copy of %", name), copy, copy_error);
    replacement, replacement_error := create_replacement(image, 1, 1, .UNCOMPRESSED_R8G8B8A8);
    expect_error(tprint("replacement of %", name), replacement, replacement_error);
    channel, channel_error := image_from_channel(image, .ALPHA);
    expect_error(tprint("channel of %", name), channel, channel_error);
    colors, colors_error := image_colors(image);
    require(!colors && colors_error.count > 0, "% gave a color array", name);
    palette, complete, palette_error := image_palette(image, 4);
    require(!palette && !complete && palette_error.count > 0, "% gave a palette", name);
    level, level_ok := image_level(image, 0);
    require(!level_ok && same_image(level, .{}), "% gave a mip level", name);
    row, row_ok := image_row(image, 0);
    require(!row_ok && !row, "% gave a row", name);
    color, ok := read_pixel(image, 0, 0);
    require(!ok && color == BLANK, "% gave a pixel", name);
}

check_invalid_images :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    pixels: [24] u8;
    valid := Image.{width = 3, height = 2, pixels = pixels};
    require(image_is_valid(valid), "a complete image is invalid");

    expect_unusable("an empty image", .{});
    broken := valid; broken.width = 0; expect_unusable("a width of 0", broken);
    broken = valid; broken.height = -2; expect_unusable("a negative height", broken);
    broken = valid; broken.width = -3; broken.height = -2; expect_unusable("two negative edges", broken);
    broken = valid; broken.width = 2147483647; broken.height = 2147483647; expect_unusable("a huge size", broken);
    broken = valid; broken.format = xx 0; expect_unusable("format 0", broken);
    broken = valid; broken.format = xx 25; expect_unusable("format 25", broken);
    broken = valid; broken.format = .UNCOMPRESSED_R32G32B32A32; expect_unusable("too few pixels", broken);
    broken = valid; broken.format = .UNCOMPRESSED_R8G8B8; expect_unusable("too many pixels", broken);
    broken = valid; broken.mip_levels = 0; expect_unusable("no mip levels", broken);
    broken = valid; broken.mip_levels = 3; expect_unusable("too many mip levels", broken);
    broken = valid; broken.pixels.data = null; expect_unusable("no pixel memory", broken);

    image, error := create_image(0, 4, RED);
    expect_error("a width of 0", image, error);
    image, error = create_image(65536, 65536, RED);
    expect_error("a size above the limit", image, error);
    image, error = create_image(2147483647, 2147483647, RED, .UNCOMPRESSED_R32G32B32A32);
    expect_error("a size that overflows", image, error);
    image, error = create_image(4, 4, RED, xx 99);
    expect_error("format 99", image, error);
    image, error = create_image(4, 4, RED, mip_levels = 4);
    expect_error("a fourth level of 4 by 4", image, error);
    image, error = create_image(4, 4, RED, .COMPRESSED_DXT1_RGB);
    expect_error("a compressed fill", image, error);
    image, error = image_from_pixels(3, 2, array_view(pixels, 1));
    expect_error("one byte too few", image, error);
    image, error = image_from_pixels(2, 2, pixels);
    expect_error("too many bytes", image, error);
    require(tracker.requests == 0, "an invalid size reached the allocator");

    copy := copy_image(valid);
    for PixelFormat.[cast(PixelFormat) 0, cast(PixelFormat) -1, cast(PixelFormat) 25, .COMPRESSED_DXT1_RGB, .COMPRESSED_ASTC_8x8_RGBA] {
        ok: bool;
        before := copy;
        ok, error = convert_image(*copy, it);
        require(!ok && error.count > 0 && same_image(copy, before), "an image was converted to format %", cast(s32) it);
    }
    release_image(*copy);
    require(tracker.live == 0, "% allocations are left", tracker.live);
    print("Invalid images\n");
}

check_compressed_images :: () {
    block := u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];
    image := image_of(5, 3, block, .COMPRESSED_DXT1_RGB);
    defer release_image(*image);
    copy := copy_image(image);
    defer release_image(*copy);
    expect_bytes("compressed copy", copy.pixels, block);
    require(copy.pixels.data != image.pixels.data, "a compressed copy shares its bytes");

    ok, error := convert_image(*image, .UNCOMPRESSED_R8G8B8A8);
    require(!ok && error.count > 0 && image.format == .COMPRESSED_DXT1_RGB, "a compressed image was converted");
    expect_bytes("compressed image after a refused conversion", image.pixels, block);
    ok, error = convert_image(*image, .COMPRESSED_DXT1_RGB);
    require(ok && !error, "the same compressed format failed: %", error);

    color, color_ok := read_pixel(image, 0, 0);
    require(!color_ok && color == BLANK, "a compressed pixel was read");
    _, row_ok := image_row(image, 0);
    require(!row_ok, "a compressed image gave a row");
    colors, colors_error := image_colors(image);
    require(!colors && colors_error.count > 0, "a compressed image gave colors");
    palette, _, palette_error := image_palette(image, 4);
    require(!palette && palette_error.count > 0, "a compressed image gave a palette");
    channel, channel_error := image_from_channel(image, .RED);
    expect_error("a compressed channel", channel, channel_error);
    print("Compressed images\n");
}

check_pixels_and_rows :: () {
    image := image_of(3, 2, color_bytes(CORNERS));
    defer release_image(*image);
    for y: 0..cast(s32) 1 for x: 0..cast(s32) 2 {
        color, ok := read_pixel(image, x, y);
        require(ok && color == CORNERS[y * 3 + x], "pixel %, % is %", x, y, color);
    }
    outside := s32.[-1, 0, 0, -1, 3, 0, 0, 2, 2147483647, 1, 1, 2147483647, -2147483648, 0];
    for 0..outside.count / 2 - 1 {
        color, ok := read_pixel(image, outside[it * 2], outside[it * 2 + 1]);
        require(!ok && color == BLANK, "a pixel outside the image is %", color);
    }

    row, row_ok := image_row(image, 1);
    require(row_ok, "row 1 is missing");
    expect_bytes("row 1", row, array_view(color_bytes(CORNERS), 12, 12));
    row[4] = 99;
    require(read_pixel(image, 1, 1) == Color.{99, 0, 0, 255}, "a row write did not reach the image");
    for s32.[-1, 2, 2147483647] {
        missing, ok := image_row(image, it);
        require(!ok && !missing, "row % exists", it);
    }
    print("Pixels and rows\n");
}

check_levels :: () {
    pixels: [36] u8;
    for * pixels it.* = cast(u8) it_index;
    image := image_of(5, 3, pixels, .UNCOMPRESSED_GRAY_ALPHA, 3);
    defer release_image(*image);
    expected := s32.[5, 3, 0, 30, 2, 1, 30, 4, 1, 1, 34, 2];
    for 0..cast(s32) 2 {
        level, ok := image_level(image, it);
        size := array_view(expected, it * 4, 4);
        require(ok && level.width == size[0] && level.height == size[1] && level.mip_levels == 1, "level % is %", it, level);
        expect_bytes(tprint("level %", it), level.pixels, array_view(pixels, size[2], size[3]));
    }
    for s32.[-1, 3, 2147483647] {
        level, ok := image_level(image, it);
        require(!ok && same_image(level, .{}), "level % exists", it);
    }

    level := image_level(image, 1);
    row := image_row(level, 0);
    row[2] = 200;
    require(image.pixels[32] == 200, "a write to level 1 did not reach the image");
    ok, error := convert_image(*level, .UNCOMPRESSED_R8G8B8A8);
    require(!ok && error.count > 0 && image.pixels[32] == 200, "a borrowed level was converted in place");
    replacement: Image;
    replacement, error = create_replacement(level, 4, 4, .UNCOMPRESSED_R8G8B8A8);
    expect_error("a replacement of a borrowed level", replacement, error);
    owned := copy_image(level);
    release_image(*level);
    require(image_is_valid(image) && image.pixels[30] == 30, "releasing a level released its image");
    convert(*owned, .UNCOMPRESSED_GRAYSCALE);
    expect_bytes("copied level", owned.pixels, u8.[30, 200]);
    release_image(*owned);

    colors := image_colors(image);
    require(colors.count == 15 && colors[14] == Color.{28, 28, 28, 29}, "the color array holds % colors", colors.count);
    array_free(colors);
    print("Levels\n");
}

check_level_conversion :: () {
    colors: [18] Color;
    for * colors it.* = Color.{200, 40, 16, 255};
    colors[15] = .{1, 2, 3, 4};
    colors[16] = .{5, 6, 7, 8};
    colors[17] = .{9, 9, 9, 255};
    image := image_of(5, 3, color_bytes(colors), mip_levels = 3);
    convert(*image, .UNCOMPRESSED_R8G8B8);
    require(image.mip_levels == 3 && image.pixels.count == 54, "conversion kept % levels", image.mip_levels);
    expect_bytes("base level", array_view(image.pixels, 0, 6), u8.[200, 40, 16, 200, 40, 16]);
    expect_bytes("smaller levels", array_view(image.pixels, 45), u8.[1, 2, 3, 5, 6, 7, 9, 9, 9]);
    release_image(*image);
    print("Conversion of every level\n");
}

check_shapes :: () {
    sizes := s32.[1, 1, 300, 1, 1, 300, 257, 3, 256, 2, 3, 5];
    for 0..sizes.count / 2 - 1 {
        width, height := sizes[it * 2], sizes[it * 2 + 1];
        count := cast(s64) width * height;
        colors := NewArray(count, Color);
        defer array_free(colors);
        opaque := NewArray(count * 3, u8);
        defer array_free(opaque);
        for * colors {
            it.* = .{cast,trunc(u8) it_index, cast,trunc(u8) (it_index / 7), cast,trunc(u8) (255 - it_index), 255};
            opaque[it_index * 3] = it.r;
            opaque[it_index * 3 + 1] = it.g;
            opaque[it_index * 3 + 2] = it.b;
        }
        image := image_of(width, height, color_bytes(colors));
        defer release_image(*image);
        convert(*image, .UNCOMPRESSED_R8G8B8);
        expect_bytes(tprint("% by % as RGB8", width, height), image.pixels, opaque);
        for PixelFormat.[.UNCOMPRESSED_R32G32B32, .UNCOMPRESSED_R16G16B16A16, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16G16B16, .UNCOMPRESSED_R8G8B8A8] {
            convert(*image, it);
            all := image_colors(image);
            expect_colors(tprint("% by % as %", width, height, it), all, colors);
            array_free(all);
        }
    }
    print("Shapes\n");
}

check_exact_conversions :: () {
    grays: [256] u8;
    for * grays it.* = cast(u8) it_index;
    image := image_of(16, 16, grays, .UNCOMPRESSED_GRAYSCALE);
    for UNCOMPRESSED {
        if it.format == .UNCOMPRESSED_R5G6B5 || it.format == .UNCOMPRESSED_R5G5B5A1 || it.format == .UNCOMPRESSED_R4G4B4A4 continue;
        convert(*image, it.format);
        convert(*image, .UNCOMPRESSED_GRAYSCALE);
        expect_bytes(tprint("gray through %", it.format), image.pixels, grays);
    }
    release_image(*image);

    floats := float32.[0.1, FLOAT32_NAN, 7.5, -3, FLOAT32_INFINITY, 1.0e-30];
    bytes: [] u8 = .{24, cast(*u8) floats.data};
    image = image_of(2, 1, bytes, .UNCOMPRESSED_R32G32B32);
    memory := image.pixels.data;
    convert(*image, .UNCOMPRESSED_R32G32B32);
    require(image.pixels.data == memory, "converting to the same format moved the pixels");
    expect_bytes("same format", image.pixels, bytes);
    convert(*image, .UNCOMPRESSED_R32G32B32A32);
    convert(*image, .UNCOMPRESSED_R32G32B32);
    expect_bytes("floats through RGBA32F", image.pixels, bytes);
    release_image(*image);
    print("Exact conversions\n");
}

check_channels :: () {
    image := image_of(3, 2, color_bytes(CORNERS));
    defer release_image(*image);
    expect_channel(image, .RED, u8.[255, 0, 0, 51, 0, 255]);
    expect_channel(image, .GREEN, u8.[0, 255, 0, 102, 0, 255]);
    expect_channel(image, .BLUE, u8.[0, 0, 255, 204, 0, 255]);
    expect_channel(image, .ALPHA, u8.[255, 128, 0, 51, 255, 50]);

    convert(*image, .UNCOMPRESSED_GRAY_ALPHA);
    expect_channel(image, .GREEN, u8.[76, 150, 29, 98, 0, 255]);
    expect_channel(image, .ALPHA, u8.[255, 128, 0, 51, 255, 50]);
    convert(*image, .UNCOMPRESSED_R32);
    expect_channel(image, .BLUE, u8.[76, 150, 29, 98, 0, 255]);
    expect_channel(image, .ALPHA, u8.[255, 255, 255, 255, 255, 255]);

    layered := image_of(2, 1, u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12], mip_levels = 2);
    defer release_image(*layered);
    expect_channel(layered, .GREEN, u8.[2, 6]);
    print("Channels\n");
}

expect_channel :: (image: Image, channel: Color_Channel, expected: [] u8) {
    result, error := image_from_channel(image, channel);
    require(!error && result.format == .UNCOMPRESSED_GRAYSCALE && result.mip_levels == 1, "% channel % failed: %", image.format, channel, error);
    require(result.width == image.width && result.height == image.height, "% channel % is % by %", image.format, channel, result.width, result.height);
    expect_bytes(tprint("% channel %", image.format, channel), result.pixels, expected);
    release_image(*result);
}

check_palettes :: () {
    red, blue, clear := Color.{255, 0, 0, 255}, Color.{0, 0, 255, 255}, Color.{9, 9, 9, 0};
    image := image_of(3, 2, color_bytes(Color.[clear, blue, red, blue, .{255, 0, 0, 1}, clear]));
    defer release_image(*image);
    expect_palette(image, 4, Color.[blue, red, .{255, 0, 0, 1}], true);
    expect_palette(image, 3, Color.[blue, red, .{255, 0, 0, 1}], true);
    expect_palette(image, 2, Color.[blue, red], false);
    expect_palette(image, 0, .[], false);
    palette, complete, error := image_palette(image, -1);
    require(!palette && !complete && error.count > 0, "a negative limit gave a palette");

    empty := create_image(2, 2);
    defer release_image(*empty);
    expect_palette(empty, 0, .[], true);
    print("Palettes\n");
}

expect_palette :: (image: Image, limit: s64, expected: [] Color, expected_complete: bool) {
    palette, complete, error := image_palette(image, limit);
    require(!error, "a palette of % failed: %", limit, error);
    expect_colors(tprint("palette of %", limit), palette, expected);
    require(complete == expected_complete, "a palette of % reports complete as %", limit, complete);
    array_free(palette);
}

noise :: (count: s64) -> [] u8 {
    bytes := NewArray(count, u8);
    state: u32 = 1;
    for * bytes {
        state = state * 1103515245 + 12345;
        it.* = cast,trunc(u8) (state >> 16);
    }
    return bytes;
}

WIDTH :: 61;
HEIGHT :: 17;
PIXELS :: WIDTH * HEIGHT;

raylib_image :: (rgba: [] u8, format: PixelFormat) -> Raylib.Image {
    image := Raylib.ImageCopy(.{rgba.data, WIDTH, HEIGHT, 1, xx PixelFormat.UNCOMPRESSED_R8G8B8A8});
    Raylib.ImageFormat(*image, xx format);
    return image;
}

bytes_of :: (image: Raylib.Image) -> [] u8 {
    return .{pixel_data_size(image.width, image.height, xx image.format), cast(*u8) image.data};
}

is_gray_float :: (format: PixelFormat) -> bool {
    return format == .UNCOMPRESSED_R32 || format == .UNCOMPRESSED_R16;
}

repeat_gray :: (source: Raylib.Image) -> Raylib.Image {
    format: PixelFormat = ifx source.format == xx PixelFormat.UNCOMPRESSED_R32 then .UNCOMPRESSED_R32G32B32 else .UNCOMPRESSED_R16G16B16;
    size := bytes_per_pixel(xx source.format);
    bytes := NewArray(pixel_data_size(WIDTH, HEIGHT, format), u8);
    defer array_free(bytes);
    for * bytes it.* = (cast(*u8) source.data)[it_index / (size * 3) * size + it_index % size];
    return Raylib.ImageCopy(.{bytes.data, WIDTH, HEIGHT, 1, xx format});
}

Comparison :: struct {
    values: s64;
    rounded_up: s64;
    moved_floats: s64;
    largest_step: s64;
}

compare :: (result: *Comparison, name: string, format: PixelFormat, ours: [] u8, theirs: [] u8) {
    require(ours.count == theirs.count, "% gave % bytes instead of %", name, ours.count, theirs.count);
    if format == {
        case .UNCOMPRESSED_R5G6B5; #through;
        case .UNCOMPRESSED_R5G5B5A1; #through;
        case .UNCOMPRESSED_R4G4B4A4;
            expect_bytes(name, ours, theirs);
            result.values += ours.count / 2;
        case .UNCOMPRESSED_R32; #through;
        case .UNCOMPRESSED_R32G32B32; #through;
        case .UNCOMPRESSED_R32G32B32A32;
            compare_steps(result, name, s32, ours, theirs, 4);
        case .UNCOMPRESSED_R16; #through;
        case .UNCOMPRESSED_R16G16B16; #through;
        case .UNCOMPRESSED_R16G16B16A16;
            compare_steps(result, name, s16, ours, theirs, 1);
        case;
            for ours {
                difference := cast(s64) it - theirs[it_index];
                require(difference == 0 || difference == 1, "% byte % is %, raylib gave %", name, it_index, it, theirs[it_index]);
                result.values += 1;
                result.rounded_up += difference;
            }
    }
}

compare_steps :: (result: *Comparison, name: string, $T: Type, ours: [] u8, theirs: [] u8, limit: s64) {
    our_values, their_values := cast(*T) ours.data, cast(*T) theirs.data;
    for 0..ours.count / size_of(T) - 1 {
        steps := abs(cast(s64) our_values[it] - their_values[it]);
        require(steps <= limit, "% value % is % steps from raylib", name, it, steps);
        result.values += 1;
        result.largest_step = max(result.largest_step, steps);
        if steps result.moved_floats += 1;
    }
}

check_raylib_conversions :: () {
    rgba := noise(PIXELS * 4);
    defer array_free(rgba);
    result: Comparison;
    pairs := 0;
    for source: UNCOMPRESSED for target: UNCOMPRESSED {
        reference := raylib_image(rgba, source.format);
        image := image_of(WIDTH, HEIGHT, bytes_of(reference), source.format);
        if is_gray_float(source.format) && source.format != target.format {
            repeated := repeat_gray(reference);
            Raylib.UnloadImage(reference);
            reference = repeated;
        }
        Raylib.ImageFormat(*reference, xx target.format);
        convert(*image, target.format);
        compare(*result, tprint("% to %", source.format, target.format), target.format, image.pixels, bytes_of(reference));
        Raylib.UnloadImage(reference);
        release_image(*image);
        pairs += 1;
    }
    print("raylib ImageFormat: % pairs, % values, % rounded up, % floats apart by at most % steps\n",
        pairs, result.values, result.rounded_up, result.moved_floats, result.largest_step);
}

check_raylib_reads :: () {
    rgba := noise(PIXELS * 4);
    defer array_free(rgba);
    colors_result, channel_result: Comparison;
    for source: UNCOMPRESSED {
        reference := raylib_image(rgba, source.format);
        defer Raylib.UnloadImage(reference);
        image := image_of(WIDTH, HEIGHT, bytes_of(reference), source.format);
        defer release_image(*image);
        coarse := source.format == .UNCOMPRESSED_R5G6B5 || source.format == .UNCOMPRESSED_R5G5B5A1;

        colors := image_colors(image);
        defer array_free(colors);
        loaded := Raylib.LoadImageColors(reference);
        defer Raylib.UnloadImageColors(loaded);
        for colors {
            x, y := cast(s32) (it_index % WIDTH), cast(s32) (it_index / WIDTH);
            require(read_pixel(image, x, y) == it, "% pixel % differs from the color array", source.format, it_index);
            single := Raylib.GetImageColor(reference, x, y);
            expected := loaded[it_index];
            require(single.r == expected.r && single.a == expected.a, "raylib reads disagree");
            if is_gray_float(source.format) {
                require(it.g == it.r && it.b == it.r && expected.g == 0 && expected.b == 0, "% gray is %", source.format, it);
                expected.g = expected.r;
                expected.b = expected.r;
            }
            ours, theirs := *it.r, *expected.r;
            for channel: 0..3 {
                difference := cast(s64) ours[channel] - theirs[channel];
                require(difference >= 0 && difference <= ifx coarse then 7 else 1, "% channel % is %, raylib gave %",
                    source.format, channel, ours[channel], theirs[channel]);
                colors_result.values += 1;
                if difference colors_result.rounded_up += 1;
            }
        }

        for channel: Color_Channel.[.RED, .GREEN, .BLUE, .ALPHA] {
            index := cast(s32) channel;
            if source.channels == 1 && bytes_per_pixel(source.format) != 2 && index > 0 continue;
            if source.format == .UNCOMPRESSED_R16 && index > 0 continue;
            if source.format == .UNCOMPRESSED_GRAY_ALPHA && (index == 1 || index == 2) continue;
            if source.format == .UNCOMPRESSED_GRAY_ALPHA && index == 3 index = 1;
            opaque := source.channels == 3 || source.format == .UNCOMPRESSED_R5G6B5;
            if opaque && index == 3 continue;
            ours, error := image_from_channel(image, channel);
            require(!error && ours.format == .UNCOMPRESSED_GRAYSCALE && ours.mip_levels == 1, "% channel % failed: %", source.format, channel, error);
            theirs := Raylib.ImageFromChannel(reference, index);
            compare(*channel_result, tprint("% channel %", source.format, channel), .UNCOMPRESSED_GRAYSCALE, ours.pixels, bytes_of(theirs));
            Raylib.UnloadImage(theirs);
            release_image(*ours);
        }
    }
    print("raylib LoadImageColors and GetImageColor: % channels, % higher\n", colors_result.values, colors_result.rounded_up);
    print("raylib ImageFromChannel: % pixels, % rounded up\n", channel_result.values, channel_result.rounded_up);
}

check_raylib_palettes :: () {
    rgba := noise(PIXELS * 4);
    defer array_free(rgba);
    for * rgba it.* &= 0x81;
    reference := Raylib.Image.{rgba.data, WIDTH, HEIGHT, 1, xx PixelFormat.UNCOMPRESSED_R8G8B8A8};
    image := image_of(WIDTH, HEIGHT, rgba);
    defer release_image(*image);
    for s64.[1, 5, 40, 255, 256, 300] {
        count: s32;
        expected := Raylib.LoadImagePalette(reference, xx it, *count);
        palette, complete, error := image_palette(image, it);
        require(!error, "a palette of % failed: %", it, error);
        expect_colors(tprint("raylib palette of %", it), palette, .{count, cast(*Color) expected});
        print("raylib LoadImagePalette with limit %: % colors, complete %\n", it, count, complete);
        Raylib.UnloadImagePalette(expected);
        array_free(palette);
    }
}

check_raylib_copies :: () {
    pixels := noise(72);
    defer array_free(pixels);
    image := image_of(5, 3, pixels, mip_levels = 3);
    defer release_image(*image);
    copy := copy_image(image);
    defer release_image(*copy);
    reference := Raylib.ImageCopy(.{pixels.data, 5, 3, 3, xx PixelFormat.UNCOMPRESSED_R8G8B8A8});
    defer Raylib.UnloadImage(reference);
    expect_bytes("ImageCopy", copy.pixels, .{72, cast(*u8) reference.data});
    require(Raylib.IsImageValid(reference) && image_is_valid(copy), "a copy is invalid");
    print("raylib ImageCopy: 72 bytes in 3 levels\n");
}

main :: () {
    Raylib.SetTraceLogLevel(7);
    check_creation();
    check_ownership();
    check_allocation_counts();
    check_failed_allocations();
    check_palette_allocations();
    check_invalid_images();
    check_compressed_images();
    check_pixels_and_rows();
    check_levels();
    check_level_conversion();
    check_shapes();
    check_exact_conversions();
    check_channels();
    check_palettes();
    check_raylib_conversions();
    check_raylib_reads();
    check_raylib_palettes();
    check_raylib_copies();
    print("PASS image\n");
}
