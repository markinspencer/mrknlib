#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

UNCOMPRESSED :: Pixel_Format.[
    .GRAY8, .GRAY_ALPHA8, .R5G6B5, .RGB8, .R5G5B5A1, .R4G4B4A4, .RGBA8,
    .GRAY32F, .RGB32F, .RGBA32F, .GRAY16F, .RGB16F, .RGBA16F,
];

Tracker :: struct {
    original: Allocator;
    live: s64;
    requests: s64;
    refused_request: s64;
}

Difference :: struct {
    values: s64;
    changed: s64;
    lowest: s64;
    highest: s64;
}

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

track :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
    tracker := cast(*Tracker) data;
    if mode == .ALLOCATE || mode == .RESIZE {
        tracker.requests += 1;
        if tracker.requests == tracker.refused_request return null;
    }
    makes_memory := mode == .ALLOCATE || (mode == .RESIZE && !old_memory);
    if makes_memory tracker.live += 1;
    if mode == .FREE && old_memory tracker.live -= 1;
    return tracker.original.proc(mode, size, old_size, old_memory, tracker.original.data);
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

image_of :: (width: s32, height: s32, colors: [] Color, format: Pixel_Format = .RGBA8) -> Image {
    bytes: [] u8 = .{colors.count * size_of(Color), cast(*u8) colors.data};
    image, error := image_from_pixels(width, height, bytes);
    require(!error, "% by % image failed: %", width, height, error);
    convert(*image, format);
    return image;
}

gray_image :: (width: s32, height: s32, grays: [] u8) -> Image {
    image, error := image_from_pixels(width, height, grays, .GRAY8);
    require(!error, "% by % gray image failed: %", width, height, error);
    return image;
}

noise_image :: (width: s32, height: s32, format: Pixel_Format = .RGBA8, opaque := false) -> Image {
    bytes := noise(cast(s64) width * height * size_of(Color));
    defer array_free(bytes);
    colors: [] Color = .{bytes.count / size_of(Color), cast(*Color) bytes.data};
    if opaque for * colors it.alpha = 255;
    return image_of(width, height, colors, format);
}

convert :: (image: *Image, format: Pixel_Format) {
    done, error := convert_image(image, format);
    require(done, "conversion to % failed: %", format, error);
}

accept :: (name: string, done: bool, error: string) {
    require(done && !error, "% failed: %", name, error);
}

expect_same_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(actual.count == expected.count, "% has % bytes instead of %", name, actual.count, expected.count);
    for actual require(it == expected[it_index], "% byte % is % instead of %", name, it_index, it, expected[it_index]);
}

expect_image :: (name: string, image: Image, width: s32, height: s32, format: Pixel_Format) {
    valid, error := image_is_valid(image);
    require(valid, "% is invalid: %", name, error);
    require(image.width == width && image.height == height, "% is % by % instead of % by %", name, image.width, image.height, width, height);
    require(image.format == format && image.mip_levels == 1, "% is % with % levels instead of %", name, image.format, image.mip_levels, format);
}

expect_colors :: (name: string, image: Image, width: s32, height: s32, expected: [] Color) {
    expect_image(name, image, width, height, image.format);
    require(expected.count == cast(s64) width * height, "% expects % colors", name, expected.count);
    colors, error := image_colors(image);
    require(!error, "% has no colors: %", name, error);
    defer array_free(colors);
    for colors {
        require(it == expected[it_index], "% pixel %, % is % instead of %", name, it_index % width, it_index / width, it, expected[it_index]);
    }
}

expect_reds :: (name: string, image: Image, width: s32, height: s32, expected: [] u8) {
    expect_image(name, image, width, height, image.format);
    require(expected.count == cast(s64) width * height, "% expects % values", name, expected.count);
    for expected {
        x, y := cast(s32) (it_index % width), cast(s32) (it_index / width);
        color := read_pixel(image, x, y);
        require(color.red == it, "% pixel %, % is % instead of %", name, x, y, color.red, it);
    }
}

expect_no_image :: (name: string, image: Image, error: string) {
    require(error.count > 0, "% gave no error", name);
    require(!image.pixels.data && image.width == 0 && image.height == 0, "% gave an image with its error", name);
}

same_fields :: (a: Image, b: Image) -> bool {
    return a.width == b.width && a.height == b.height && a.format == b.format && a.mip_levels == b.mip_levels &&
        a.pixels.data == b.pixels.data && a.pixels.count == b.pixels.count &&
        a.allocator.proc == b.allocator.proc && a.allocator.data == b.allocator.data;
}

raylib_copy :: (image: Image) -> Raylib.Image {
    return Raylib.ImageCopy(.{image.pixels.data, image.width, image.height, 1, xx image.format});
}

bytes_of :: (image: Raylib.Image) -> [] u8 {
    return .{pixel_data_size(image.width, image.height, xx image.format), cast(*u8) image.data};
}

compare_with_raylib :: (total: *Difference, name: string, ours: Image, theirs: Raylib.Image, lowest: s64, highest: s64) {
    require(ours.width == theirs.width && ours.height == theirs.height && cast(s32) ours.format == cast(s32) theirs.format,
        "% is % by % %, raylib gave % by % format %", name, ours.width, ours.height, ours.format, theirs.width, theirs.height, theirs.format);
    expected := bytes_of(theirs);
    for ours.pixels {
        difference := cast(s64) it - expected[it_index];
        require(difference >= lowest && difference <= highest, "% byte % is %, raylib gave %", name, it_index, it, expected[it_index]);
        count_difference(total, difference);
    }
}

count_difference :: (total: *Difference, difference: s64) {
    total.values += 1;
    if difference total.changed += 1;
    total.lowest = min(total.lowest, difference);
    total.highest = max(total.highest, difference);
}

report :: (name: string, total: Difference) {
    print("raylib %: % values, % differ, from % to %\n", name, total.values, total.changed, total.lowest, total.highest);
}

raylib_color :: (color: Color) -> Raylib.Color {
    return .{color.red, color.green, color.blue, color.alpha};
}
