#load "image_editing/support.jai";

SMALL :: u8.[10, 20, 30, 40, 50, 60];

small :: () -> Image {
    return gray_image(3, 2, SMALL);
}

expect_edit :: (name: string, image: *Image, done: bool, error: string, width: s32, height: s32, expected: [] u8) {
    accept(name, done, error);
    expect_reds(name, image.*, width, height, expected);
    release_image(image);
}

expect_refusal :: (name: string, image: *Image, before: Image, done: bool, error: string) {
    require(!done && error.count > 0, "% gave no error", name);
    require(same_fields(image.*, before), "% changed the image", name);
}

check_regions :: () {
    image := small();
    defer release_image(*image);
    region, error := image_region(image, .{1, 0, 2, 2});
    require(!error, "a region failed: %", error);
    expect_reds("region", region, 2, 2, u8.[20, 30, 50, 60]);
    region.pixels[0] = 99;
    require(image.pixels[1] == 20, "a region shares pixels with its image");
    release_image(*region);
    region, error = image_region(image, .{0.9, 1.9, 2.9, 1.5});
    require(!error, "a region with fractions failed: %", error);
    expect_reds("region with fractions", region, 2, 1, u8.[40, 50]);
    release_image(*region);
    region, error = image_region(image, .{0, 0, 3, 2});
    expect_reds("whole region", region, 3, 2, SMALL);
    release_image(*region);

    outside := Rectangle.[
        .{-1, 0, 2, 1}, .{-0.5, 0, 2, 1}, .{0, -0.5, 1, 1}, .{2, 0, 2, 1}, .{0, 1, 1, 2}, .{3, 0, 1, 1}, .{0, 0, 0.9, 1},
        .{0, 0, 1, 0}, .{0, 0, -1, 1}, .{FLOAT32_NAN, 0, 1, 1}, .{0, 0, FLOAT32_INFINITY, 1}, .{FLOAT32_MAX, 0, 1, 1},
        .{0, 0, FLOAT32_MAX, 1},
    ];
    for outside {
        region, error = image_region(image, it);
        expect_no_image(tprint("region %", it), region, error);
    }
    print("Regions\n");
}

expect_crop :: (rectangle: Rectangle, width: s32, height: s32, expected: [] u8) {
    image := small();
    done, error := crop_image(*image, rectangle);
    expect_edit(tprint("crop %", rectangle), *image, done, error, width, height, expected);
}

check_crops :: () {
    expect_crop(.{1, 1, 2, 1}, 2, 1, u8.[50, 60]);
    expect_crop(.{-1, 1, 3, 9}, 2, 1, u8.[40, 50]);
    expect_crop(.{2, -5, 100, 6}, 1, 1, u8.[30]);
    expect_crop(.{-0.5, 0, 2, 1}, 1, 1, u8.[10]);
    expect_crop(.{0.7, 0, 2, 1}, 2, 1, u8.[10, 20]);
    expect_crop(.{-9, -9, FLOAT32_MAX, FLOAT32_MAX}, 3, 2, SMALL);

    image := small();
    before := image;
    outside := Rectangle.[
        .{3, 0, 2, 2}, .{0, 2, 1, 1}, .{-2, 0, 2, 1}, .{0, 0, 0, 1}, .{0, 0, 1, -1}, .{2.5, 0, 9, 1}, .{0, 0, 0.5, 1},
        .{0, FLOAT32_NAN, 1, 1}, .{-FLOAT32_INFINITY, 0, FLOAT32_INFINITY, 1}, .{FLOAT32_MAX, 0, FLOAT32_MAX, 1},
        .{-FLOAT32_MAX, 0, FLOAT32_MAX, 1},
    ];
    for outside {
        done, error := crop_image(*image, it);
        expect_refusal(tprint("crop %", it), *image, before, done, error);
    }
    expect_reds("image after refused crops", image, 3, 2, SMALL);
    release_image(*image);
    print("Crops\n");
}

check_canvases :: () {
    image := small();
    done, error := resize_canvas(*image, 5, 4, 1, 2, WHITE);
    expect_edit("larger canvas", *image, done, error, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 255, 255, 255, 255,
        255, 10, 20, 30, 255,
        255, 40, 50, 60, 255,
    ]);
    image = small();
    done, error = resize_canvas(*image, 2, 3, -2, -1, WHITE);
    expect_edit("moved off the corner", *image, done, error, 2, 3, u8.[60, 255, 255, 255, 255, 255]);
    image = small();
    done, error = resize_canvas(*image, 3, 2, 1, 0, WHITE);
    expect_edit("moved on a canvas of the same size", *image, done, error, 3, 2, u8.[255, 10, 20, 255, 40, 50]);
    for s32.[3, -3, 2147483647, -2147483648] {
        image = small();
        done, error = resize_canvas(*image, 3, 1, it, it, GRAY);
        expect_edit(tprint("moved away by %", it), *image, done, error, 3, 1, u8.[130, 130, 130]);
    }

    image = small();
    before := image;
    for s32.[0, -1, -2147483648] {
        done, error = resize_canvas(*image, it, 2);
        expect_refusal("a bad canvas width", *image, before, done, error);
        done, error = resize_canvas(*image, 2, it);
        expect_refusal("a bad canvas height", *image, before, done, error);
    }
    done, error = resize_canvas(*image, 2147483647, 2147483647);
    expect_refusal("a huge canvas", *image, before, done, error);

    done, error = pad_to_power_of_two(*image, WHITE);
    expect_edit("padded image", *image, done, error, 4, 2, u8.[10, 20, 30, 255, 40, 50, 60, 255]);
    sizes := s32.[1, 1, 1, 3, 4, 4, 5, 8, 129, 256, 128, 128, 1025, 2048];
    for 0..sizes.count / 2 - 1 {
        source, padded := sizes[it * 2], sizes[it * 2 + 1];
        if source == 1 padded = 1;
        image = create_image(source, 1, RED);
        done, error = pad_to_power_of_two(*image);
        accept("padding", done, error);
        expect_image("padded width", image, padded, 1, .UNCOMPRESSED_R8G8B8A8);
        release_image(*image);
    }
    print("Canvases\n");
}

FRAMED_ALPHAS :: u8.[
    0, 0, 0, 0, 0,
    0, 0, 51, 0, 0,
    0, 102, 255, 0, 0,
    0, 0, 0, 0, 0,
];

framed :: (format: PixelFormat) -> Image {
    colors: [20] Color;
    for * colors it.* = .{cast(u8) (it_index * 10), 7, 9, FRAMED_ALPHAS[it_index]};
    return image_of(5, 4, colors, format);
}

expect_border :: (threshold: float32, x: float32, y: float32, width: float32, height: float32) {
    image := framed(.UNCOMPRESSED_R8G8B8A8);
    border, error := image_alpha_border(image, threshold);
    require(!error, "the border at % failed: %", threshold, error);
    require(border.x == x && border.y == y && border.width == width && border.height == height, "the border at % is %", threshold, border);
    done, trim_error := trim_transparent(*image, threshold);
    accept("trimming", done, trim_error);
    require(image.width == cast(s32) width && image.height == cast(s32) height, "trimmed to % by % at %", image.width, image.height, threshold);
    first := read_pixel(image, 0, 0);
    require(first.r == cast(u8) ((y * 5 + x) * 10), "trimming at % kept the wrong corner %", threshold, first);
    release_image(*image);
}

check_alpha_borders :: () {
    expect_border(0, 1, 1, 2, 2);
    expect_border(0.19, 1, 1, 2, 2);
    expect_border(0.2, 1, 2, 2, 1);
    expect_border(0.4, 2, 2, 1, 1);
    expect_border(0.99, 2, 2, 1, 1);
    expect_border(-1, 0, 0, 5, 4);

    image := framed(.UNCOMPRESSED_R8G8B8A8);
    before := image;
    for float32.[1, 2, FLOAT32_INFINITY, FLOAT32_NAN] {
        border, error := image_alpha_border(image, it);
        require(error.count > 0 && border.width == 0 && border.height == 0, "a threshold of % gave %", it, border);
        done, trim_error := trim_transparent(*image, it);
        expect_refusal("trimming to nothing", *image, before, done, trim_error);
    }
    release_image(*image);

    for UNCOMPRESSED {
        image = framed(it);
        border, error := image_alpha_border(image);
        opaque := it != .UNCOMPRESSED_GRAY_ALPHA && it != .UNCOMPRESSED_R5G5B5A1 && it != .UNCOMPRESSED_R4G4B4A4 && it != .UNCOMPRESSED_R8G8B8A8 && it != .UNCOMPRESSED_R32G32B32A32 && it != .UNCOMPRESSED_R16G16B16A16;
        width: float32 = ifx opaque then 5 else 2;
        require(!error && border.width == width, "the border in % is % %", it, border, error);
        release_image(*image);
    }
    print("Alpha borders\n");
}

check_flips_and_turns :: () {
    image := small();
    done, error := flip_image(*image, .LEFT_RIGHT);
    expect_edit("left and right swapped", *image, done, error, 3, 2, u8.[30, 20, 10, 60, 50, 40]);
    image = small();
    done, error = flip_image(*image, .TOP_BOTTOM);
    expect_edit("top and bottom swapped", *image, done, error, 3, 2, u8.[40, 50, 60, 10, 20, 30]);

    turns := s32.[1, -3, 5, 2147483645, -1, 3, 2147483647, 2, -2, -2147483646, 0, 4, -2147483648];
    for turns {
        image = small();
        done, error = turn_image(*image, it);
        name := tprint("% quarter turns", it);
        if it_index < 4 expect_edit(name, *image, done, error, 2, 3, u8.[40, 10, 50, 20, 60, 30]);
        else if it_index < 7 expect_edit(name, *image, done, error, 2, 3, u8.[30, 60, 20, 50, 10, 40]);
        else if it_index < 10 expect_edit(name, *image, done, error, 3, 2, u8.[60, 50, 40, 30, 20, 10]);
        else expect_edit(name, *image, done, error, 3, 2, SMALL);
    }

    sizes := s32.[1, 1, 1, 7, 7, 1, 13, 8, 700, 3, 3, 700];
    for format: UNCOMPRESSED for size: 0..sizes.count / 2 - 1 {
        image = noise_image(sizes[size * 2], sizes[size * 2 + 1], format);
        original := copy_image(image);
        for Image_Flip.[.LEFT_RIGHT, .TOP_BOTTOM] {
            flip_image(*image, it);
            flip_image(*image, it);
            expect_same_bytes("two flips", image.pixels, original.pixels);
        }
        turn_image(*image, 1);
        turn_image(*image, -1);
        expect_same_bytes("a turn there and back", image.pixels, original.pixels);
        for 1..4 turn_image(*image);
        expect_same_bytes("four turns", image.pixels, original.pixels);
        release_image(*image);
        release_image(*original);
    }
    print("Flips and turns\n");
}

check_quarter_rotations :: () {
    for format: UNCOMPRESSED for quarters: cast(s32) -5..cast(s32) 5 {
        turned := noise_image(13, 8, format);
        rotated := copy_image(turned);
        turn_image(*turned, quarters);
        done, error := rotate_image(*rotated, quarters * PI / 2);
        accept("a quarter rotation", done, error);
        expect_image("a quarter rotation", rotated, turned.width, turned.height, format);
        expect_same_bytes(tprint("% rotated by % quarters", format, quarters), rotated.pixels, turned.pixels);
        release_image(*turned);
        release_image(*rotated);
    }
    print("Quarter rotations\n");
}

ramp :: (width: s32, height: s32) -> Image {
    image := create_image(width, height, BLANK, .UNCOMPRESSED_GRAYSCALE);
    for * image.pixels it.* = cast(u8) (10 + 2 * (it_index % width) + 3 * (it_index / width));
    return image;
}

check_ramp_rotations :: () {
    checked, lost_pixels := 0, 0;
    largest_ours, largest_theirs: float64;
    for degrees: s32.[1, 30, 45, 77, 120, 200, 301, -40, 725] {
        image := ramp(41, 23);
        theirs := raylib_copy(image);
        done, error := rotate_image(*image, degrees * PI / 180);
        accept("rotation", done, error);
        Raylib.ImageRotate(*theirs, degrees);
        require(image.width == theirs.width && image.height == theirs.height, "% degrees gave % by %, raylib gave % by %",
            degrees, image.width, image.height, theirs.width, theirs.height);
        expected := bytes_of(theirs);
        sine, cosine := sin(degrees * PI64 / 180), cos(degrees * PI64 / 180);
        for image.pixels {
            x := it_index % image.width - image.width / 2.0;
            y := it_index / image.width - image.height / 2.0;
            corner_x := x * cosine + y * sine + 20.5;
            corner_y := y * cosine - x * sine + 11.5;
            center_x := (x + 0.5) * cosine + (y + 0.5) * sine + 20;
            center_y := (y + 0.5) * cosine - (x + 0.5) * sine + 11;
            if center_x > -0.49 && center_x < 40.49 && center_y > -0.49 && center_y < 22.49 {
                wanted := 10 + 2 * clamp(center_x, 0, 40) + 3 * clamp(center_y, 0, 22);
                largest_ours = max(largest_ours, abs(it - wanted));
                checked += 1;
            } else if center_x < -0.51 || center_x > 40.51 || center_y < -0.51 || center_y > 22.51 {
                require(it == 0, "% degrees left % outside the picture", degrees, it);
            }
            if corner_x > 0.01 && corner_x < 39.99 && corner_y > 0.01 && corner_y < 21.99 {
                wanted := 10 + 2 * corner_x + 3 * corner_y;
                largest_theirs = max(largest_theirs, abs(expected[it_index] - wanted));
            }
        }
        release_image(*image);
        Raylib.UnloadImage(theirs);
    }
    require(largest_ours < 0.51, "a rotated ramp is off by %", largest_ours);
    require(largest_theirs < 1.01, "raylib does not sample at pixel corners, off by %", largest_theirs);

    image := ramp(41, 23);
    theirs := raylib_copy(image);
    Raylib.ImageRotate(*theirs, 180);
    for bytes_of(theirs) if !it lost_pixels += 1;
    Raylib.UnloadImage(theirs);
    release_image(*image);
    print("raylib ImageRotate: % ramp pixels within % of the exact value, raylib within % of the value half a pixel away\n",
        checked, largest_ours, largest_theirs);
    print("raylib ImageRotate by 180 degrees blanks % of 943 pixels, turn_image none\n", lost_pixels);
}

check_rotation_edges :: () {
    for format: UNCOMPRESSED {
        image := create_image(9, 5, WHITE, format);
        done, error := rotate_image(*image, 0.5);
        accept("rotation of a white image", done, error);
        colors := image_colors(image);
        white := 0;
        for colors {
            require(it == WHITE || (it.r == 0 && it.g == 0 && it.b == 0), "% rotation blends the edge into %", format, it);
            if it == WHITE white += 1;
        }
        require(white >= 40 && white <= 50, "a rotated 9 by 5 image has % white pixels", white);
        array_free(colors);
        release_image(*image);
    }

    image := half_hidden(9, 5);
    rotate_image(*image, 0.7);
    expect_only_red("rotation", image);
    release_image(*image);

    image = small();
    before := image;
    for float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
        done, error := rotate_image(*image, it);
        expect_refusal("a bad angle", *image, before, done, error);
    }
    for float32.[FLOAT32_MAX, -1000000, FLOAT32_MIN, 0] {
        done, error := rotate_image(*image, it);
        accept("an extreme angle", done, error);
    }
    release_image(*image);
    image = gray_image(1, 1, u8.[77]);
    done, error := rotate_image(*image, 0.7);
    expect_edit("one rotated pixel", *image, done, error, 1, 1, u8.[77]);
    print("Rotation edges\n");
}

half_hidden :: (width: s32, height: s32) -> Image {
    image := create_image(width, height, .{255, 0, 0, 255});
    colors := cast(*Color) image.pixels.data;
    for y: 0..height - 1 for x: width / 2..width - 1 colors[y * width + x] = .{0, 0, 255, 0};
    return image;
}

Hiding_Edit :: struct {
    name: string;
    apply: (image: *Image);
}

check_hidden_colors_without_a_value :: () {
    edits := Hiding_Edit.[
        .{"resizing", (image: *Image) { resize_image(image, 5, 5); }},
        .{"rotating", (image: *Image) { rotate_image(image, 0.3); }},
        .{"blurring", (image: *Image) { blur_image(image, 1); }},
        .{"mip levels", (image: *Image) { build_mip_levels(image); }},
    ];
    HIDDEN_PIXEL :: 27;
    for format: PixelFormat.[.UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16G16B16A16] for bad: float32.[FLOAT32_INFINITY, FLOAT32_NAN] for edits {
        image := create_image(8, 8, WHITE, format);
        defer release_image(*image);
        pixel_size := bytes_per_pixel(format);
        write_pixels(array_view(image.pixels, HIDDEN_PIXEL * pixel_size, pixel_size), format, Vector4.[.{bad, bad, bad, 0}]);

        it.apply(*image);
        pixels := NewArray(image.pixels.count / pixel_size, Vector4,, temp);
        read_pixels(image.pixels, format, pixels);
        for pixel: pixels if pixel.w > 0 {
            is_white := abs(pixel.x - 1) < 0.001 && abs(pixel.y - 1) < 0.001 && abs(pixel.z - 1) < 0.001;
            require(is_white, "% % with a hidden % shows %", it.name, format, bad, pixel);
        }
    }
    print("Hidden colors without a value\n");
}

check_far_pixels :: () {
    LENGTH :: 8_500_001;
    ANGLE_WITHOUT_EFFECT :: 0.00000001;
    for is_tall: bool.[false, true] {
        image := create_image(xx ifx is_tall then 1 else LENGTH, xx ifx is_tall then LENGTH else 1, format = .UNCOMPRESSED_GRAYSCALE);
        for * image.pixels it.* = ifx it_index & 1 then 200 else 20;
        done, error := rotate_image(*image, ANGLE_WITHOUT_EFFECT);
        accept("rotation of a long image", done, error);
        require(image.pixels.count == LENGTH, "a long image became % by %", image.width, image.height);
        for image.pixels require(it == ifx it_index & 1 then 200 else 20, "pixel % of a long image is %", it_index, it);
        release_image(*image);
    }
    print("Far pixels\n");
}

expect_only_red :: (name: string, image: Image) {
    colors := image_colors(image);
    partly := 0;
    for colors {
        if it.a require(it.r == 255 && it.g == 0 && it.b == 0, "% let a hidden color through: %", name, it);
        if it.a && it.a < 255 partly += 1;
    }
    require(partly > 0, "% has no partly clear pixel", name);
    array_free(colors);
}

expect_resize :: (name: string, width: s32, height: s32, source: [] u8, new_width: s32, new_height: s32, expected: [] u8, filter: Resize_Filter = .BICUBIC) {
    image := gray_image(width, height, source);
    done, error := resize_image(*image, new_width, new_height, filter);
    expect_edit(name, *image, done, error, new_width, new_height, expected);
}

check_resizes :: () {
    expect_resize("grown row", 2, 1, u8.[100, 228], 4, 1, u8.[91, 126, 202, 237]);
    expect_resize("grown column", 1, 2, u8.[100, 228], 1, 4, u8.[91, 126, 202, 237]);
    expect_resize("shrunk row", 4, 1, u8.[50, 50, 50, 250], 2, 1, u8.[46, 150]);
    expect_resize("shrunk column", 1, 4, u8.[50, 250, 50, 50], 1, 2, u8.[128, 76]);
    expect_resize("shrunk by a fraction", 5, 1, u8.[10, 20, 30, 40, 50], 2, 1, u8.[18, 42]);
    expect_resize("grown and shrunk", 2, 4, u8.[50, 178, 50, 178, 50, 178, 50, 178], 4, 2, u8.[41, 76, 152, 187, 41, 76, 152, 187]);
    expect_resize("clamped overshoot", 2, 1, u8.[0, 255], 4, 1, u8.[0, 52, 203, 255]);
    expect_resize("same size", 3, 2, SMALL, 3, 2, SMALL);

    expect_resize("nearest smaller row", 5, 1, u8.[10, 20, 30, 40, 50], 2, 1, u8.[10, 30], .NEAREST);
    expect_resize("nearest larger row", 5, 1, u8.[10, 20, 30, 40, 50], 7, 1, u8.[10, 10, 20, 30, 30, 40, 50], .NEAREST);
    expect_resize("nearest both ways", 3, 2, SMALL, 2, 4, u8.[10, 20, 10, 20, 40, 50, 40, 50], .NEAREST);

    sizes := s32.[1, 1, 7, 5, 1, 1, 3000, 2, 1000, 3, 1, 1, 1, 900, 1, 1, 9, 1, 1, 9, 700, 1, 3, 40, 2, 2, 1, 700];
    for format: UNCOMPRESSED for 0..sizes.count / 4 - 1 {
        size := array_view(sizes, it * 4, 4);
        for filter: Resize_Filter.[.BICUBIC, .NEAREST] {
            image := create_image(size[0], size[1], .{255, 0, 0, 255}, format);
            one := create_image(size[2], size[3], .{255, 0, 0, 255}, format);
            done, error := resize_image(*image, size[2], size[3], filter);
            accept("resizing a plain image", done, error);
            expect_image("resized plain image", image, size[2], size[3], format);
            ours, wanted := image_colors(image), image_colors(one);
            for ours require(it == wanted[it_index], "% by % to % by % in % turned % into %", size[0], size[1], size[2], size[3], format, wanted[it_index], it);
            array_free(ours);
            array_free(wanted);
            release_image(*image);
            release_image(*one);
        }
    }

    image := half_hidden(6, 3);
    resize_image(*image, 15, 7);
    expect_only_red("growing", image);
    release_image(*image);
    image = half_hidden(16, 9);
    resize_image(*image, 5, 4);
    expect_only_red("shrinking", image);
    release_image(*image);
    image = image_of(4, 1, Color.[BLACK, BLACK, .{255, 255, 255, 0}, .{255, 255, 255, 0}], .UNCOMPRESSED_GRAY_ALPHA);
    resize_image(*image, 8, 1);
    expect_same_bytes("gray without hidden white", image.pixels, u8.[0, 255, 0, 255, 0, 255, 0, 203, 0, 52, 0, 0, 0, 0, 0, 0]);
    release_image(*image);

    image = small();
    before := image;
    for filter: Resize_Filter.[.BICUBIC, .NEAREST] {
        for s32.[0, -1, -2147483648] {
            done, error := resize_image(*image, it, 2, filter);
            expect_refusal("a bad width", *image, before, done, error);
            done, error = resize_image(*image, 2, it, filter);
            expect_refusal("a bad height", *image, before, done, error);
        }
        done, error := resize_image(*image, 2147483647, 2147483647, filter);
        expect_refusal("a huge size", *image, before, done, error);
    }
    release_image(*image);
    print("Resizes\n");
}

check_float_resizes :: () {
    image := create_image(20, 2, .{255, 0, 0, 255}, .UNCOMPRESSED_R32);
    values := cast(*float32) image.pixels.data;
    for 0..39 values[it] = 7.5;
    values[0] = FLOAT32_NAN;
    values[20] = FLOAT32_INFINITY;
    resize_image(*image, 20, 4);
    values = cast(*float32) image.pixels.data;
    for 0..79 if it % 20 require(values[it] == 7.5, "value % of a float image is %", it, values[it]);
    release_image(*image);

    image = create_image(2, 3, WHITE, .UNCOMPRESSED_R32);
    values = cast(*float32) image.pixels.data;
    values[0] = FLOAT32_NAN;
    resize_image(*image, 4, 3);
    values = cast(*float32) image.pixels.data;
    for 4..11 require(values[it] == 1, "a bad row reached value % when only the width grew: %", it, values[it]);
    release_image(*image);

    image = create_image(2, 1, BLANK, .UNCOMPRESSED_R32);
    values = cast(*float32) image.pixels.data;
    values[0] = -4;
    values[1] = 1020;
    resize_image(*image, 4, 1);
    values = cast(*float32) image.pixels.data;
    wanted := float32.[-76, 204, 812, 1092];
    for wanted require(abs(values[it_index] - it) < 0.001, "float value % is % instead of %", it_index, values[it_index], it);
    release_image(*image);
    print("Float resizes\n");
}

expect_level :: (image: Image, level: s32, width: s32, height: s32, expected: [] u8) {
    part, ok := image_level(image, level);
    require(ok, "level % is missing", level);
    expect_reds(tprint("level %", level), part, width, height, expected);
}

check_mip_levels :: () {
    image := gray_image(4, 1, u8.[10, 10, 50, 130]);
    done, error := build_mip_levels(*image);
    accept("mip levels", done, error);
    require(image.mip_levels == 3 && image.pixels.count == 7, "4 by 1 has % levels", image.mip_levels);
    expect_level(image, 0, 4, 1, u8.[10, 10, 50, 130]);
    expect_level(image, 1, 2, 1, u8.[13, 86]);
    expect_level(image, 2, 1, 1, u8.[49]);
    release_image(*image);

    image, _ = image_from_pixels(4, 1, u8.[50, 50, 50, 250, 9, 9], .UNCOMPRESSED_GRAYSCALE, 2);
    done, error = build_mip_levels(*image);
    accept("replaced mip levels", done, error);
    expect_level(image, 0, 4, 1, u8.[50, 50, 50, 250]);
    expect_level(image, 1, 2, 1, u8.[46, 150]);
    expect_level(image, 2, 1, 1, u8.[98]);
    copy := copy_image(image);
    build_mip_levels(*image);
    expect_same_bytes("mip levels built twice", image.pixels, copy.pixels);
    release_image(*copy);
    release_image(*image);

    sizes := s32.[1, 1, 1, 1, 9, 4, 6, 5, 3, 37, 1, 6, 64, 16, 7];
    for format: UNCOMPRESSED for 0..sizes.count / 3 - 1 {
        width, height, levels := sizes[it * 3], sizes[it * 3 + 1], sizes[it * 3 + 2];
        image = create_image(width, height, .{255, 0, 0, 255}, format);
        original := copy_image(image);
        color := read_pixel(image, 0, 0);
        done, error = build_mip_levels(*image);
        accept("mip levels", done, error);
        require(image_is_valid(image) && image.mip_levels == levels, "% by % has % levels", width, height, image.mip_levels);
        last, _ := image_level(image, levels - 1);
        require(last.width == 1 && last.height == 1 && read_pixel(last, 0, 0) == color, "the last level of % is % %", format, last, read_pixel(last, 0, 0));
        expect_same_bytes("the largest level", array_view(image.pixels, 0, original.pixels.count), original.pixels);
        release_image(*image);
        release_image(*original);
    }
    print("Mip levels\n");
}

check_borrowed_images_without_a_change :: () {
    parent := ramp(8, 6);
    done, error := build_mip_levels(*parent);
    accept("levels of the parent", done, error);
    before := copy_image(parent);
    edits := Edit_Case.[
        .{name = "cropping to the whole image", edit = whole_crop_case},
        .{name = "trimming a visible image", edit = visible_trim_case},
        .{name = "a full turn", edit = full_turn_case},
        .{name = "a rotation by nothing", edit = zero_rotation_case},
        .{name = "a resize to the same size", edit = same_size_case},
    ];
    for edits {
        borrowed := parent;
        borrowed.allocator = .{};
        done, error = it.edit(*borrowed);
        accept(it.name, done, error);
        require(borrowed.mip_levels == 1 && borrowed.width == 8 && borrowed.height == 6, "% gave %", it.name, borrowed);
        expect_same_bytes(it.name, parent.pixels, before.pixels);
    }
    release_image(*parent);
    release_image(*before);
    print("Borrowed images without a change\n");
}

check_values_in_every_format :: () {
    for UNCOMPRESSED {
        image := image_of_grays(2, 1, .[0, 1], it);
        resize_image(*image, 4, 1);
        expect_grays_in_format("a grown edge", image, .[-0.0703125, 0.203125, 0.796875, 1.0703125]);
        release_image(*image);
        image = image_of_grays(1, 2, .[0, 1], it);
        resize_image(*image, 1, 4);
        expect_grays_in_format("a grown vertical edge", image, .[-0.0703125, 0.203125, 0.796875, 1.0703125]);
        release_image(*image);
        image = image_of_grays(3, 2, .[0, 0.2, 0.4, 0.6, 0.8, 1], it);
        resize_image(*image, 2, 3, .NEAREST);
        expect_grays_in_format("a nearest resize", image, .[0, 0.2, 0, 0.2, 0.6, 0.8]);
        release_image(*image);
        image = image_of_grays(2, 2, .[0, 1, 0, 1], it);
        rotate_image(*image, PI / 6);
        expect_grays_in_format("a rotated edge", image, .[0, 0.6830127, 0.3169873, 1]);
        release_image(*image);
        image = image_of_grays(4, 1, .[0, 1, 0, 0], it);
        build_mip_levels(*image);
        level := image_level(image, 1);
        expect_grays_in_format("a mip level", level, .[0.3910590, 0.1280382]);
        release_image(*image);
    }
    print("Values in every format\n");
}

check_raylib_moves :: () {
    moves, borders: Difference;
    fill := Color.{255, 0, 255, 255};
    for format: UNCOMPRESSED {
        clear_only := cast(s32) format >= cast(s32) PixelFormat.UNCOMPRESSED_R32;
        color := ifx clear_only then BLANK else fill;
        image := noise_image(61, 47, format);
        reference := raylib_copy(image);

        rectangles := Rectangle.[.{5, 7, 20, 11}, .{5.9, 7.2, 20.7, 11}, .{0, 0, 61, 47}, .{60, 46, 1, 1}];
        for rectangles {
            ours, error := image_region(image, it);
            require(!error, "region failed: %", error);
            theirs := Raylib.ImageFromImage(reference, .{it.x, it.y, it.width, it.height});
            compare_with_raylib(*moves, "ImageFromImage", ours, theirs, 0, 0);
            release_image(*ours);
            Raylib.UnloadImage(theirs);
        }
        for Rectangle.[.{-5, 3, 20, 100}, .{5.9, 7, 20.7, 11}, .{50.5, -9.5, 30, 22.5}] {
            ours, theirs := copy_image(image), Raylib.ImageCopy(reference);
            done, error := crop_image(*ours, it);
            accept("crop", done, error);
            Raylib.ImageCrop(*theirs, .{it.x, it.y, it.width, it.height});
            compare_with_raylib(*moves, "ImageCrop", ours, theirs, 0, 0);
            release_image(*ours);
            Raylib.UnloadImage(theirs);
        }
        canvases := s32.[70, 60, 3, 5, 30, 20, -10, -10, 90, 20, 9, -4, 61, 48, 0, 0];
        for 0..canvases.count / 4 - 1 {
            canvas := array_view(canvases, it * 4, 4);
            ours, theirs := copy_image(image), Raylib.ImageCopy(reference);
            done, error := resize_canvas(*ours, canvas[0], canvas[1], canvas[2], canvas[3], color);
            accept("canvas", done, error);
            Raylib.ImageResizeCanvas(*theirs, canvas[0], canvas[1], canvas[2], canvas[3], raylib_color(color));
            compare_with_raylib(*moves, "ImageResizeCanvas", ours, theirs, 0, 0);
            release_image(*ours);
            Raylib.UnloadImage(theirs);
        }
        for 0..4 {
            ours, theirs := copy_image(image), Raylib.ImageCopy(reference);
            if it == {
                case 0; flip_image(*ours, .TOP_BOTTOM); Raylib.ImageFlipVertical(*theirs);
                case 1; flip_image(*ours, .LEFT_RIGHT); Raylib.ImageFlipHorizontal(*theirs);
                case 2; turn_image(*ours, 1); Raylib.ImageRotateCW(*theirs);
                case 3; turn_image(*ours, -1); Raylib.ImageRotateCCW(*theirs);
                case 4; pad_to_power_of_two(*ours, color); Raylib.ImageToPOT(*theirs, raylib_color(color));
            }
            compare_with_raylib(*moves, tprint("move %", it), ours, theirs, 0, 0);
            release_image(*ours);
            Raylib.UnloadImage(theirs);
        }
        release_image(*image);
        Raylib.UnloadImage(reference);

        image = framed(format);
        reference = raylib_copy(image);
        for float32.[0, 0.3, 0.7] {
            ours, error := image_alpha_border(image, it);
            theirs := Raylib.GetImageAlphaBorder(reference, it);
            require(!error && ours.x == theirs.x && ours.y == theirs.y && ours.width == theirs.width && ours.height == theirs.height,
                "the border of % at % is %, raylib gave %", format, it, ours, theirs);
            count_difference(*borders, 0);
            trimmed, cropped := copy_image(image), Raylib.ImageCopy(reference);
            trim_transparent(*trimmed, it);
            Raylib.ImageAlphaCrop(*cropped, it);
            compare_with_raylib(*moves, "ImageAlphaCrop", trimmed, cropped, 0, 0);
            release_image(*trimmed);
            Raylib.UnloadImage(cropped);
        }
        release_image(*image);
        Raylib.UnloadImage(reference);
    }
    report("regions, crops, canvases, flips, turns and padding", moves);
    report("GetImageAlphaBorder", borders);
}

check_raylib_resizes :: () {
    nearest, bicubic, clear, levels: Difference;
    targets := s32.[61, 90, 30, 47, 200, 131, 17, 9, 1, 1, 150, 11, 7, 100, 60, 46, 62, 48];
    for format: PixelFormat.[.UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R8G8B8A8] {
        image := noise_image(61, 47, format, opaque = true);
        reference := raylib_copy(image);
        for 0..targets.count / 2 - 1 {
            width, height := targets[it * 2], targets[it * 2 + 1];
            ours, theirs := copy_image(image), Raylib.ImageCopy(reference);
            resize_image(*ours, width, height, .NEAREST);
            Raylib.ImageResizeNN(*theirs, width, height);
            compare_with_raylib(*nearest, "ImageResizeNN", ours, theirs, 0, 1);
            release_image(*ours);
            Raylib.UnloadImage(theirs);

            ours, theirs = copy_image(image), Raylib.ImageCopy(reference);
            resize_image(*ours, width, height);
            Raylib.ImageResize(*theirs, width, height);
            compare_with_raylib(*bicubic, tprint("ImageResize to % by %", width, height), ours, theirs, -1, 1);
            release_image(*ours);
            Raylib.UnloadImage(theirs);
        }
        release_image(*image);
        Raylib.UnloadImage(reference);

        image = noise_image(37, 64, format, opaque = true);
        reference = raylib_copy(image);
        build_mip_levels(*image);
        Raylib.ImageMipmaps(*reference);
        require(image.mip_levels == reference.mipmaps, "% levels, raylib gave %", image.mip_levels, reference.mipmaps);
        expected := cast(*u8) reference.data;
        for image.pixels {
            difference := cast(s64) it - expected[it_index];
            require(abs(difference) <= 2, "mip byte % is %, raylib gave %", it_index, it, expected[it_index]);
            count_difference(*levels, difference);
        }
        release_image(*image);
        Raylib.UnloadImage(reference);
    }

    image := noise_image(61, 47);
    reference := raylib_copy(image);
    for 0..targets.count / 2 - 1 {
        width, height := targets[it * 2], targets[it * 2 + 1];
        ours, theirs := copy_image(image), Raylib.ImageCopy(reference);
        resize_image(*ours, width, height);
        Raylib.ImageResize(*theirs, width, height);
        mine, other := cast(*u8) ours.pixels.data, cast(*u8) theirs.data;
        for pixel: 0..cast(s64) width * height - 1 for channel: 0..3 {
            index := pixel * 4 + channel;
            if !mine[pixel * 4 + 3] && channel < 3 continue;
            difference := cast(s64) mine[index] - other[index];
            require(abs(difference) <= 1, "% by % byte % is %, raylib gave %", width, height, index, mine[index], other[index]);
            count_difference(*clear, difference);
        }
        release_image(*ours);
        Raylib.UnloadImage(theirs);
    }
    release_image(*image);
    Raylib.UnloadImage(reference);
    report("ImageResizeNN", nearest);
    report("ImageResize of opaque images", bicubic);
    report("ImageResize of clear images, visible pixels", clear);
    report("ImageMipmaps", levels);
}

whole_crop_case :: (image: *Image) -> bool, string { done, error := crop_image(image, .{0, 0, 8, 6}); return done, error; }
visible_trim_case :: (image: *Image) -> bool, string { done, error := trim_transparent(image); return done, error; }
full_turn_case :: (image: *Image) -> bool, string { done, error := turn_image(image, 4); return done, error; }
zero_rotation_case :: (image: *Image) -> bool, string { done, error := rotate_image(image, 0); return done, error; }
same_size_case :: (image: *Image) -> bool, string { done, error := resize_image(image, 8, 6); return done, error; }
crop_case :: (image: *Image) -> bool, string { done, error := crop_image(image, .{2, 1, 7, 5}); return done, error; }
canvas_case :: (image: *Image) -> bool, string { done, error := resize_canvas(image, 20, 5, 3, -2, RED); return done, error; }
same_canvas_case :: (image: *Image) -> bool, string { done, error := resize_canvas(image, 13, 9, 1, 1, RED); return done, error; }
pad_case :: (image: *Image) -> bool, string { done, error := pad_to_power_of_two(image, RED); return done, error; }
trim_case :: (image: *Image) -> bool, string { done, error := trim_transparent(image, 0.95); return done, error; }
flip_sides_case :: (image: *Image) -> bool, string { done, error := flip_image(image, .LEFT_RIGHT); return done, error; }
flip_rows_case :: (image: *Image) -> bool, string { done, error := flip_image(image, .TOP_BOTTOM); return done, error; }
turn_case :: (image: *Image) -> bool, string { done, error := turn_image(image); return done, error; }
half_turn_case :: (image: *Image) -> bool, string { done, error := turn_image(image, 2); return done, error; }
rotate_case :: (image: *Image) -> bool, string { done, error := rotate_image(image, 1); return done, error; }
grow_case :: (image: *Image) -> bool, string { done, error := resize_image(image, 30, 4); return done, error; }
nearest_case :: (image: *Image) -> bool, string { done, error := resize_image(image, 5, 20, .NEAREST); return done, error; }
levels_case :: (image: *Image) -> bool, string { done, error := build_mip_levels(image); return done, error; }

main :: () {
    Raylib.SetTraceLogLevel(7);
    check_regions();
    check_crops();
    check_canvases();
    check_alpha_borders();
    check_flips_and_turns();
    check_quarter_rotations();
    check_ramp_rotations();
    check_rotation_edges();
    check_hidden_colors_without_a_value();
    check_far_pixels();
    check_resizes();
    check_float_resizes();
    check_mip_levels();
    check_borrowed_images_without_a_change();
    check_values_in_every_format();
    check_edit_rules(Edit_Case.[
        .{name = "cropping", edit = crop_case},
        .{name = "a new canvas", edit = canvas_case},
        .{name = "a moved canvas", edit = same_canvas_case},
        .{name = "padding", edit = pad_case},
        .{name = "trimming", edit = trim_case},
        .{name = "flipping sides", edit = flip_sides_case, needs_new_pixels = false},
        .{name = "flipping rows", edit = flip_rows_case, needs_new_pixels = false},
        .{name = "a quarter turn", edit = turn_case},
        .{name = "a half turn", edit = half_turn_case, needs_new_pixels = false},
        .{name = "a rotation", edit = rotate_case},
        .{name = "a bicubic resize", edit = grow_case},
        .{name = "a nearest resize", edit = nearest_case},
        .{name = "mip levels", edit = levels_case, keeps_levels = true},
    ]);
    check_raylib_moves();
    check_raylib_resizes();
    print("PASS image shape\n");
}
