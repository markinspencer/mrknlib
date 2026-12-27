#load "image_editing/support.jai";

SMALL :: u8.[10, 20, 30, 40, 50, 60];
MIXED :: Color.[.{200, 100, 50, 128}, .{255, 255, 255, 1}, .{9, 8, 7, 0}, .{1, 2, 3, 255}, .{200, 100, 50, 51}, .{0, 128, 255, 254}];

mixed :: (format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    return image_of(3, 2, MIXED, format);
}

expect_edit :: (name: string, image: *Image, done: bool, error: string, expected: [] Color) {
    accept(name, done, error);
    expect_colors(name, image.*, 3, 2, expected);
    release_image(image);
}

expect_grays :: (name: string, image: *Image, done: bool, error: string, expected: [] u8) {
    accept(name, done, error);
    expect_reds(name, image.*, image.width, image.height, expected);
    release_image(image);
}

expect_refusal :: (name: string, image: *Image, before: Image, done: bool, error: string) {
    require(!done && error.count > 0, "% gave no error", name);
    require(same_fields(image.*, before), "% changed the image", name);
}

same_value :: (a: Vector4, b: Vector4) -> bool {
    return a.x == b.x && a.y == b.y && a.z == b.z && a.w == b.w;
}

check_clearing :: () {
    image := mixed();
    done, error := clear_transparent(*image);
    expect_edit("clearing at 0", *image, done, error, Color.[MIXED[0], MIXED[1], BLANK, MIXED[3], MIXED[4], MIXED[5]]);
    image = mixed();
    done, error = clear_transparent(*image, RED, 0.2);
    expect_edit("clearing at 0.2", *image, done, error, Color.[MIXED[0], RED, RED, MIXED[3], RED, MIXED[5]]);
    image = mixed();
    done, error = clear_transparent(*image, RED, -0.5);
    expect_edit("clearing below 0", *image, done, error, MIXED);
    image = mixed();
    before := image;
    done, error = clear_transparent(*image, RED, FLOAT32_NAN);
    expect_refusal("a NaN threshold", *image, before, done, error);
    expect_edit("clearing at 1", *image, clear_transparent(*image, RED, 1), "", Color.[RED, RED, RED, RED, RED, RED]);

    image = mixed(.UNCOMPRESSED_R4G4B4A4);
    clear_transparent(*image, .{255, 51, 0, 255}, 0.2);
    bits := cast(*u16) image.pixels.data;
    require(bits[1] == 0xf30f && bits[2] == 0xf30f && bits[4] == 0xf30f && bits[3] == 0x000f, "clearing R4G4B4A4 wrote %", image.pixels);
    release_image(*image);
    image = mixed(.UNCOMPRESSED_R8G8B8);
    done, error = clear_transparent(*image, RED, 0.99);
    accept("clearing an opaque format", done, error);
    require(read_pixel(image, 2, 0) == Color.{9, 8, 7, 255}, "clearing changed an opaque format");
    release_image(*image);
    print("Clearing\n");
}

check_masks :: () {
    mask_colors := Color.[WHITE, BLACK, .{255, 0, 0, 255}, .{0, 255, 0, 0}, .{0, 0, 255, 255}, .{77, 77, 77, 9}];
    opacities := u8.[255, 0, 76, 150, 29, 77];
    mask := image_of(3, 2, mask_colors);
    defer release_image(*mask);
    formats := PixelFormat.[
        .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8,
        .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16G16B16A16, .UNCOMPRESSED_R16G16B16A16, .UNCOMPRESSED_R16G16B16A16,
    ];
    for UNCOMPRESSED {
        image := mixed(it);
        colors := image_colors(image);
        done, error := mask_alpha(*image, mask);
        accept("masking", done, error);
        expect_image(tprint("masked %", it), image, 3, 2, formats[it_index]);
        for * colors it.a = opacities[it_index];
        expect_colors(tprint("masked %", it), image, 3, 2, colors);
        array_free(colors);
        release_image(*image);
    }

    image := mixed();
    done, error := mask_alpha(*image, image);
    require(done, "masking an image with itself failed: %", error);
    require(read_pixel(image, 0, 0) == Color.{200, 100, 50, 124}, "masking an image with itself gave %", read_pixel(image, 0, 0));
    before := image;
    narrow := create_image(2, 2);
    done, error = mask_alpha(*image, narrow);
    expect_refusal("a narrow mask", *image, before, done, error);
    done, error = mask_alpha(*image, .{});
    expect_refusal("an empty mask", *image, before, done, error);
    compressed, _ := image_from_pixels(3, 2, u8.[1, 2, 3, 4, 5, 6, 7, 8], .COMPRESSED_DXT1_RGB);
    done, error = mask_alpha(*image, compressed);
    expect_refusal("a compressed mask", *image, before, done, error);
    release_image(*compressed);
    release_image(*narrow);
    release_image(*image);
    print("Masks\n");
}

check_overlapping_masks :: () {
    for width: s32.[256, 257] {
        tracker := Tracker.{original = context.allocator};
        image: Image;
        {
            push_allocator(track, *tracker);
            image = create_image(width, 1, mip_levels = 2);
        }
        image.pixels[width + 2] = 255;
        mask := Image.{width = width, height = 1, format = .UNCOMPRESSED_GRAYSCALE, pixels = array_view(image.pixels, 3, width)};
        original := image;
        before := copy_image(image);
        defer release_image(*before);
        tracker.refused_request = tracker.requests + 1;
        done, error := mask_alpha(*image, mask);
        if !done {
            expect_refusal("refused overlapping mask", *image, original, done, error);
            expect_same_bytes("refused overlapping mask", image.pixels, before.pixels);
            done, error = mask_alpha(*image, mask);
        }
        accept("overlapping mask", done, error);
        expect_image("overlapping mask", image, width, 1, .UNCOMPRESSED_R8G8B8A8);
        last := read_pixel(image, width - 1, 0);
        require(last == BLACK, "width %: white mask at last pixel gave %", width, last);
        release_image(*image);
        require(tracker.live == 0, "overlapping mask left % allocations", tracker.live);
    }
}

check_premultiplying :: () {
    image := mixed();
    done, error := premultiply_alpha(*image);
    expect_edit("premultiplying", *image, done, error, Color.[
        .{100, 50, 25, 128}, .{1, 1, 1, 1}, .{0, 0, 0, 0}, .{1, 2, 3, 255}, .{40, 20, 10, 51}, .{0, 127, 254, 254},
    ]);
    values := Vector4.[.{4, -2, 0.5, 0.25}, .{FLOAT32_INFINITY, 1, 2, 0}];
    image, _ = image_from_pixels(2, 1, .{32, cast(*u8) values.data}, .UNCOMPRESSED_R32G32B32A32);
    premultiply_alpha(*image);
    results := cast(*Vector4) image.pixels.data;
    require(same_value(results[0], .{1, -0.5, 0.125, 0.25}) && same_value(results[1], .{0, 0, 0, 0}), "premultiplied floats are % %", results[0], results[1]);
    release_image(*image);
    print("Premultiplying\n");
}

check_color_edits :: () {
    image := mixed();
    done, error := tint_image(*image, .{128, 255, 0, 128});
    expect_edit("tinting", *image, done, error, Color.[
        .{100, 100, 0, 64}, .{128, 255, 0, 1}, .{5, 8, 0, 0}, .{1, 2, 0, 128}, .{100, 100, 0, 26}, .{0, 128, 0, 127},
    ]);
    image = mixed();
    done, error = invert_image(*image);
    expect_edit("inverting", *image, done, error, Color.[
        .{55, 155, 205, 128}, .{0, 0, 0, 1}, .{246, 247, 248, 0}, .{254, 253, 252, 255}, .{55, 155, 205, 51}, .{255, 127, 0, 254},
    ]);
    image = mixed();
    done, error = adjust_image_contrast(*image, 0.5);
    expect_edit("more contrast", *image, done, error, Color.[
        .{255, 66, 0, 128}, .{255, 255, 255, 1}, .{0, 0, 0, 0}, .{0, 0, 0, 255}, .{255, 66, 0, 51}, .{0, 129, 255, 254},
    ]);
    image = mixed();
    done, error = adjust_image_contrast(*image, -1);
    expect_edit("no contrast", *image, done, error, Color.[
        .{128, 128, 128, 128}, .{128, 128, 128, 1}, .{128, 128, 128, 0}, .{128, 128, 128, 255}, .{128, 128, 128, 51}, .{128, 128, 128, 254},
    ]);
    image = mixed();
    done, error = adjust_image_brightness(*image, 0.2);
    expect_edit("brighter", *image, done, error, Color.[
        .{211, 131, 91, 128}, .{255, 255, 255, 1}, .{58, 57, 57, 0}, .{52, 53, 53, 255}, .{211, 131, 91, 51}, .{51, 153, 255, 254},
    ]);
    image = mixed();
    done, error = adjust_image_brightness(*image, -0.5);
    expect_edit("darker", *image, done, error, Color.[
        .{100, 50, 25, 128}, .{128, 128, 128, 1}, .{5, 4, 4, 0}, .{1, 1, 2, 255}, .{100, 50, 25, 51}, .{0, 64, 128, 254},
    ]);
    image = mixed();
    done, error = replace_image_color(*image, .{200, 100, 50, 51}, GREEN);
    expect_edit("replacing a color", *image, done, error, Color.[MIXED[0], MIXED[1], MIXED[2], MIXED[3], GREEN, MIXED[5]]);
    image = mixed(.UNCOMPRESSED_R5G6B5);
    replace_image_color(*image, read_pixel(image, 0, 0), BLACK);
    require(image.format == .UNCOMPRESSED_R5G6B5 && read_pixel(image, 0, 0) == BLACK && read_pixel(image, 1, 1) == BLACK && read_pixel(image, 1, 0) == WHITE,
        "replacing in R5G6B5 gave %", image.pixels);
    release_image(*image);
    image = gray_image(2, 1, u8.[200, 50]);
    done, error = convert_image(*image, .UNCOMPRESSED_R32);
    values := cast(*float32) image.pixels.data;
    adjust_image_contrast(*image, 1);
    require(abs(values[0] - 1.6372549) < 0.00001 && abs(values[1] + 0.7156863) < 0.00001, "float contrast gave % %", values[0], values[1]);
    invert_image(*image);
    require(abs(values[0] + 0.6372549) < 0.00001 && abs(values[1] - 1.7156863) < 0.00001, "float inversion gave % %", values[0], values[1]);
    release_image(*image);
    print("Color edits\n");
}

every_gray :: (format: PixelFormat) -> Image {
    colors: [256] Color;
    for * colors it.* = .{cast(u8) it_index, cast(u8) (255 - it_index), cast,trunc(u8) (it_index * 7), 200};
    return image_of(64, 4, colors, format);
}

check_color_function_agreement :: () {
    original := every_gray(.UNCOMPRESSED_R8G8B8A8);
    defer release_image(*original);
    colors := image_colors(original);
    defer array_free(colors);
    amounts := float32.[-9, -1, -0.75, -0.5, -0.3, -0.01, 0, 0.1, 0.25, 0.41421357, 0.5, 0.7, 1, 9, FLOAT32_NAN];
    for amount: amounts for brightness: 0..1 {
        exact, float_image := copy_image(original), every_gray(.UNCOMPRESSED_R32G32B32A32);
        if brightness {
            adjust_image_brightness(*exact, amount);
            adjust_image_brightness(*float_image, amount);
        } else {
            adjust_image_contrast(*exact, amount);
            adjust_image_contrast(*float_image, amount);
        }
        convert(*float_image, .UNCOMPRESSED_R8G8B8A8);
        for colors {
            wanted := ifx brightness then color_brightness(it, amount) else color_contrast(it, amount);
            x, y := cast(s32) (it_index % 64), cast(s32) (it_index / 64);
            result, rounded := read_pixel(exact, x, y), read_pixel(float_image, x, y);
            require(result == wanted, "% at % became %, the color function gives %", it, amount, result, wanted);
            near := abs(cast(s64) rounded.r - wanted.r) <= 1 && abs(cast(s64) rounded.g - wanted.g) <= 1 &&
                abs(cast(s64) rounded.b - wanted.b) <= 1 && rounded.a == wanted.a;
            require(near, "% at % as floats became %, the color function gives %", it, amount, rounded, wanted);
        }
        release_image(*exact);
        release_image(*float_image);
    }
    print("Contrast and brightness match the color functions\n");
}

expect_convolution :: (name: string, kernel: [] float32, expected: [] u8) {
    image := gray_image(3, 2, SMALL);
    done, error := convolve_image(*image, kernel);
    expect_grays(name, *image, done, error, expected);
}

check_kernels :: () {
    ninth : float32 : 1.0 / 9;
    expect_convolution("one value", .[1], SMALL);
    expect_convolution("identity", .[0, 0, 0, 0, 1, 0, 0, 0, 0], SMALL);
    expect_convolution("the pixel up and left", .[1, 0, 0, 0, 0, 0, 0, 0, 0], u8.[10, 10, 20, 10, 10, 20]);
    expect_convolution("the pixel to the right", .[0, 0, 0, 0, 0, 1, 0, 0, 0], u8.[20, 30, 30, 50, 60, 60]);
    expect_convolution("the pixel below", .[0, 0, 0, 0, 0, 0, 0, 1, 0], u8.[40, 50, 60, 40, 50, 60]);
    expect_convolution("even kernel, first value", .[1, 0, 0, 0], u8.[10, 10, 20, 10, 10, 20]);
    expect_convolution("even kernel, last value", .[0, 0, 0, 1], SMALL);
    expect_convolution("average", .[ninth, ninth, ninth, ninth, ninth, ninth, ninth, ninth, ninth], u8.[23, 30, 37, 33, 40, 47]);
    far: [49] float32;
    far[48] = 1;
    expect_convolution("a kernel larger than the image", far, u8.[60, 60, 60, 60, 60, 60]);
    expect_convolution("too bright", .[9], u8.[90, 180, 255, 255, 255, 255]);
    expect_convolution("below black", .[-1], u8.[0, 0, 0, 0, 0, 0]);

    image := image_of(3, 1, Color.[.{0, 0, 0, 255}, .{0, 0, 0, 255}, .{40, 80, 100, 255}]);
    done, error := convolve_image(*image, .[0, 0, 0, -1, 0, 1, 0, 0, 0]);
    accept("an edge kernel", done, error);
    expect_colors("a kernel that sums to 0", image, 3, 1, Color.[.{0, 0, 0, 0}, .{40, 80, 100, 0}, .{40, 80, 100, 0}]);
    release_image(*image);
    image = image_of(3, 1, Color.[.{0, 0, 0, 255}, .{0, 0, 0, 255}, .{40, 80, 100, 255}], .UNCOMPRESSED_R8G8B8);
    convolve_image(*image, .[0, 0, 0, -1, 0, 1, 0, 0, 0]);
    expect_colors("a kernel that sums to 0 without alpha", image, 3, 1, Color.[BLACK, .{40, 80, 100, 255}, .{40, 80, 100, 255}]);
    release_image(*image);

    image = gray_image(3, 1, u8.[51, 102, 204]);
    convert(*image, .UNCOMPRESSED_R32);
    convolve_image(*image, .[-2.5]);
    values := cast(*float32) image.pixels.data;
    for float32.[-0.5, -1, -2] require(abs(values[it_index] - it) < 0.00001, "float convolution gave %", values[it_index]);
    before := image;
    zeros: [9] float32;
    for s64.[0, 2, 3, 5, 8] {
        done, error = convolve_image(*image, array_view(zeros, 0, it));
        expect_refusal(tprint("a kernel of % values", it), *image, before, done, error);
    }
    for float32.[FLOAT32_NAN, FLOAT32_INFINITY] {
        done, error = convolve_image(*image, .[1, 0, 0, it]);
        expect_refusal("a kernel that is not finite", *image, before, done, error);
    }
    release_image(*image);
    print("Kernels\n");
}

expect_blur :: (name: string, width: s32, height: s32, source: [] u8, radius: s32, expected: [] u8) {
    image := gray_image(width, height, source);
    done, error := blur_image(*image, radius);
    expect_grays(name, *image, done, error, expected);
}

check_blurs :: () {
    expect_blur("a blurred row", 6, 1, u8.[0, 0, 0, 0, 240, 0], 1, u8.[4, 12, 31, 56, 79, 89]);
    expect_blur("a blurred column", 1, 6, u8.[0, 0, 0, 0, 240, 0], 1, u8.[4, 12, 31, 56, 79, 89]);
    expect_blur("two corners", 4, 3, u8.[240, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 120], 1, u8.[26, 24, 19, 16, 24, 22, 19, 17, 22, 21, 19, 17]);
    expect_blur("a wider blur", 12, 1, u8.[0, 0, 0, 0, 0, 0, 0, 250, 0, 0, 0, 0], 2, u8.[3, 5, 8, 14, 21, 27, 32, 35, 34, 32, 30, 28]);
    expect_blur("a radius of 0", 3, 2, SMALL, 0, SMALL);
    expect_blur("a radius as wide as the image", 3, 2, SMALL, 3, u8.[35, 35, 35, 35, 35, 35]);
    expect_blur("a huge radius", 3, 2, SMALL, 2147483647, u8.[35, 35, 35, 35, 35, 35]);

    image := image_of(3, 1, Color.[.{200, 200, 200, 255}, .{100, 100, 100, 51}, .{50, 50, 50, 0}]);
    done, error := blur_image(*image, 1);
    accept("a blur with alpha", done, error);
    expect_colors("a blur with alpha", image, 3, 1, Color.[.{179, 179, 179, 103}, .{177, 177, 177, 95}, .{175, 175, 175, 87}]);
    release_image(*image);

    for format: UNCOMPRESSED for s32.[1, 4, 100] {
        image = create_image(17, 9, .{255, 102, 0, 153}, format);
        before := copy_image(image);
        done, error = blur_image(*image, it);
        accept("a blur of a plain image", done, error);
        was, now := image_colors(before), image_colors(image);
        for now require(it == was[it_index], "a blur turned plain % into % in %", was[it_index], it, format);
        array_free(was);
        array_free(now);
        release_image(*before);
        release_image(*image);
    }

    image = create_image(40, 1, .{255, 0, 0, 255}, .UNCOMPRESSED_R32G32B32A32);
    values := cast(*Vector4) image.pixels.data;
    values[0].x = FLOAT32_NAN;
    values[1].y = FLOAT32_MAX;
    blur_image(*image, 2);
    for 10..39 require(same_value(values[it], .{1, 0, 0, 1}), "a blur spread one bad pixel to %, %", it, values[it]);
    before := image;
    done, error = blur_image(*image, -1);
    expect_refusal("a negative radius", *image, before, done, error);
    release_image(*image);
    print("Blurs\n");
}

step_total :: (image: Image) -> [3] float64 {
    totals: [3] float64;
    values: [64] Vector4;
    for y: 0..image.height - 1 {
        read_pixels(image_row(image, y), image.format, array_view(values, 0, image.width));
        for 0..image.width - 1 {
            totals[0] += values[it].x;
            totals[1] += values[it].y;
            totals[2] += values[it].z;
        }
    }
    return totals;
}

check_dithering :: () {
    image := gray_image(3, 2, u8.[110, 110, 110, 110, 110, 110]);
    done, error := dither_image(*image, .UNCOMPRESSED_R4G4B4A4);
    accept("dithering a gray", done, error);
    expect_image("a dithered gray", image, 3, 2, .UNCOMPRESSED_R4G4B4A4);
    bits := cast(*u16) image.pixels.data;
    for u16.[0x666f, 0x777f, 0x666f, 0x777f, 0x666f, 0x777f] {
        require(bits[it_index] == it, "dithered pixel % is % instead of %", it_index, formatInt(bits[it_index], base = 16), formatInt(it, base = 16));
    }
    release_image(*image);

    limits := float64.[31, 63, 31, 31, 31, 31, 15, 15, 15];
    for format: PixelFormat.[.UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4] {
        colors: [64 * 48] Color;
        for * colors it.* = .{cast(u8) (100 + it_index % 40), 77, cast(u8) (130 + it_index % 29), 255};
        image = image_of(64, 48, colors);
        wanted := step_total(image);
        done, error = dither_image(*image, format);
        accept("dithering", done, error);
        result := step_total(image);
        for channel: 0..2 {
            missing := (result[channel] - wanted[channel]) * limits[format_row(format) * 3 + channel];
            require(abs(missing) < 64, "dithering to % moved channel % by % steps in total", format, channel, missing);
        }
        again := copy_image(image);
        dither_image(*again, format);
        expect_same_bytes("dithering twice", again.pixels, image.pixels);
        release_image(*again);
        release_image(*image);
    }

    image = image_of(4, 1, Color.[.{0, 0, 0, 50}, .{0, 0, 0, 51}, .{0, 0, 0, 0}, WHITE]);
    dither_image(*image, .UNCOMPRESSED_R5G5B5A1);
    bits = cast(*u16) image.pixels.data;
    require(bits[0] == 0 && bits[1] == 1 && bits[2] == 0 && bits[3] == 0xffff, "dithered alpha gave %", image.pixels);
    release_image(*image);

    floats := Vector4.[.{FLOAT32_NAN, FLOAT32_INFINITY, -9, 1}, .{0, 1, 0, 1}, .{0, 1, 0, 1}];
    image, _ = image_from_pixels(3, 1, .{48, cast(*u8) floats.data}, .UNCOMPRESSED_R32G32B32A32);
    dither_image(*image, .UNCOMPRESSED_R5G6B5);
    bits = cast(*u16) image.pixels.data;
    for 0..2 require(bits[it] == 0x07e0, "a dithered float is %", formatInt(bits[it], base = 16));
    release_image(*image);

    image = mixed();
    before := image;
    for type_info(PixelFormat).values {
        format := cast(PixelFormat) it;
        if format == .UNCOMPRESSED_R5G6B5 || format == .UNCOMPRESSED_R5G5B5A1 || format == .UNCOMPRESSED_R4G4B4A4 continue;
        done, error = dither_image(*image, format);
        expect_refusal(tprint("dithering to %", format), *image, before, done, error);
    }
    done, error = dither_image(*image, xx 99);
    expect_refusal("dithering to format 99", *image, before, done, error);
    release_image(*image);
    print("Dithering\n");
}

format_row :: (format: PixelFormat) -> s64 {
    if format == .UNCOMPRESSED_R5G6B5 return 0;
    return ifx format == .UNCOMPRESSED_R5G5B5A1 then 1 else 2;
}

add_brightness :: (image: *Image, steps: s32) -> bool {
    base, valid := image_level(image.*, 0);
    size := bytes_per_pixel(image.format);
    if !valid || !size return false;

    change := Vector4.{steps / 255.0, steps / 255.0, steps / 255.0, 0};
    pixel: [1] Vector4;
    rest := base.pixels;
    while rest {
        read_pixels(rest, image.format, pixel);
        pixel[0] += change;
        write_pixels(rest, image.format, pixel);
        rest = array_view(rest, size);
    }
    image.pixels = base.pixels;
    image.mip_levels = 1;
    return true;
}

check_brightness_levels :: () {
    image := create_image(2, 2, .{100, 100, 100, 255}, mip_levels = 2);
    defer release_image(*image);
    require(add_brightness(*image, 51), "adding 51 steps failed");
    gray := Color.{151, 151, 151, 255};
    expect_colors("adding 51 steps", image, 2, 2, .[gray, gray, gray, gray]);
    _, stale := image_level(image, 1);
    require(!stale, "adding 51 steps kept a stale mip level");
    done, error := build_mip_levels(*image);
    accept("rebuilding levels after brightness", done, error);
    expect_colors("rebuilt gray level", image_level(image, 1), 1, 1, .[gray]);
}

Totals :: struct {
    gray, tint, invert, contrast, steps, replace, clear, mask, premultiply, kernel: Difference;
}

compare_edit :: (total: *Difference, name: string, ours: *Image, theirs: *Raylib.Image, lowest: s64, highest: s64) {
    compare_with_raylib(total, tprint("% in %", name, ours.format), ours.*, theirs.*, lowest, highest);
    release_image(ours);
    Raylib.UnloadImage(theirs.*);
}

check_raylib_edits :: () {
    totals: Totals;
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8] {
        is_gray := format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_GRAY_ALPHA;
        slack := ifx is_gray then 2 else 1;
        source := noise_image(61, 47, format);
        defer release_image(*source);
        reference := raylib_copy(source);
        defer Raylib.UnloadImage(reference);

        ours, theirs := copy_image(source), Raylib.ImageCopy(reference);
        convert(*ours, .UNCOMPRESSED_GRAYSCALE); Raylib.ImageColorGrayscale(*theirs);
        compare_edit(*totals.gray, "ImageColorGrayscale", *ours, *theirs, 0, 1);

        for Color.[.{255, 128, 3, 200}, .{90, 90, 90, 255}] {
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            tint_image(*ours, it); Raylib.ImageColorTint(*theirs, raylib_color(it));
            compare_edit(*totals.tint, "ImageColorTint", *ours, *theirs, 0, slack);
        }
        ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
        invert_image(*ours); Raylib.ImageColorInvert(*theirs);
        compare_edit(*totals.invert, "ImageColorInvert", *ours, *theirs, 0, 1);

        for s32.[-100, -40, 0, 25, 100, 300] {
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            adjust_image_contrast(*ours, it / 100.0); Raylib.ImageColorContrast(*theirs, it);
            compare_edit(*totals.contrast, "ImageColorContrast", *ours, *theirs, 0, slack);
        }
        for s32.[-255, -60, 0, 51, 255] {
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            require(add_brightness(*ours, it), "adding % steps failed", it);
            Raylib.ImageColorBrightness(*theirs, it);
            compare_edit(*totals.steps, "ImageColorBrightness", *ours, *theirs, -1, 1);
        }
        if format != .UNCOMPRESSED_GRAY_ALPHA {
            target := read_pixel(source, 5, 3);
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            replace_image_color(*ours, target, .{40, 40, 40, 255}); Raylib.ImageColorReplace(*theirs, raylib_color(target), .{40, 40, 40, 255});
            compare_edit(*totals.replace, "ImageColorReplace", *ours, *theirs, 0, 1);
        }
        for float32.[0, 0.3, 0.77, 1] {
            if format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_R8G8B8 continue;
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            clear_transparent(*ours, .{40, 40, 40, 17}, it); Raylib.ImageAlphaClear(*theirs, .{40, 40, 40, 17}, it);
            compare_edit(*totals.clear, "ImageAlphaClear", *ours, *theirs, 0, 0);
        }
        if format != .UNCOMPRESSED_GRAY_ALPHA {
            mask := raylib_copy(source);
            Raylib.ImageFlipVertical(*mask);
            flipped := copy_image(source);
            flip_image(*flipped, .TOP_BOTTOM);
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            mask_alpha(*ours, flipped); Raylib.ImageAlphaMask(*theirs, mask);
            compare_edit(*totals.mask, "ImageAlphaMask", *ours, *theirs, 0, 1);
            release_image(*flipped);
            Raylib.UnloadImage(mask);
        }
        ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
        premultiply_alpha(*ours); Raylib.ImageAlphaPremultiply(*theirs);
        compare_edit(*totals.premultiply, "ImageAlphaPremultiply", *ours, *theirs, 0, slack);

        kernels := [] float32.[
            .[0, -1, 0, -1, 5, -1, 0, -1, 0], .[0.5, 0.25, 0.125, 0.125], .[1, 2, 1, 0, 0, 0, -1, -2, -1],
            .[0.1, 0, 0, 0, 0.1, 0, 0.1, 0, 0, 0, 0, 0, 0.3, 0, 0, 0, 0.1, 0, 0.1, 0, 0.1, 0, 0, 0, 0.1],
        ];
        for kernels {
            ours, theirs = copy_image(source), Raylib.ImageCopy(reference);
            convolve_image(*ours, it); Raylib.ImageKernelConvolution(*theirs, it.data, xx it.count);
            compare_edit(*totals.kernel, "ImageKernelConvolution", *ours, *theirs, 0, slack);
        }
    }
    report("ImageColorGrayscale", totals.gray);
    report("ImageColorTint", totals.tint);
    report("ImageColorInvert", totals.invert);
    report("ImageColorContrast", totals.contrast);
    report("ImageColorBrightness and the loop in the guide", totals.steps);
    report("ImageColorReplace", totals.replace);
    report("ImageAlphaClear", totals.clear);
    report("ImageAlphaMask", totals.mask);
    report("ImageAlphaPremultiply", totals.premultiply);
    report("ImageKernelConvolution", totals.kernel);
}

check_raylib_blurs :: () {
    opaque, alpha, premultiplied: Difference;
    for s32.[1, 3, 10] {
        image := noise_image(61, 47, .UNCOMPRESSED_R8G8B8);
        theirs := raylib_copy(image);
        blur_image(*image, it); Raylib.ImageBlurGaussian(*theirs, it);
        compare_edit(*opaque, "ImageBlurGaussian", *image, *theirs, 0, 5);

        image = noise_image(61, 47);
        theirs = raylib_copy(image);
        blur_image(*image, it); Raylib.ImageBlurGaussian(*theirs, it);
        ours, other := cast(*Color) image.pixels.data, cast(*Raylib.Color) theirs.data;
        for 0..61 * 47 - 1 {
            alpha_difference := cast(s64) ours[it].a - other[it].a;
            red_difference := (cast(s64) ours[it].r * ours[it].a - cast(s64) other[it].r * other[it].a) / 255;
            require(alpha_difference >= 0 && alpha_difference <= 4, "blurred alpha % is %, raylib gave %", it, ours[it].a, other[it].a);
            require(red_difference >= 0 && red_difference <= 5, "blurred pixel % is %, raylib gave %", it, ours[it], other[it]);
            count_difference(*alpha, alpha_difference);
            count_difference(*premultiplied, red_difference);
        }
        release_image(*image);
        Raylib.UnloadImage(theirs);
    }
    report("ImageBlurGaussian of opaque images", opaque);
    report("ImageBlurGaussian alpha", alpha);
    report("ImageBlurGaussian red times alpha", premultiplied);
}

check_raylib_dithering :: () {
    bits := s32.[5, 6, 5, 0, 5, 5, 5, 1, 4, 4, 4, 4];
    for format: PixelFormat.[.UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4] {
        depth := array_view(bits, it_index * 4, 4);
        smooth := gradient_image(64, 48, 1, .{40, 200, 90, 255}, .{220, 60, 130, 255});
        theirs := raylib_copy(smooth);
        ours := copy_image(smooth);
        dither_image(*ours, format);
        Raylib.ImageDither(*theirs, depth[0], depth[1], depth[2], depth[3]);
        other, error := image_from_pixels(64, 48, bytes_of(theirs), format);
        require(!error && cast(s32) format == theirs.format, "raylib dithered to %", theirs.format);
        wanted, mine, raylib := step_total(smooth), step_total(ours), step_total(other);
        our_average, their_average := (mine[0] - wanted[0]) / 3072 * 255, (raylib[0] - wanted[0]) / 3072 * 255;
        require(abs(our_average) < 0.05 && abs(our_average) < abs(their_average), "dithering to % shifts red by %, raylib by %", format, our_average, their_average);

        mine_row, other_row: [64] Vector4;
        largest: float32;
        for y: 0..cast(s32) 47 {
            read_pixels(image_row(ours, y), format, mine_row);
            read_pixels(image_row(other, y), format, other_row);
            for mine_row largest = max(largest, abs(it.x - other_row[it_index].x) * ((1 << depth[0]) - 1));
        }
        require(largest < 2.5, "dithering to % is % steps from raylib", format, largest);
        print("raylib ImageDither to %: red averages % of 255 too high, ours %, pixels at most % steps apart\n",
            format, their_average, our_average, largest);
        release_image(*smooth);
        release_image(*ours);
        release_image(*other);
        Raylib.UnloadImage(theirs);
    }
}

MASK_PIXELS :: u8.[255, 9, 0];

Color_Edit :: struct {
    name: string;
    edit: (image: *Image) -> bool, string;
    change: (color: Color) -> Color;
}

tinted :: (color: Color) -> Color { return color_tint(color, GOLD); }
inverted :: (color: Color) -> Color { return .{255 - color.r, 255 - color.g, 255 - color.b, color.a}; }
contrasted :: (color: Color) -> Color { return color_contrast(color, 0.4); }
brightened :: (color: Color) -> Color { return color_brightness(color, 0.4); }
premultiplied :: (color: Color) -> Color { return color_tint(color, .{color.a, color.a, color.a, 255}); }

largest_step :: (format: PixelFormat) -> s64 {
    if format == .UNCOMPRESSED_R4G4B4A4 return 17;
    return ifx format == .UNCOMPRESSED_R5G6B5 || format == .UNCOMPRESSED_R5G5B5A1 then 9 else 1;
}

check_values_in_every_format :: () {
    edits := Color_Edit.[
        .{"tint", tint_case, tinted}, .{"inversion", invert_case, inverted}, .{"contrast", contrast_case, contrasted},
        .{"brightness", brightness_case, brightened}, .{"premultiplied alpha", premultiply_case, premultiplied},
    ];
    for format: UNCOMPRESSED for test: edits {
        image := noise_image(23, 14, format);
        wanted := image_colors(image);
        for * wanted it.* = test.change(it.*);
        encoded := image_of(23, 14, wanted, format);
        test.edit(*image);
        ours, theirs := image_colors(image), image_colors(encoded);
        for ours {
            other := theirs[it_index];
            largest := max(abs(cast(s64) it.r - other.r), abs(cast(s64) it.g - other.g),
                abs(cast(s64) it.b - other.b), abs(cast(s64) it.a - other.a));
            require(largest <= largest_step(format), "% in % turned pixel % into % instead of %", test.name, format, it_index, it, other);
        }
        array_free(ours);
        array_free(theirs);
        array_free(wanted);
        release_image(*encoded);
        release_image(*image);
    }

    for UNCOMPRESSED {
        image := image_of_grays(3, 1, .[0, 0, 1], it);
        blur_image(*image, 1);
        expect_grays_in_format("a blurred edge", image, .[0.2546296, 0.2854938, 0.3171296]);
        release_image(*image);
        image = image_of_grays(2, 1, .[0, 1], it);
        convolve_image(*image, .[0, 0, 0, 0.2, 0.3, 0.15, 0, 0, 0]);
        expect_grays_in_format("a convolved edge", image, .[0.15, 0.45], 0.65);
        release_image(*image);

        image = noise_image(23, 14, it);
        original := copy_image(image);
        convolve_image(*image, .[0, 0, 0, 0, 1, 0, 0, 0, 0]);
        expect_same_bytes(tprint("identity kernel in %", it), image.pixels, original.pixels);
        dithered := copy_image(original);
        dither_image(*dithered, .UNCOMPRESSED_R5G6B5);
        gap := step_total(dithered)[1] - step_total(original)[1];
        require(abs(gap) * 63 < 24, "dithering from % moved green by % steps in total", it, gap * 63);
        release_image(*dithered);
        color := read_pixel(image, 3, 2);
        replace_image_color(*image, color, WHITE);
        require(read_pixel(image, 3, 2) == WHITE && read_pixel(image, 4, 2) == read_pixel(original, 4, 2), "replacing in % gave %", it, read_pixel(image, 3, 2));
        clear_transparent(*image, BLACK, 2);
        require(read_pixel(image, 4, 2) == BLACK, "clearing in % gave %", it, read_pixel(image, 4, 2));
        release_image(*original);
        release_image(*image);
    }
    print("Values in every format\n");
}

mask_case :: (image: *Image) -> bool, string {
    pixels: [13 * 9] u8;
    for * pixels it.* = MASK_PIXELS[it_index % 3];
    done, error := mask_alpha(image, .{width = 13, height = 9, format = .UNCOMPRESSED_GRAYSCALE, pixels = pixels});
    return done, error;
}

clear_case :: (image: *Image) -> bool, string { done, error := clear_transparent(image, RED, 0.6); return done, error; }
premultiply_case :: (image: *Image) -> bool, string { done, error := premultiply_alpha(image); return done, error; }
tint_case :: (image: *Image) -> bool, string { done, error := tint_image(image, GOLD); return done, error; }
invert_case :: (image: *Image) -> bool, string { done, error := invert_image(image); return done, error; }
contrast_case :: (image: *Image) -> bool, string { done, error := adjust_image_contrast(image, 0.4); return done, error; }
brightness_case :: (image: *Image) -> bool, string { done, error := adjust_image_brightness(image, 0.4); return done, error; }
replace_case :: (image: *Image) -> bool, string { done, error := replace_image_color(image, read_pixel(image.*, 3, 2), RED); return done, error; }
dither_case :: (image: *Image) -> bool, string { done, error := dither_image(image, .UNCOMPRESSED_R5G6B5); return done, error; }
blur_case :: (image: *Image) -> bool, string { done, error := blur_image(image, 2); return done, error; }
kernel_case :: (image: *Image) -> bool, string { done, error := convolve_image(image, .[0.5, 0, 0, 0.5]); return done, error; }

main :: () {
    Raylib.SetTraceLogLevel(7);
    check_clearing();
    check_masks();
    check_overlapping_masks();
    check_premultiplying();
    check_color_edits();
    check_brightness_levels();
    check_color_function_agreement();
    check_kernels();
    check_blurs();
    check_dithering();
    check_values_in_every_format();
    check_edit_rules(Edit_Case.[
        .{name = "masking", edit = mask_case, needs_new_pixels = false},
        .{name = "clearing", edit = clear_case, needs_new_pixels = false},
        .{name = "premultiplying", edit = premultiply_case, needs_new_pixels = false},
        .{name = "tinting", edit = tint_case, needs_new_pixels = false},
        .{name = "inverting", edit = invert_case, needs_new_pixels = false},
        .{name = "contrast", edit = contrast_case, needs_new_pixels = false},
        .{name = "brightness", edit = brightness_case, needs_new_pixels = false},
        .{name = "replacing", edit = replace_case, needs_new_pixels = false},
        .{name = "dithering", edit = dither_case},
        .{name = "blurring", edit = blur_case, needs_new_pixels = false},
        .{name = "convolving", edit = kernel_case, needs_new_pixels = false},
    ]);
    check_raylib_edits();
    check_raylib_blurs();
    check_raylib_dithering();
    print("PASS image effects\n");
}
