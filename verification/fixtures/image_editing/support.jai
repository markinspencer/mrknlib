#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

UNCOMPRESSED :: PixelFormat.[
    .UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4, .UNCOMPRESSED_R8G8B8A8,
    .UNCOMPRESSED_R32, .UNCOMPRESSED_R32G32B32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16, .UNCOMPRESSED_R16G16B16, .UNCOMPRESSED_R16G16B16A16,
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

image_of :: (width: s32, height: s32, colors: [] Color, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    bytes: [] u8 = .{colors.count * size_of(Color), cast(*u8) colors.data};
    image, error := image_copy(.{data = bytes, width = width, height = height});
    require(!error, "% by % image failed: %", width, height, error);
    convert(*image, format);
    return image;
}

gray_image :: (width: s32, height: s32, grays: [] u8) -> Image {
    image, error := image_copy(.{data = grays, width = width, height = height, format = .UNCOMPRESSED_GRAYSCALE});
    require(!error, "% by % gray image failed: %", width, height, error);
    return image;
}

noise_image :: (width: s32, height: s32, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8, opaque := false) -> Image {
    bytes := noise(cast(s64) width * height * size_of(Color));
    defer array_free(bytes);
    colors: [] Color = .{bytes.count / size_of(Color), cast(*Color) bytes.data};
    if opaque for * colors it.a = 255;
    return image_of(width, height, colors, format);
}

convert :: (image: *Image, format: PixelFormat) {
    done, error := image_format(image, format);
    require(done, "conversion to % failed: %", format, error);
}

accept :: (name: string, done: bool, error: string) {
    require(done && !error, "% failed: %", name, error);
}

expect_same_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(actual.count == expected.count, "% has % bytes instead of %", name, actual.count, expected.count);
    for actual require(it == expected[it_index], "% byte % is % instead of %", name, it_index, it, expected[it_index]);
}

expect_image :: (name: string, image: Image, width: s32, height: s32, format: PixelFormat) {
    valid, error := is_image_valid(image);
    require(valid, "% is invalid: %", name, error);
    require(image.width == width && image.height == height, "% is % by % instead of % by %", name, image.width, image.height, width, height);
    require(image.format == format && image.mipmaps == 1, "% is % with % levels instead of %", name, image.format, image.mipmaps, format);
}

expect_colors :: (name: string, image: Image, width: s32, height: s32, expected: [] Color) {
    expect_image(name, image, width, height, image.format);
    require(expected.count == cast(s64) width * height, "% expects % colors", name, expected.count);
    colors, error := load_image_colors(image);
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
        color := get_image_color(image, x, y);
        require(color.r == it, "% pixel %, % is % instead of %", name, x, y, color.r, it);
    }
}

expect_no_image :: (name: string, image: Image, error: string) {
    require(error.count > 0, "% gave no error", name);
    require(!image.data.data && image.width == 0 && image.height == 0, "% gave an image with its error", name);
}

same_fields :: (a: Image, b: Image) -> bool {
    return a.width == b.width && a.height == b.height && a.format == b.format && a.mipmaps == b.mipmaps &&
        a.data.data == b.data.data && a.data.count == b.data.count &&
        a.allocator.proc == b.allocator.proc && a.allocator.data == b.allocator.data;
}

raylib_copy :: (image: Image) -> Raylib.Image {
    return Raylib.ImageCopy(.{image.data.data, image.width, image.height, 1, xx image.format});
}

bytes_of :: (image: Raylib.Image) -> [] u8 {
    return .{get_pixel_data_size(image.width, image.height, xx image.format), cast(*u8) image.data};
}

compare_with_raylib :: (total: *Difference, name: string, ours: Image, theirs: Raylib.Image, lowest: s64, highest: s64) {
    require(ours.width == theirs.width && ours.height == theirs.height && cast(s32) ours.format == cast(s32) theirs.format,
        "% is % by % %, raylib gave % by % format %", name, ours.width, ours.height, ours.format, theirs.width, theirs.height, theirs.format);
    expected := bytes_of(theirs);
    for ours.data {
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
    return .{color.r, color.g, color.b, color.a};
}

Edit_Case :: struct {
    name: string;
    edit: (image: *Image) -> bool, string;
    needs_new_pixels := true;
    keeps_levels := false;
}

check_edit_rules :: (edits: [] Edit_Case) {
    refusals := 0;
    for edits {
        for format: UNCOMPRESSED check_edit_result(it, format);
        check_borrowed_image(it);
        check_unusable_images(it);
        refusals += check_refused_edit(it);
    }
    print("% edits in % formats, % refused allocations\n", edits.count, UNCOMPRESSED.count, refusals);
}

layered_image :: (format: PixelFormat) -> Image {
    pixels := noise(get_pixel_data_size(13, 9, .UNCOMPRESSED_R8G8B8A8, 4));
    defer array_free(pixels);
    image, error := image_copy(.{data = pixels, width = 13, height = 9, mipmaps = 4});
    require(!error, "the layered image failed: %", error);
    convert(*image, format);
    return image;
}

check_edit_result :: (test: Edit_Case, format: PixelFormat) {
    maker, user := Tracker.{original = context.allocator}, Tracker.{original = context.allocator};
    image: Image;
    {
        push_allocator(track, *maker);
        image = layered_image(format);
    }
    push_allocator(track, *user);
    done, error := test.edit(*image);
    accept(tprint("% in %", test.name, format), done, error);
    valid := is_image_valid(image);
    require(valid, "% in % left an invalid image", test.name, format);
    require(test.keeps_levels || image.mipmaps == 1, "% in % left % levels", test.name, format, image.mipmaps);
    require(maker.live == 1 && user.requests == 0, "% in % left % allocations and used % of the caller's", test.name, format, maker.live, user.requests);
    unload_image(image);
    require(maker.live == 0, "% in % leaked", test.name, format);
}

check_borrowed_image :: (test: Edit_Case) {
    parent := layered_image(.UNCOMPRESSED_R8G8B8A8);
    defer unload_image(parent);
    before := image_copy(parent);
    defer unload_image(before);
    borrowed := image_level(parent, 0);
    done, error := test.edit(*borrowed);
    if test.needs_new_pixels {
        require(!done && error.count > 0, "% replaced the pixels of a borrowed image", test.name);
        expect_same_bytes(tprint("borrowed image after a refused %", test.name), parent.data, before.data);
        return;
    }
    accept(tprint("% of a borrowed image", test.name), done, error);
    require(cast(string) parent.data != cast(string) before.data, "% did not reach the borrowed pixels", test.name);
    start := borrowed.data.count;
    expect_same_bytes(tprint("smaller levels after %", test.name), array_view(parent.data, start), array_view(before.data, start));
}

check_unusable_images :: (test: Edit_Case) {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    block := u8.[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16];
    compressed, _ := image_copy(.{data = block, width = 5, height = 3, format = .COMPRESSED_DXT1_RGB});
    untouched := compressed;
    tracker.requests = 0;
    done, error := test.edit(*compressed);
    require(!done && error.count > 0 && same_fields(compressed, untouched), "% edited a compressed image", test.name);
    expect_same_bytes(tprint("compressed image after %", test.name), compressed.data, block);
    unload_image(compressed);

    pixels: [24] u8;
    valid := Image.{width = 3, height = 2, data = pixels, allocator = context.allocator};
    expect_unusable(test, "an empty image", .{});
    broken := valid; broken.width = 0; expect_unusable(test, "a width of 0", broken);
    broken = valid; broken.height = -2; expect_unusable(test, "a negative height", broken);
    broken = valid; broken.format = xx 0; expect_unusable(test, "format 0", broken);
    broken = valid; broken.format = .UNCOMPRESSED_R32G32B32A32; expect_unusable(test, "too few pixels", broken);
    broken = valid; broken.mipmaps = 3; expect_unusable(test, "too many mip levels", broken);
    broken = valid; broken.data.data = null; expect_unusable(test, "no pixel memory", broken);
    require(tracker.requests == 0, "% allocated for an unusable image", test.name);
}

expect_unusable :: (test: Edit_Case, name: string, broken: Image) {
    image := broken;
    done, error := test.edit(*image);
    require(!done && error.count > 0 && same_fields(image, broken), "% accepted %", test.name, name);
}

check_refused_edit :: (test: Edit_Case) -> refusals: s64 {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    refusals := 0;
    while true {
        image := layered_image(.UNCOMPRESSED_R8G8B8A8);
        original := image;
        before := image_copy(image);
        tracker.requests = 0;
        tracker.refused_request = refusals + 1;
        done, error := test.edit(*image);
        tracker.refused_request = 0;
        if done {
            require(tracker.requests == refusals, "% made % requests after % refusals", test.name, tracker.requests, refusals);
        } else {
            require(error.count > 0 && same_fields(image, original), "refusal % changed the image of %", refusals + 1, test.name);
            expect_same_bytes(tprint("pixels after refusal % in %", refusals + 1, test.name), image.data, before.data);
            require(tracker.live == 2, "refusal % in % left % allocations", refusals + 1, test.name, tracker.live);
        }
        unload_image(image);
        unload_image(before);
        if done break;
        refusals += 1;
    }
    require(tracker.live == 0, "% left % allocations", test.name, tracker.live);
    require(refusals > 0 || !test.needs_new_pixels, "% allocated nothing", test.name);
    return refusals;
}

LINEAR_FLOATS :: PixelFormat.[.UNCOMPRESSED_R32, .UNCOMPRESSED_R32G32B32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16, .UNCOMPRESSED_R16G16B16, .UNCOMPRESSED_R16G16B16A16];

grays_to_values :: (grays: [] float32, alpha: float32 = 1) -> [] Vector4 {
    values := NewArray(grays.count, Vector4,, temp);
    for * values it.* = .{grays[it_index], grays[it_index], grays[it_index], alpha};
    return values;
}

image_in :: (width: s32, height: s32, color: Color, format: PixelFormat) -> Image {
    image, error := gen_image_color(width, height, color);
    if !error _, error = image_format(*image, format);
    require(!error, "a % by % % image failed: %", width, height, format, error);
    return image;
}

image_of_grays :: (width: s32, height: s32, grays: [] float32, format: PixelFormat) -> Image {
    image := image_in(width, height, BLANK, format);
    write_pixels(image.data, format, grays_to_values(grays));
    return image;
}

expect_grays_in_format :: (name: string, image: Image, grays: [] float32, alpha: float32 = 1) {
    wanted := grays_to_values(grays, alpha);
    if !array_find(LINEAR_FLOATS, image.format) {
        encoded: [128] u8;
        write_pixels(encoded, image.format, wanted);
        expect_same_bytes(tprint("% in %", name, image.format), image.data, array_view(encoded, 0, grays.count * bytes_per_pixel(image.format)));
        return;
    }
    values: [16] Vector4;
    view := array_view(values, 0, grays.count);
    read_pixels(image.data, image.format, view);
    has_alpha := image.format == .UNCOMPRESSED_R32G32B32A32 || image.format == .UNCOMPRESSED_R16G16B16A16;
    for view {
        opacity := ifx has_alpha then alpha else 1;
        close := abs(it.x - grays[it_index]) < 0.001 && it.y == it.x && it.z == it.x && abs(it.w - opacity) < 0.001;
        require(close, "% in % pixel % is % instead of %", name, image.format, it_index, it, grays[it_index]);
    }
}
