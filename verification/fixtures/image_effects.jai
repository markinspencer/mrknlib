#load "image_editing/support.jai";

SMALL :: u8.[10, 20, 30, 40, 50, 60];
MIXED :: Color.[.{200, 100, 50, 128}, .{255, 255, 255, 1}, .{9, 8, 7, 0}, .{1, 2, 3, 255}, .{200, 100, 50, 51}, .{0, 128, 255, 254}];

mixed :: (format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    return image_of(3, 2, MIXED, format);
}

expect_edit :: (name: string, image: *Image, done: bool, error: string, expected: [] Color) {
    accept(name, done, error);
    expect_colors(name, image.*, 3, 2, expected);
    unload_image(image.*);
}

expect_grays :: (name: string, image: *Image, done: bool, error: string, expected: [] u8) {
    accept(name, done, error);
    expect_reds(name, image.*, image.width, image.height, expected);
    unload_image(image.*);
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
    done, error := image_alpha_clear(*image);
    expect_edit("clearing at 0", *image, done, error, Color.[MIXED[0], MIXED[1], BLANK, MIXED[3], MIXED[4], MIXED[5]]);
    image = mixed();
    done, error = image_alpha_clear(*image, RED, 0.2);
    expect_edit("clearing at 0.2", *image, done, error, Color.[MIXED[0], RED, RED, MIXED[3], RED, MIXED[5]]);
    image = mixed();
    done, error = image_alpha_clear(*image, RED, -0.5);
    expect_edit("clearing below 0", *image, done, error, MIXED);
    image = mixed();
    before := image;
    done, error = image_alpha_clear(*image, RED, FLOAT32_NAN);
    expect_refusal("a NaN threshold", *image, before, done, error);
    expect_edit("clearing at 1", *image, image_alpha_clear(*image, RED, 1), "", Color.[RED, RED, RED, RED, RED, RED]);

    image = mixed(.UNCOMPRESSED_R4G4B4A4);
    image_alpha_clear(*image, .{255, 51, 0, 255}, 0.2);
    bits := cast(*u16) image.data.data;
    require(bits[1] == 0xf30f && bits[2] == 0xf30f && bits[4] == 0xf30f && bits[3] == 0x000f, "clearing R4G4B4A4 wrote %", image.data);
    unload_image(image);
    image = mixed(.UNCOMPRESSED_R8G8B8);
    done, error = image_alpha_clear(*image, RED, 0.99);
    accept("clearing an opaque format", done, error);
    require(get_image_color(image, 2, 0) == Color.{9, 8, 7, 255}, "clearing changed an opaque format");
    unload_image(image);
    print("Clearing\n");
}

check_masks :: () {
    mask_colors := Color.[WHITE, BLACK, .{255, 0, 0, 255}, .{0, 255, 0, 0}, .{0, 0, 255, 255}, .{77, 77, 77, 9}];
    opacities := u8.[255, 0, 76, 150, 29, 77];
    mask := image_of(3, 2, mask_colors);
    defer unload_image(mask);
    formats := PixelFormat.[
        .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8A8,
        .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16G16B16A16, .UNCOMPRESSED_R16G16B16A16, .UNCOMPRESSED_R16G16B16A16,
    ];
    for UNCOMPRESSED {
        image := mixed(it);
        colors := load_image_colors(image);
        done, error := image_alpha_mask(*image, mask);
        accept("masking", done, error);
        expect_image(tprint("masked %", it), image, 3, 2, formats[it_index]);
        for * colors it.a = opacities[it_index];
        expect_colors(tprint("masked %", it), image, 3, 2, colors);
        array_free(colors);
        unload_image(image);
    }

    image := mixed();
    done, error := image_alpha_mask(*image, image);
    require(done, "masking an image with itself failed: %", error);
    require(get_image_color(image, 0, 0) == Color.{200, 100, 50, 124}, "masking an image with itself gave %", get_image_color(image, 0, 0));
    before := image;
    narrow := gen_image_color(2, 2, BLANK);
    done, error = image_alpha_mask(*image, narrow);
    expect_refusal("a narrow mask", *image, before, done, error);
    done, error = image_alpha_mask(*image, .{});
    expect_refusal("an empty mask", *image, before, done, error);
    compressed, _ := image_copy(.{data = u8.[1, 2, 3, 4, 5, 6, 7, 8], width = 3, height = 2, format = .COMPRESSED_DXT1_RGB});
    done, error = image_alpha_mask(*image, compressed);
    expect_refusal("a compressed mask", *image, before, done, error);
    unload_image(compressed);
    unload_image(narrow);
    unload_image(image);
    print("Masks\n");
}

check_overlapping_masks :: () {
    for width: s32.[256, 257] {
        tracker := Tracker.{original = context.allocator};
        image: Image;
        {
            push_allocator(track, *tracker);
            image = gen_image_color(width, 1, BLANK);
            image_mipmaps(*image);
        }
        image.data[width + 2] = 255;
        mask := Image.{width = width, height = 1, format = .UNCOMPRESSED_GRAYSCALE, data = array_view(image.data, 3, width)};
        original := image;
        before := image_copy(image);
        defer unload_image(before);
        tracker.refused_request = tracker.requests + 1;
        done, error := image_alpha_mask(*image, mask);
        if !done {
            expect_refusal("refused overlapping mask", *image, original, done, error);
            expect_same_bytes("refused overlapping mask", image.data, before.data);
            done, error = image_alpha_mask(*image, mask);
        }
        accept("overlapping mask", done, error);
        expect_image("overlapping mask", image, width, 1, .UNCOMPRESSED_R8G8B8A8);
        last := get_image_color(image, width - 1, 0);
        require(last == BLACK, "width %: white mask at last pixel gave %", width, last);
        unload_image(image);
        require(tracker.live == 0, "overlapping mask left % allocations", tracker.live);
    }
}

check_premultiplying :: () {
    image := mixed();
    done, error := image_alpha_premultiply(*image);
    expect_edit("premultiplying", *image, done, error, Color.[
        .{100, 50, 25, 128}, .{1, 1, 1, 1}, .{0, 0, 0, 0}, .{1, 2, 3, 255}, .{40, 20, 10, 51}, .{0, 127, 254, 254},
    ]);
    values := Vector4.[.{4, -2, 0.5, 0.25}, .{FLOAT32_INFINITY, 1, 2, 0}];
    image, _ = image_copy(.{data = .{32, cast(*u8) values.data}, width = 2, height = 1, format = .UNCOMPRESSED_R32G32B32A32});
    image_alpha_premultiply(*image);
    results := cast(*Vector4) image.data.data;
    require(same_value(results[0], .{1, -0.5, 0.125, 0.25}) && same_value(results[1], .{0, 0, 0, 0}), "premultiplied floats are % %", results[0], results[1]);
    unload_image(image);
    print("Premultiplying\n");
}

check_color_edits :: () {
    image := mixed();
    done, error := image_color_tint(*image, .{128, 255, 0, 128});
    expect_edit("tinting", *image, done, error, Color.[
        .{100, 100, 0, 64}, .{128, 255, 0, 1}, .{5, 8, 0, 0}, .{1, 2, 0, 128}, .{100, 100, 0, 26}, .{0, 128, 0, 127},
    ]);
    image = mixed();
    done, error = image_color_invert(*image);
    expect_edit("inverting", *image, done, error, Color.[
        .{55, 155, 205, 128}, .{0, 0, 0, 1}, .{246, 247, 248, 0}, .{254, 253, 252, 255}, .{55, 155, 205, 51}, .{255, 127, 0, 254},
    ]);
    image = mixed();
    done, error = image_color_contrast(*image, 50);
    expect_edit("more contrast", *image, done, error, Color.[
        .{255, 66, 0, 128}, .{255, 255, 255, 1}, .{0, 0, 0, 0}, .{0, 0, 0, 255}, .{255, 66, 0, 51}, .{0, 129, 255, 254},
    ]);
    image = mixed();
    done, error = image_color_contrast(*image, -100);
    expect_edit("no contrast", *image, done, error, Color.[
        .{128, 128, 128, 128}, .{128, 128, 128, 1}, .{128, 128, 128, 0}, .{128, 128, 128, 255}, .{128, 128, 128, 51}, .{128, 128, 128, 254},
    ]);
    image = mixed();
    done, error = image_color_brightness(*image, 51);
    expect_edit("brighter", *image, done, error, Color.[
        .{251, 151, 101, 128}, .{255, 255, 255, 1}, .{60, 59, 58, 0}, .{52, 53, 54, 255}, .{251, 151, 101, 51}, .{51, 179, 255, 254},
    ]);
    image = mixed();
    done, error = image_color_brightness(*image, -128);
    expect_edit("darker", *image, done, error, Color.[
        .{72, 0, 0, 128}, .{127, 127, 127, 1}, .{0, 0, 0, 0}, .{0, 0, 0, 255}, .{72, 0, 0, 51}, .{0, 0, 127, 254},
    ]);
    image = mixed();
    done, error = image_color_replace(*image, .{200, 100, 50, 51}, GREEN);
    expect_edit("replacing a color", *image, done, error, Color.[MIXED[0], MIXED[1], MIXED[2], MIXED[3], GREEN, MIXED[5]]);
    image = mixed(.UNCOMPRESSED_R5G6B5);
    image_color_replace(*image, get_image_color(image, 0, 0), BLACK);
    require(image.format == .UNCOMPRESSED_R5G6B5 && get_image_color(image, 0, 0) == BLACK && get_image_color(image, 1, 1) == BLACK && get_image_color(image, 1, 0) == WHITE,
        "replacing in R5G6B5 gave %", image.data);
    unload_image(image);
    image = gray_image(2, 1, u8.[200, 50]);
    done, error = image_format(*image, .UNCOMPRESSED_R32);
    values := cast(*float32) image.data.data;
    image_color_contrast(*image, 100);
    require(abs(values[0] - 1.6372549) < 0.00001 && abs(values[1] + 0.7156863) < 0.00001, "float contrast gave % %", values[0], values[1]);
    image_color_invert(*image);
    require(abs(values[0] + 0.6372549) < 0.00001 && abs(values[1] - 1.7156863) < 0.00001, "float inversion gave % %", values[0], values[1]);
    unload_image(image);
    print("Color edits\n");
}

every_gray :: (format: PixelFormat) -> Image {
    colors: [256] Color;
    for * colors it.* = .{cast(u8) it_index, cast(u8) (255 - it_index), cast,trunc(u8) (it_index * 7), 200};
    return image_of(64, 4, colors, format);
}

brightened_by :: (color: Color, steps: s32) -> Color {
    moved :: (channel: u8, steps: s32) -> u8 { return cast(u8) clamp(channel + clamp(steps, -255, 255), 0, 255); }
    return .{moved(color.r, steps), moved(color.g, steps), moved(color.b, steps), color.a};
}

check_contrast_and_brightness :: () {
    original := every_gray(.UNCOMPRESSED_R8G8B8A8);
    defer unload_image(original);
    colors := load_image_colors(original);
    defer array_free(colors);
    amounts := s32.[-900, -255, -100, -75, -50, -30, -1, 0, 10, 25, 41, 50, 70, 100, 255, 900];
    for amount: amounts for brightness: 0..1 {
        exact, float_image := image_copy(original), every_gray(.UNCOMPRESSED_R32G32B32A32);
        if brightness {
            image_color_brightness(*exact, amount);
            image_color_brightness(*float_image, amount);
        } else {
            image_color_contrast(*exact, amount);
            image_color_contrast(*float_image, amount);
        }
        convert(*float_image, .UNCOMPRESSED_R8G8B8A8);
        for colors {
            wanted := ifx brightness then brightened_by(it, amount) else color_contrast(it, amount / 100.0);
            x, y := cast(s32) (it_index % 64), cast(s32) (it_index / 64);
            result, rounded := get_image_color(exact, x, y), get_image_color(float_image, x, y);
            require(result == wanted, "% at % became % instead of %", it, amount, result, wanted);
            near := abs(cast(s64) rounded.r - wanted.r) <= 1 && abs(cast(s64) rounded.g - wanted.g) <= 1 &&
                abs(cast(s64) rounded.b - wanted.b) <= 1 && rounded.a == wanted.a;
            require(near, "% at % as floats became % instead of %", it, amount, rounded, wanted);
        }
        unload_image(exact);
        unload_image(float_image);
    }
    print("Contrast and brightness of every value\n");
}

expect_convolution :: (name: string, kernel: [] float32, expected: [] u8) {
    image := gray_image(3, 2, SMALL);
    done, error := image_kernel_convolution(*image, kernel);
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
    done, error := image_kernel_convolution(*image, .[0, 0, 0, -1, 0, 1, 0, 0, 0]);
    accept("an edge kernel", done, error);
    expect_colors("a kernel that sums to 0", image, 3, 1, Color.[.{0, 0, 0, 0}, .{40, 80, 100, 0}, .{40, 80, 100, 0}]);
    unload_image(image);
    image = image_of(3, 1, Color.[.{0, 0, 0, 255}, .{0, 0, 0, 255}, .{40, 80, 100, 255}], .UNCOMPRESSED_R8G8B8);
    image_kernel_convolution(*image, .[0, 0, 0, -1, 0, 1, 0, 0, 0]);
    expect_colors("a kernel that sums to 0 without alpha", image, 3, 1, Color.[BLACK, .{40, 80, 100, 255}, .{40, 80, 100, 255}]);
    unload_image(image);

    image = gray_image(3, 1, u8.[51, 102, 204]);
    convert(*image, .UNCOMPRESSED_R32);
    image_kernel_convolution(*image, .[-2.5]);
    values := cast(*float32) image.data.data;
    for float32.[-0.5, -1, -2] require(abs(values[it_index] - it) < 0.00001, "float convolution gave %", values[it_index]);
    before := image;
    zeros: [9] float32;
    for s64.[0, 2, 3, 5, 8] {
        done, error = image_kernel_convolution(*image, array_view(zeros, 0, it));
        expect_refusal(tprint("a kernel of % values", it), *image, before, done, error);
    }
    for float32.[FLOAT32_NAN, FLOAT32_INFINITY] {
        done, error = image_kernel_convolution(*image, .[1, 0, 0, it]);
        expect_refusal("a kernel that is not finite", *image, before, done, error);
    }
    unload_image(image);
    print("Kernels\n");
}

expect_blur :: (name: string, width: s32, height: s32, source: [] u8, radius: s32, expected: [] u8) {
    image := gray_image(width, height, source);
    done, error := image_blur_gaussian(*image, radius);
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
    done, error := image_blur_gaussian(*image, 1);
    accept("a blur with alpha", done, error);
    expect_colors("a blur with alpha", image, 3, 1, Color.[.{179, 179, 179, 103}, .{177, 177, 177, 95}, .{175, 175, 175, 87}]);
    unload_image(image);

    for format: UNCOMPRESSED for s32.[1, 4, 100] {
        image = image_in(17, 9, .{255, 102, 0, 153}, format);
        before := image_copy(image);
        done, error = image_blur_gaussian(*image, it);
        accept("a blur of a plain image", done, error);
        was, now := load_image_colors(before), load_image_colors(image);
        for now require(it == was[it_index], "a blur turned plain % into % in %", was[it_index], it, format);
        array_free(was);
        array_free(now);
        unload_image(before);
        unload_image(image);
    }

    image = image_in(40, 1, .{255, 0, 0, 255}, .UNCOMPRESSED_R32G32B32A32);
    values := cast(*Vector4) image.data.data;
    values[0].x = FLOAT32_NAN;
    values[1].y = FLOAT32_MAX;
    image_blur_gaussian(*image, 2);
    for 10..39 require(same_value(values[it], .{1, 0, 0, 1}), "a blur spread one bad pixel to %, %", it, values[it]);
    before := image;
    done, error = image_blur_gaussian(*image, -1);
    expect_refusal("a negative radius", *image, before, done, error);
    unload_image(image);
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

DITHER_BITS :: [4] s32.[.[5, 6, 5, 0], .[5, 5, 5, 1], .[4, 4, 4, 4]];

dither_to :: (image: *Image, format: PixelFormat) -> bool, error: string {
    bits := DITHER_BITS[format_row(format)];
    done, error := image_dither(image, bits[0], bits[1], bits[2], bits[3]);
    return done, error;
}

check_dithering :: () {
    image := gray_image(3, 2, u8.[110, 110, 110, 110, 110, 110]);
    done, error := image_dither(*image, 4, 4, 4, 4);
    accept("dithering a gray", done, error);
    expect_image("a dithered gray", image, 3, 2, .UNCOMPRESSED_R4G4B4A4);
    bits := cast(*u16) image.data.data;
    for u16.[0x666f, 0x777f, 0x666f, 0x777f, 0x666f, 0x777f] {
        require(bits[it_index] == it, "dithered pixel % is % instead of %", it_index, formatInt(bits[it_index], base = 16), formatInt(it, base = 16));
    }
    unload_image(image);

    limits := float64.[31, 63, 31, 31, 31, 31, 15, 15, 15];
    for format: PixelFormat.[.UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4] {
        colors: [64 * 48] Color;
        for * colors it.* = .{cast(u8) (100 + it_index % 40), 77, cast(u8) (130 + it_index % 29), 255};
        image = image_of(64, 48, colors);
        wanted := step_total(image);
        done, error = dither_to(*image, format);
        accept("dithering", done, error);
        result := step_total(image);
        for channel: 0..2 {
            missing := (result[channel] - wanted[channel]) * limits[format_row(format) * 3 + channel];
            require(abs(missing) < 64, "dithering to % moved channel % by % steps in total", format, channel, missing);
        }
        again := image_copy(image);
        dither_to(*again, format);
        expect_same_bytes("dithering twice", again.data, image.data);
        unload_image(again);
        unload_image(image);
    }

    image = image_of(4, 1, Color.[.{0, 0, 0, 50}, .{0, 0, 0, 51}, .{0, 0, 0, 0}, WHITE]);
    image_dither(*image, 5, 5, 5, 1);
    bits = cast(*u16) image.data.data;
    require(bits[0] == 0 && bits[1] == 1 && bits[2] == 0 && bits[3] == 0xffff, "dithered alpha gave %", image.data);
    unload_image(image);

    floats := Vector4.[.{FLOAT32_NAN, FLOAT32_INFINITY, -9, 1}, .{0, 1, 0, 1}, .{0, 1, 0, 1}];
    image, _ = image_copy(.{data = .{48, cast(*u8) floats.data}, width = 3, height = 1, format = .UNCOMPRESSED_R32G32B32A32});
    image_dither(*image, 5, 6, 5, 0);
    bits = cast(*u16) image.data.data;
    for 0..2 require(bits[it] == 0x07e0, "a dithered float is %", formatInt(bits[it], base = 16));
    unload_image(image);

    image = mixed();
    before := image;
    for bits: [4] s32.[.[8, 8, 8, 8], .[8, 8, 8, 0], .[5, 6, 5, 1], .[5, 5, 5, 0], .[6, 5, 5, 0], .[4, 4, 4, 0], .[0, 0, 0, 0], .[-5, 6, 5, 0]] {
        done, error = image_dither(*image, bits[0], bits[1], bits[2], bits[3]);
        expect_refusal(tprint("dithering to % bits", bits), *image, before, done, error);
    }
    unload_image(image);
    print("Dithering\n");
}

format_row :: (format: PixelFormat) -> s64 {
    if format == .UNCOMPRESSED_R5G6B5 return 0;
    return ifx format == .UNCOMPRESSED_R5G5B5A1 then 1 else 2;
}

check_brightness_levels :: () {
    image := gen_image_color(2, 2, .{100, 100, 100, 255});
    defer unload_image(image);
    image_mipmaps(*image);
    done, error := image_color_brightness(*image, 51);
    accept("adding 51 steps", done, error);
    gray := Color.{151, 151, 151, 255};
    expect_colors("adding 51 steps", image, 2, 2, .[gray, gray, gray, gray]);
    _, stale := image_level(image, 1);
    require(!stale, "adding 51 steps kept a stale mip level");
    done, error = image_mipmaps(*image);
    accept("rebuilding levels after brightness", done, error);
    expect_colors("rebuilt gray level", image_level(image, 1), 1, 1, .[gray]);
}

Totals :: struct {
    gray, tint, invert, contrast, brightness, replace, clear, mask, premultiply, kernel: Difference;
}

compare_edit :: (total: *Difference, name: string, ours: *Image, theirs: *Raylib.Image, lowest: s64, highest: s64) {
    compare_with_raylib(total, tprint("% in %", name, ours.format), ours.*, theirs.*, lowest, highest);
    unload_image(ours.*);
    Raylib.UnloadImage(theirs.*);
}

check_raylib_edits :: () {
    totals: Totals;
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8] {
        is_gray := format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_GRAY_ALPHA;
        slack := ifx is_gray then 2 else 1;
        source := noise_image(61, 47, format);
        defer unload_image(source);
        reference := raylib_copy(source);
        defer Raylib.UnloadImage(reference);

        ours, theirs := image_copy(source), Raylib.ImageCopy(reference);
        image_color_grayscale(*ours); Raylib.ImageColorGrayscale(*theirs);
        compare_edit(*totals.gray, "ImageColorGrayscale", *ours, *theirs, 0, 1);

        for Color.[.{255, 128, 3, 200}, .{90, 90, 90, 255}] {
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_color_tint(*ours, it); Raylib.ImageColorTint(*theirs, raylib_color(it));
            compare_edit(*totals.tint, "ImageColorTint", *ours, *theirs, 0, slack);
        }
        ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
        image_color_invert(*ours); Raylib.ImageColorInvert(*theirs);
        compare_edit(*totals.invert, "ImageColorInvert", *ours, *theirs, 0, 1);

        for s32.[-100, -40, 0, 25, 100, 300] {
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_color_contrast(*ours, it); Raylib.ImageColorContrast(*theirs, it);
            compare_edit(*totals.contrast, "ImageColorContrast", *ours, *theirs, 0, slack);
        }
        for s32.[-255, -60, 0, 51, 255] {
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_color_brightness(*ours, it); Raylib.ImageColorBrightness(*theirs, it);
            compare_edit(*totals.brightness, "ImageColorBrightness", *ours, *theirs, -1, 1);
        }
        if format != .UNCOMPRESSED_GRAY_ALPHA {
            target := get_image_color(source, 5, 3);
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_color_replace(*ours, target, .{40, 40, 40, 255}); Raylib.ImageColorReplace(*theirs, raylib_color(target), .{40, 40, 40, 255});
            compare_edit(*totals.replace, "ImageColorReplace", *ours, *theirs, 0, 1);
        }
        for float32.[0, 0.3, 0.77, 1] {
            if format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_R8G8B8 continue;
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_alpha_clear(*ours, .{40, 40, 40, 17}, it); Raylib.ImageAlphaClear(*theirs, .{40, 40, 40, 17}, it);
            compare_edit(*totals.clear, "ImageAlphaClear", *ours, *theirs, 0, 0);
        }
        if format != .UNCOMPRESSED_GRAY_ALPHA {
            mask := raylib_copy(source);
            Raylib.ImageFlipVertical(*mask);
            flipped := image_copy(source);
            image_flip_vertical(*flipped);
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_alpha_mask(*ours, flipped); Raylib.ImageAlphaMask(*theirs, mask);
            compare_edit(*totals.mask, "ImageAlphaMask", *ours, *theirs, 0, 1);
            unload_image(flipped);
            Raylib.UnloadImage(mask);
        }
        ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
        image_alpha_premultiply(*ours); Raylib.ImageAlphaPremultiply(*theirs);
        compare_edit(*totals.premultiply, "ImageAlphaPremultiply", *ours, *theirs, 0, slack);

        kernels := [] float32.[
            .[0, -1, 0, -1, 5, -1, 0, -1, 0], .[0.5, 0.25, 0.125, 0.125], .[1, 2, 1, 0, 0, 0, -1, -2, -1],
            .[0.1, 0, 0, 0, 0.1, 0, 0.1, 0, 0, 0, 0, 0, 0.3, 0, 0, 0, 0.1, 0, 0.1, 0, 0.1, 0, 0, 0, 0.1],
        ];
        for kernels {
            ours, theirs = image_copy(source), Raylib.ImageCopy(reference);
            image_kernel_convolution(*ours, it); Raylib.ImageKernelConvolution(*theirs, it.data, xx it.count);
            compare_edit(*totals.kernel, "ImageKernelConvolution", *ours, *theirs, 0, slack);
        }
    }
    report("ImageColorGrayscale", totals.gray);
    report("ImageColorTint", totals.tint);
    report("ImageColorInvert", totals.invert);
    report("ImageColorContrast", totals.contrast);
    report("ImageColorBrightness", totals.brightness);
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
        image_blur_gaussian(*image, it); Raylib.ImageBlurGaussian(*theirs, it);
        compare_edit(*opaque, "ImageBlurGaussian", *image, *theirs, 0, 5);

        image = noise_image(61, 47);
        theirs = raylib_copy(image);
        image_blur_gaussian(*image, it); Raylib.ImageBlurGaussian(*theirs, it);
        ours, other := cast(*Color) image.data.data, cast(*Raylib.Color) theirs.data;
        for 0..61 * 47 - 1 {
            alpha_difference := cast(s64) ours[it].a - other[it].a;
            red_difference := (cast(s64) ours[it].r * ours[it].a - cast(s64) other[it].r * other[it].a) / 255;
            require(alpha_difference >= 0 && alpha_difference <= 4, "blurred alpha % is %, raylib gave %", it, ours[it].a, other[it].a);
            require(red_difference >= 0 && red_difference <= 5, "blurred pixel % is %, raylib gave %", it, ours[it], other[it]);
            count_difference(*alpha, alpha_difference);
            count_difference(*premultiplied, red_difference);
        }
        unload_image(image);
        Raylib.UnloadImage(theirs);
    }
    report("ImageBlurGaussian of opaque images", opaque);
    report("ImageBlurGaussian alpha", alpha);
    report("ImageBlurGaussian red times alpha", premultiplied);
}

check_raylib_dithering :: () {
    for format: PixelFormat.[.UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4] {
        depth := DITHER_BITS[it_index];
        smooth := gen_image_gradient_linear(64, 48, 57, .{40, 200, 90, 255}, .{220, 60, 130, 255});
        theirs := raylib_copy(smooth);
        ours := image_copy(smooth);
        dither_to(*ours, format);
        Raylib.ImageDither(*theirs, depth[0], depth[1], depth[2], depth[3]);
        other, error := image_copy(.{data = bytes_of(theirs), width = 64, height = 48, format = format});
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
        unload_image(smooth);
        unload_image(ours);
        unload_image(other);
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
brightened :: (color: Color) -> Color { return brightened_by(color, 102); }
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
        wanted := load_image_colors(image);
        for * wanted it.* = test.change(it.*);
        encoded := image_of(23, 14, wanted, format);
        test.edit(*image);
        ours, theirs := load_image_colors(image), load_image_colors(encoded);
        for ours {
            other := theirs[it_index];
            largest := max(abs(cast(s64) it.r - other.r), abs(cast(s64) it.g - other.g),
                abs(cast(s64) it.b - other.b), abs(cast(s64) it.a - other.a));
            require(largest <= largest_step(format), "% in % turned pixel % into % instead of %", test.name, format, it_index, it, other);
        }
        array_free(ours);
        array_free(theirs);
        array_free(wanted);
        unload_image(encoded);
        unload_image(image);
    }

    for UNCOMPRESSED {
        image := image_of_grays(3, 1, .[0, 0, 1], it);
        image_blur_gaussian(*image, 1);
        expect_grays_in_format("a blurred edge", image, .[0.2546296, 0.2854938, 0.3171296]);
        unload_image(image);
        image = image_of_grays(2, 1, .[0, 1], it);
        image_kernel_convolution(*image, .[0, 0, 0, 0.2, 0.3, 0.15, 0, 0, 0]);
        expect_grays_in_format("a convolved edge", image, .[0.15, 0.45], 0.65);
        unload_image(image);

        image = noise_image(23, 14, it);
        original := image_copy(image);
        image_kernel_convolution(*image, .[0, 0, 0, 0, 1, 0, 0, 0, 0]);
        expect_same_bytes(tprint("identity kernel in %", it), image.data, original.data);
        dithered := image_copy(original);
        image_dither(*dithered, 5, 6, 5, 0);
        gap := step_total(dithered)[1] - step_total(original)[1];
        require(abs(gap) * 63 < 24, "dithering from % moved green by % steps in total", it, gap * 63);
        unload_image(dithered);
        color := get_image_color(image, 3, 2);
        image_color_replace(*image, color, WHITE);
        require(get_image_color(image, 3, 2) == WHITE && get_image_color(image, 4, 2) == get_image_color(original, 4, 2), "replacing in % gave %", it, get_image_color(image, 3, 2));
        image_alpha_clear(*image, BLACK, 2);
        require(get_image_color(image, 4, 2) == BLACK, "clearing in % gave %", it, get_image_color(image, 4, 2));
        unload_image(original);
        unload_image(image);
    }
    print("Values in every format\n");
}

mask_case :: (image: *Image) -> bool, string {
    pixels: [13 * 9] u8;
    for * pixels it.* = MASK_PIXELS[it_index % 3];
    done, error := image_alpha_mask(image, .{width = 13, height = 9, format = .UNCOMPRESSED_GRAYSCALE, data = pixels});
    return done, error;
}

clear_case :: (image: *Image) -> bool, string { done, error := image_alpha_clear(image, RED, 0.6); return done, error; }
premultiply_case :: (image: *Image) -> bool, string { done, error := image_alpha_premultiply(image); return done, error; }
tint_case :: (image: *Image) -> bool, string { done, error := image_color_tint(image, GOLD); return done, error; }
invert_case :: (image: *Image) -> bool, string { done, error := image_color_invert(image); return done, error; }
contrast_case :: (image: *Image) -> bool, string { done, error := image_color_contrast(image, 40); return done, error; }
brightness_case :: (image: *Image) -> bool, string { done, error := image_color_brightness(image, 102); return done, error; }
replace_case :: (image: *Image) -> bool, string { done, error := image_color_replace(image, get_image_color(image.*, 3, 2), RED); return done, error; }
dither_case :: (image: *Image) -> bool, string { done, error := image_dither(image, 5, 6, 5, 0); return done, error; }
blur_case :: (image: *Image) -> bool, string { done, error := image_blur_gaussian(image, 2); return done, error; }
kernel_case :: (image: *Image) -> bool, string { done, error := image_kernel_convolution(image, .[0.5, 0, 0, 0.5]); return done, error; }

main :: () {
    Raylib.SetTraceLogLevel(7);
    check_clearing();
    check_masks();
    check_overlapping_masks();
    check_premultiplying();
    check_color_edits();
    check_brightness_levels();
    check_contrast_and_brightness();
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
