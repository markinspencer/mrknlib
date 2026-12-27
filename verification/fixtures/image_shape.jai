#load "image_editing/support.jai";

SMALL :: u8.[10, 20, 30, 40, 50, 60];

small :: () -> Image {
    return gray_image(3, 2, SMALL);
}

expect_edit :: (name: string, image: *Image, done: bool, error: string, width: s32, height: s32, expected: [] u8) {
    accept(name, done, error);
    expect_reds(name, image.*, width, height, expected);
    unload_image(image.*);
}

expect_refusal :: (name: string, image: *Image, before: Image, done: bool, error: string) {
    require(!done && error.count > 0, "% gave no error", name);
    require(same_fields(image.*, before), "% changed the image", name);
}

check_regions :: () {
    image := small();
    defer unload_image(image);
    region, error := image_from_image(image, .{1, 0, 2, 2});
    require(!error, "a region failed: %", error);
    expect_reds("region", region, 2, 2, u8.[20, 30, 50, 60]);
    region.data[0] = 99;
    require(image.data[1] == 20, "a region shares pixels with its image");
    unload_image(region);
    region, error = image_from_image(image, .{0.9, 1.9, 2.9, 1.5});
    require(!error, "a region with fractions failed: %", error);
    expect_reds("region with fractions", region, 2, 1, u8.[40, 50]);
    unload_image(region);
    region, error = image_from_image(image, .{0, 0, 3, 2});
    expect_reds("whole region", region, 3, 2, SMALL);
    unload_image(region);

    outside := Rectangle.[
        .{-1, 0, 2, 1}, .{-0.5, 0, 2, 1}, .{0, -0.5, 1, 1}, .{2, 0, 2, 1}, .{0, 1, 1, 2}, .{3, 0, 1, 1}, .{0, 0, 0.9, 1},
        .{0, 0, 1, 0}, .{0, 0, -1, 1}, .{FLOAT32_NAN, 0, 1, 1}, .{0, 0, FLOAT32_INFINITY, 1}, .{FLOAT32_MAX, 0, 1, 1},
        .{0, 0, FLOAT32_MAX, 1},
    ];
    for outside {
        region, error = image_from_image(image, it);
        expect_no_image(tprint("region %", it), region, error);
    }
    print("Regions\n");
}

expect_crop :: (rectangle: Rectangle, width: s32, height: s32, expected: [] u8) {
    image := small();
    done, error := image_crop(*image, rectangle);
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
        done, error := image_crop(*image, it);
        expect_refusal(tprint("crop %", it), *image, before, done, error);
    }
    expect_reds("image after refused crops", image, 3, 2, SMALL);
    unload_image(image);
    print("Crops\n");
}

check_canvases :: () {
    image := small();
    done, error := image_resize_canvas(*image, 5, 4, 1, 2, WHITE);
    expect_edit("larger canvas", *image, done, error, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 255, 255, 255, 255,
        255, 10, 20, 30, 255,
        255, 40, 50, 60, 255,
    ]);
    image = small();
    done, error = image_resize_canvas(*image, 2, 3, -2, -1, WHITE);
    expect_edit("moved off the corner", *image, done, error, 2, 3, u8.[60, 255, 255, 255, 255, 255]);
    image = small();
    done, error = image_resize_canvas(*image, 3, 2, 1, 0, WHITE);
    expect_edit("moved on a canvas of the same size", *image, done, error, 3, 2, u8.[255, 10, 20, 255, 40, 50]);
    for s32.[3, -3, 2147483647, -2147483648] {
        image = small();
        done, error = image_resize_canvas(*image, 3, 1, it, it, GRAY);
        expect_edit(tprint("moved away by %", it), *image, done, error, 3, 1, u8.[130, 130, 130]);
    }

    image = small();
    before := image;
    for s32.[0, -1, -2147483648] {
        done, error = image_resize_canvas(*image, it, 2);
        expect_refusal("a bad canvas width", *image, before, done, error);
        done, error = image_resize_canvas(*image, 2, it);
        expect_refusal("a bad canvas height", *image, before, done, error);
    }
    done, error = image_resize_canvas(*image, 2147483647, 2147483647);
    expect_refusal("a huge canvas", *image, before, done, error);

    done, error = image_to_pot(*image, WHITE);
    expect_edit("padded image", *image, done, error, 4, 2, u8.[10, 20, 30, 255, 40, 50, 60, 255]);
    sizes := s32.[1, 1, 1, 3, 4, 4, 5, 8, 129, 256, 128, 128, 1025, 2048];
    for 0..sizes.count / 2 - 1 {
        source, padded := sizes[it * 2], sizes[it * 2 + 1];
        if source == 1 padded = 1;
        image = gen_image_color(source, 1, RED);
        done, error = image_to_pot(*image);
        accept("padding", done, error);
        expect_image("padded width", image, padded, 1, .UNCOMPRESSED_R8G8B8A8);
        unload_image(image);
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
    border, error := get_image_alpha_border(image, threshold);
    require(!error, "the border at % failed: %", threshold, error);
    require(border.x == x && border.y == y && border.width == width && border.height == height, "the border at % is %", threshold, border);
    done, trim_error := image_alpha_crop(*image, threshold);
    accept("trimming", done, trim_error);
    require(image.width == cast(s32) width && image.height == cast(s32) height, "trimmed to % by % at %", image.width, image.height, threshold);
    first := get_image_color(image, 0, 0);
    require(first.r == cast(u8) ((y * 5 + x) * 10), "trimming at % kept the wrong corner %", threshold, first);
    unload_image(image);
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
    for float32.[1, 2, FLOAT32_INFINITY] {
        border, error := get_image_alpha_border(image, it);
        require(!error && border.width == 0 && border.height == 0, "a threshold of % gave % %", it, border, error);
        done, trim_error := image_alpha_crop(*image, it);
        accept("trimming to nothing", done, trim_error);
        require(same_fields(image, before), "trimming to nothing changed the image");
    }
    _, border_error := get_image_alpha_border(image, FLOAT32_NAN);
    require(border_error.count > 0, "a NaN threshold gave a border");
    cropped, crop_error := image_alpha_crop(*image, FLOAT32_NAN);
    expect_refusal("trimming at NaN", *image, before, cropped, crop_error);
    unload_image(image);

    for UNCOMPRESSED {
        image = framed(it);
        border, error := get_image_alpha_border(image);
        opaque := it != .UNCOMPRESSED_GRAY_ALPHA && it != .UNCOMPRESSED_R5G5B5A1 && it != .UNCOMPRESSED_R4G4B4A4 && it != .UNCOMPRESSED_R8G8B8A8 && it != .UNCOMPRESSED_R32G32B32A32 && it != .UNCOMPRESSED_R16G16B16A16;
        width: float32 = ifx opaque then 5 else 2;
        require(!error && border.width == width, "the border in % is % %", it, border, error);
        unload_image(image);
    }
    print("Alpha borders\n");
}

check_flips_and_turns :: () {
    image := small();
    done, error := image_flip_horizontal(*image);
    expect_edit("left and right swapped", *image, done, error, 3, 2, u8.[30, 20, 10, 60, 50, 40]);
    image = small();
    done, error = image_flip_vertical(*image);
    expect_edit("top and bottom swapped", *image, done, error, 3, 2, u8.[40, 50, 60, 10, 20, 30]);

    turns := s32.[90, -270, 450, 2147483610, -90, 270, 2147483430, 180, -180, -2147483340, 0, 360, -2147483520];
    for turns {
        image = small();
        done, error = image_rotate(*image, it);
        name := tprint("a rotation by % degrees", it);
        if it_index < 4 expect_edit(name, *image, done, error, 2, 3, u8.[40, 10, 50, 20, 60, 30]);
        else if it_index < 7 expect_edit(name, *image, done, error, 2, 3, u8.[30, 60, 20, 50, 10, 40]);
        else if it_index < 10 expect_edit(name, *image, done, error, 3, 2, u8.[60, 50, 40, 30, 20, 10]);
        else expect_edit(name, *image, done, error, 3, 2, SMALL);
    }

    sizes := s32.[1, 1, 1, 7, 7, 1, 13, 8, 700, 3, 3, 700];
    for format: UNCOMPRESSED for size: 0..sizes.count / 2 - 1 {
        image = noise_image(sizes[size * 2], sizes[size * 2 + 1], format);
        original := image_copy(image);
        for 1..2 image_flip_horizontal(*image);
        expect_same_bytes("two flips of the sides", image.data, original.data);
        for 1..2 image_flip_vertical(*image);
        expect_same_bytes("two flips of the rows", image.data, original.data);
        image_rotate_cw(*image);
        image_rotate_ccw(*image);
        expect_same_bytes("a turn there and back", image.data, original.data);
        for 1..4 image_rotate_cw(*image);
        expect_same_bytes("four turns", image.data, original.data);
        unload_image(image);
        unload_image(original);
    }
    print("Flips and turns\n");
}

check_quarter_rotations :: () {
    for format: UNCOMPRESSED for quarters: cast(s32) -5..cast(s32) 5 {
        turned := noise_image(13, 8, format);
        rotated := image_copy(turned);
        for 1..quarters image_rotate_cw(*turned);
        for 1..-quarters image_rotate_ccw(*turned);
        done, error := image_rotate(*rotated, quarters * 90);
        accept("a quarter rotation", done, error);
        expect_image("a quarter rotation", rotated, turned.width, turned.height, format);
        expect_same_bytes(tprint("% rotated by % quarters", format, quarters), rotated.data, turned.data);
        unload_image(turned);
        unload_image(rotated);
    }
    print("Quarter rotations\n");
}

ramp :: (width: s32, height: s32) -> Image {
    image := image_in(width, height, BLANK, .UNCOMPRESSED_GRAYSCALE);
    for * image.data it.* = cast(u8) (10 + 2 * (it_index % width) + 3 * (it_index / width));
    return image;
}

check_ramp_rotations :: () {
    checked, lost_pixels := 0, 0;
    largest_ours, largest_theirs: float64;
    for degrees: s32.[1, 30, 45, 77, 120, 200, 301, -40, 725] {
        image := ramp(41, 23);
        theirs := raylib_copy(image);
        done, error := image_rotate(*image, degrees);
        accept("rotation", done, error);
        Raylib.ImageRotate(*theirs, degrees);
        require(image.width == theirs.width && image.height == theirs.height, "% degrees gave % by %, raylib gave % by %",
            degrees, image.width, image.height, theirs.width, theirs.height);
        expected := bytes_of(theirs);
        sine, cosine := sin(degrees * PI64 / 180), cos(degrees * PI64 / 180);
        for image.data {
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
        unload_image(image);
        Raylib.UnloadImage(theirs);
    }
    require(largest_ours < 0.51, "a rotated ramp is off by %", largest_ours);
    require(largest_theirs < 1.01, "raylib does not sample at pixel corners, off by %", largest_theirs);

    image := ramp(41, 23);
    theirs := raylib_copy(image);
    Raylib.ImageRotate(*theirs, 180);
    for bytes_of(theirs) if !it lost_pixels += 1;
    Raylib.UnloadImage(theirs);
    unload_image(image);
    print("raylib ImageRotate: % ramp pixels within % of the exact value, raylib within % of the value half a pixel away\n",
        checked, largest_ours, largest_theirs);
    print("raylib ImageRotate by 180 degrees blanks % of 943 pixels, ours none\n", lost_pixels);
}

check_rotation_edges :: () {
    for format: UNCOMPRESSED {
        image := image_in(9, 5, WHITE, format);
        done, error := image_rotate(*image, 29);
        accept("rotation of a white image", done, error);
        colors := load_image_colors(image);
        white := 0;
        for colors {
            require(it == WHITE || (it.r == 0 && it.g == 0 && it.b == 0), "% rotation blends the edge into %", format, it);
            if it == WHITE white += 1;
        }
        require(white >= 40 && white <= 50, "a rotated 9 by 5 image has % white pixels", white);
        array_free(colors);
        unload_image(image);
    }

    image := half_hidden(9, 5);
    image_rotate(*image, 40);
    expect_only_red("rotation", image);
    unload_image(image);

    image = small();
    for s32.[2147483647, -1000000, -2147483648, 0] {
        done, error := image_rotate(*image, it);
        accept("an extreme angle", done, error);
    }
    unload_image(image);
    image = gray_image(1, 1, u8.[77]);
    done, error := image_rotate(*image, 40);
    expect_edit("one rotated pixel", *image, done, error, 1, 1, u8.[77]);
    print("Rotation edges\n");
}

half_hidden :: (width: s32, height: s32) -> Image {
    image := gen_image_color(width, height, .{255, 0, 0, 255});
    colors := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: width / 2..width - 1 colors[y * width + x] = .{0, 0, 255, 0};
    return image;
}

Hiding_Edit :: struct {
    name: string;
    apply: (image: *Image);
}

check_hidden_colors_without_a_value :: () {
    edits := Hiding_Edit.[
        .{"resizing", (image: *Image) { image_resize(image, 5, 5); }},
        .{"rotating", (image: *Image) { image_rotate(image, 17); }},
        .{"blurring", (image: *Image) { image_blur_gaussian(image, 1); }},
        .{"mip levels", (image: *Image) { image_mipmaps(image); }},
    ];
    HIDDEN_PIXEL :: 27;
    for format: PixelFormat.[.UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16G16B16A16] for bad: float32.[FLOAT32_INFINITY, FLOAT32_NAN] for edits {
        image := image_in(8, 8, WHITE, format);
        defer unload_image(image);
        pixel_size := bytes_per_pixel(format);
        write_pixels(array_view(image.data, HIDDEN_PIXEL * pixel_size, pixel_size), format, Vector4.[.{bad, bad, bad, 0}]);

        it.apply(*image);
        pixels := NewArray(image.data.count / pixel_size, Vector4,, temp);
        read_pixels(image.data, format, pixels);
        for pixel: pixels if pixel.w > 0 {
            is_white := abs(pixel.x - 1) < 0.001 && abs(pixel.y - 1) < 0.001 && abs(pixel.z - 1) < 0.001;
            require(is_white, "% % with a hidden % shows %", it.name, format, bad, pixel);
        }
    }
    print("Hidden colors without a value\n");
}

check_far_pixels :: () {
    LENGTH : s32 : 8_500_001;
    ONE : s32 : 1;
    for is_tall: bool.[false, true] {
        image := image_in(ifx is_tall then ONE else LENGTH, ifx is_tall then LENGTH else ONE, BLANK, .UNCOMPRESSED_GRAYSCALE);
        for * image.data it.* = ifx it_index & 1 then 200 else 20;
        done, error := image_resize_nn(*image, ifx is_tall then ONE else LENGTH * 2, ifx is_tall then LENGTH * 2 else ONE);
        accept("doubling a long image", done, error);
        require(image.data.count == LENGTH * 2, "a long image became % by %", image.width, image.height);
        for image.data require(it == ifx it_index & 2 then 200 else 20, "pixel % of a long image is %", it_index, it);
        unload_image(image);
    }
    print("Far pixels\n");
}

expect_only_red :: (name: string, image: Image) {
    colors := load_image_colors(image);
    partly := 0;
    for colors {
        if it.a require(it.r == 255 && it.g == 0 && it.b == 0, "% let a hidden color through: %", name, it);
        if it.a && it.a < 255 partly += 1;
    }
    require(partly > 0, "% has no partly clear pixel", name);
    array_free(colors);
}

resize_with :: (image: *Image, width: s32, height: s32, nearest: bool) -> bool, error: string {
    if nearest {
        picked, unpicked := image_resize_nn(image, width, height);
        return picked, unpicked;
    }
    done, error := image_resize(image, width, height);
    return done, error;
}

expect_resize :: (name: string, width: s32, height: s32, source: [] u8, new_width: s32, new_height: s32, expected: [] u8, nearest := false) {
    image := gray_image(width, height, source);
    done, error := resize_with(*image, new_width, new_height, nearest);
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

    expect_resize("nearest smaller row", 5, 1, u8.[10, 20, 30, 40, 50], 2, 1, u8.[10, 30], nearest = true);
    expect_resize("nearest larger row", 5, 1, u8.[10, 20, 30, 40, 50], 7, 1, u8.[10, 10, 20, 30, 30, 40, 50], nearest = true);
    expect_resize("nearest both ways", 3, 2, SMALL, 2, 4, u8.[10, 20, 10, 20, 40, 50, 40, 50], nearest = true);

    sizes := s32.[1, 1, 7, 5, 1, 1, 3000, 2, 1000, 3, 1, 1, 1, 900, 1, 1, 9, 1, 1, 9, 700, 1, 3, 40, 2, 2, 1, 700];
    for format: UNCOMPRESSED for 0..sizes.count / 4 - 1 {
        size := array_view(sizes, it * 4, 4);
        for nearest: bool.[false, true] {
            image := image_in(size[0], size[1], .{255, 0, 0, 255}, format);
            one := image_in(size[2], size[3], .{255, 0, 0, 255}, format);
            done, error := resize_with(*image, size[2], size[3], nearest);
            accept("resizing a plain image", done, error);
            expect_image("resized plain image", image, size[2], size[3], format);
            ours, wanted := load_image_colors(image), load_image_colors(one);
            for ours require(it == wanted[it_index], "% by % to % by % in % turned % into %", size[0], size[1], size[2], size[3], format, wanted[it_index], it);
            array_free(ours);
            array_free(wanted);
            unload_image(image);
            unload_image(one);
        }
    }

    image := half_hidden(6, 3);
    image_resize(*image, 15, 7);
    expect_only_red("growing", image);
    unload_image(image);
    image = half_hidden(16, 9);
    image_resize(*image, 5, 4);
    expect_only_red("shrinking", image);
    unload_image(image);
    image = image_of(4, 1, Color.[BLACK, BLACK, .{255, 255, 255, 0}, .{255, 255, 255, 0}], .UNCOMPRESSED_GRAY_ALPHA);
    image_resize(*image, 8, 1);
    expect_same_bytes("gray without hidden white", image.data, u8.[0, 255, 0, 255, 0, 255, 0, 203, 0, 52, 0, 0, 0, 0, 0, 0]);
    unload_image(image);

    image = small();
    before := image;
    for nearest: bool.[false, true] {
        for s32.[0, -1, -2147483648] {
            done, error := resize_with(*image, it, 2, nearest);
            expect_refusal("a bad width", *image, before, done, error);
            done, error = resize_with(*image, 2, it, nearest);
            expect_refusal("a bad height", *image, before, done, error);
        }
        done, error := resize_with(*image, 2147483647, 2147483647, nearest);
        expect_refusal("a huge size", *image, before, done, error);
    }
    unload_image(image);
    print("Resizes\n");
}

check_float_resizes :: () {
    image := image_in(20, 2, .{255, 0, 0, 255}, .UNCOMPRESSED_R32);
    values := cast(*float32) image.data.data;
    for 0..39 values[it] = 7.5;
    values[0] = FLOAT32_NAN;
    values[20] = FLOAT32_INFINITY;
    image_resize(*image, 20, 4);
    values = cast(*float32) image.data.data;
    for 0..79 if it % 20 require(values[it] == 7.5, "value % of a float image is %", it, values[it]);
    unload_image(image);

    image = image_in(2, 3, WHITE, .UNCOMPRESSED_R32);
    values = cast(*float32) image.data.data;
    values[0] = FLOAT32_NAN;
    image_resize(*image, 4, 3);
    values = cast(*float32) image.data.data;
    for 4..11 require(values[it] == 1, "a bad row reached value % when only the width grew: %", it, values[it]);
    unload_image(image);

    image = image_in(2, 1, BLANK, .UNCOMPRESSED_R32);
    values = cast(*float32) image.data.data;
    values[0] = -4;
    values[1] = 1020;
    image_resize(*image, 4, 1);
    values = cast(*float32) image.data.data;
    wanted := float32.[-76, 204, 812, 1092];
    for wanted require(abs(values[it_index] - it) < 0.001, "float value % is % instead of %", it_index, values[it_index], it);
    unload_image(image);
    print("Float resizes\n");
}

expect_level :: (image: Image, level: s32, width: s32, height: s32, expected: [] u8) {
    part, ok := image_level(image, level);
    require(ok, "level % is missing", level);
    expect_reds(tprint("level %", level), part, width, height, expected);
}

check_mip_levels :: () {
    image := gray_image(4, 1, u8.[10, 10, 50, 130]);
    done, error := image_mipmaps(*image);
    accept("mip levels", done, error);
    require(image.mipmaps == 3 && image.data.count == 7, "4 by 1 has % levels", image.mipmaps);
    expect_level(image, 0, 4, 1, u8.[10, 10, 50, 130]);
    expect_level(image, 1, 2, 1, u8.[13, 86]);
    expect_level(image, 2, 1, 1, u8.[49]);
    unload_image(image);

    image, _ = image_copy(.{data = u8.[50, 50, 50, 250, 9, 9], width = 4, height = 1, mipmaps = 2, format = .UNCOMPRESSED_GRAYSCALE});
    done, error = image_mipmaps(*image);
    accept("replaced mip levels", done, error);
    expect_level(image, 0, 4, 1, u8.[50, 50, 50, 250]);
    expect_level(image, 1, 2, 1, u8.[46, 150]);
    expect_level(image, 2, 1, 1, u8.[98]);
    copy := image_copy(image);
    image_mipmaps(*image);
    expect_same_bytes("mip levels built twice", image.data, copy.data);
    unload_image(copy);
    unload_image(image);

    sizes := s32.[1, 1, 1, 1, 9, 4, 6, 5, 3, 37, 1, 6, 64, 16, 7];
    for format: UNCOMPRESSED for 0..sizes.count / 3 - 1 {
        width, height, levels := sizes[it * 3], sizes[it * 3 + 1], sizes[it * 3 + 2];
        image = image_in(width, height, .{255, 0, 0, 255}, format);
        original := image_copy(image);
        color := get_image_color(image, 0, 0);
        done, error = image_mipmaps(*image);
        accept("mip levels", done, error);
        require(is_image_valid(image) && image.mipmaps == levels, "% by % has % levels", width, height, image.mipmaps);
        last, _ := image_level(image, levels - 1);
        require(last.width == 1 && last.height == 1 && get_image_color(last, 0, 0) == color, "the last level of % is % %", format, last, get_image_color(last, 0, 0));
        expect_same_bytes("the largest level", array_view(image.data, 0, original.data.count), original.data);
        unload_image(image);
        unload_image(original);
    }
    print("Mip levels\n");
}

check_borrowed_images_without_a_change :: () {
    parent := ramp(8, 6);
    done, error := image_mipmaps(*parent);
    accept("levels of the parent", done, error);
    before := image_copy(parent);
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
        require(borrowed.mipmaps == 1 && borrowed.width == 8 && borrowed.height == 6, "% gave %", it.name, borrowed);
        expect_same_bytes(it.name, parent.data, before.data);
    }
    unload_image(parent);
    unload_image(before);
    print("Borrowed images without a change\n");
}

check_values_in_every_format :: () {
    for UNCOMPRESSED {
        image := image_of_grays(2, 1, .[0, 1], it);
        image_resize(*image, 4, 1);
        expect_grays_in_format("a grown edge", image, .[-0.0703125, 0.203125, 0.796875, 1.0703125]);
        unload_image(image);
        image = image_of_grays(1, 2, .[0, 1], it);
        image_resize(*image, 1, 4);
        expect_grays_in_format("a grown vertical edge", image, .[-0.0703125, 0.203125, 0.796875, 1.0703125]);
        unload_image(image);
        image = image_of_grays(3, 2, .[0, 0.2, 0.4, 0.6, 0.8, 1], it);
        image_resize_nn(*image, 2, 3);
        expect_grays_in_format("a nearest resize", image, .[0, 0.2, 0, 0.2, 0.6, 0.8]);
        unload_image(image);
        image = image_of_grays(2, 2, .[0, 1, 0, 1], it);
        image_rotate(*image, 30);
        expect_grays_in_format("a rotated edge", image, .[0, 0.6830127, 0.3169873, 1]);
        unload_image(image);
        image = image_of_grays(4, 1, .[0, 1, 0, 0], it);
        image_mipmaps(*image);
        level := image_level(image, 1);
        expect_grays_in_format("a mip level", level, .[0.3910590, 0.1280382]);
        unload_image(image);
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
            ours, error := image_from_image(image, it);
            require(!error, "region failed: %", error);
            theirs := Raylib.ImageFromImage(reference, .{it.x, it.y, it.width, it.height});
            compare_with_raylib(*moves, "ImageFromImage", ours, theirs, 0, 0);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        for Rectangle.[.{-5, 3, 20, 100}, .{5.9, 7, 20.7, 11}, .{50.5, -9.5, 30, 22.5}] {
            ours, theirs := image_copy(image), Raylib.ImageCopy(reference);
            done, error := image_crop(*ours, it);
            accept("crop", done, error);
            Raylib.ImageCrop(*theirs, .{it.x, it.y, it.width, it.height});
            compare_with_raylib(*moves, "ImageCrop", ours, theirs, 0, 0);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        canvases := s32.[70, 60, 3, 5, 30, 20, -10, -10, 90, 20, 9, -4, 61, 48, 0, 0];
        for 0..canvases.count / 4 - 1 {
            canvas := array_view(canvases, it * 4, 4);
            ours, theirs := image_copy(image), Raylib.ImageCopy(reference);
            done, error := image_resize_canvas(*ours, canvas[0], canvas[1], canvas[2], canvas[3], color);
            accept("canvas", done, error);
            Raylib.ImageResizeCanvas(*theirs, canvas[0], canvas[1], canvas[2], canvas[3], raylib_color(color));
            compare_with_raylib(*moves, "ImageResizeCanvas", ours, theirs, 0, 0);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        for 0..4 {
            ours, theirs := image_copy(image), Raylib.ImageCopy(reference);
            if it == {
                case 0; image_flip_vertical(*ours); Raylib.ImageFlipVertical(*theirs);
                case 1; image_flip_horizontal(*ours); Raylib.ImageFlipHorizontal(*theirs);
                case 2; image_rotate_cw(*ours); Raylib.ImageRotateCW(*theirs);
                case 3; image_rotate_ccw(*ours); Raylib.ImageRotateCCW(*theirs);
                case 4; image_to_pot(*ours, color); Raylib.ImageToPOT(*theirs, raylib_color(color));
            }
            compare_with_raylib(*moves, tprint("move %", it), ours, theirs, 0, 0);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        unload_image(image);
        Raylib.UnloadImage(reference);

        image = framed(format);
        reference = raylib_copy(image);
        for float32.[0, 0.3, 0.7] {
            ours, error := get_image_alpha_border(image, it);
            theirs := Raylib.GetImageAlphaBorder(reference, it);
            require(!error && ours.x == theirs.x && ours.y == theirs.y && ours.width == theirs.width && ours.height == theirs.height,
                "the border of % at % is %, raylib gave %", format, it, ours, theirs);
            count_difference(*borders, 0);
            trimmed, cropped := image_copy(image), Raylib.ImageCopy(reference);
            image_alpha_crop(*trimmed, it);
            Raylib.ImageAlphaCrop(*cropped, it);
            compare_with_raylib(*moves, "ImageAlphaCrop", trimmed, cropped, 0, 0);
            unload_image(trimmed);
            Raylib.UnloadImage(cropped);
        }
        unload_image(image);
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
            ours, theirs := image_copy(image), Raylib.ImageCopy(reference);
            image_resize_nn(*ours, width, height);
            Raylib.ImageResizeNN(*theirs, width, height);
            compare_with_raylib(*nearest, "ImageResizeNN", ours, theirs, 0, 1);
            unload_image(ours);
            Raylib.UnloadImage(theirs);

            ours, theirs = image_copy(image), Raylib.ImageCopy(reference);
            image_resize(*ours, width, height);
            Raylib.ImageResize(*theirs, width, height);
            compare_with_raylib(*bicubic, tprint("ImageResize to % by %", width, height), ours, theirs, -1, 1);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        unload_image(image);
        Raylib.UnloadImage(reference);

        image = noise_image(37, 64, format, opaque = true);
        reference = raylib_copy(image);
        image_mipmaps(*image);
        Raylib.ImageMipmaps(*reference);
        require(image.mipmaps == reference.mipmaps, "% levels, raylib gave %", image.mipmaps, reference.mipmaps);
        expected := cast(*u8) reference.data;
        for image.data {
            difference := cast(s64) it - expected[it_index];
            require(abs(difference) <= 2, "mip byte % is %, raylib gave %", it_index, it, expected[it_index]);
            count_difference(*levels, difference);
        }
        unload_image(image);
        Raylib.UnloadImage(reference);
    }

    image := noise_image(61, 47);
    reference := raylib_copy(image);
    for 0..targets.count / 2 - 1 {
        width, height := targets[it * 2], targets[it * 2 + 1];
        ours, theirs := image_copy(image), Raylib.ImageCopy(reference);
        image_resize(*ours, width, height);
        Raylib.ImageResize(*theirs, width, height);
        mine, other := cast(*u8) ours.data.data, cast(*u8) theirs.data;
        for pixel: 0..cast(s64) width * height - 1 for channel: 0..3 {
            index := pixel * 4 + channel;
            if !mine[pixel * 4 + 3] && channel < 3 continue;
            difference := cast(s64) mine[index] - other[index];
            require(abs(difference) <= 1, "% by % byte % is %, raylib gave %", width, height, index, mine[index], other[index]);
            count_difference(*clear, difference);
        }
        unload_image(ours);
        Raylib.UnloadImage(theirs);
    }
    unload_image(image);
    Raylib.UnloadImage(reference);
    report("ImageResizeNN", nearest);
    report("ImageResize of opaque images", bicubic);
    report("ImageResize of clear images, visible pixels", clear);
    report("ImageMipmaps", levels);
}

whole_crop_case :: (image: *Image) -> bool, string { done, error := image_crop(image, .{0, 0, 8, 6}); return done, error; }
visible_trim_case :: (image: *Image) -> bool, string { done, error := image_alpha_crop(image); return done, error; }
full_turn_case :: (image: *Image) -> bool, string { done, error := image_rotate(image, 360); return done, error; }
zero_rotation_case :: (image: *Image) -> bool, string { done, error := image_rotate(image, 0); return done, error; }
same_size_case :: (image: *Image) -> bool, string { done, error := image_resize(image, 8, 6); return done, error; }
crop_case :: (image: *Image) -> bool, string { done, error := image_crop(image, .{2, 1, 7, 5}); return done, error; }
canvas_case :: (image: *Image) -> bool, string { done, error := image_resize_canvas(image, 20, 5, 3, -2, RED); return done, error; }
same_canvas_case :: (image: *Image) -> bool, string { done, error := image_resize_canvas(image, 13, 9, 1, 1, RED); return done, error; }
pad_case :: (image: *Image) -> bool, string { done, error := image_to_pot(image, RED); return done, error; }
trim_case :: (image: *Image) -> bool, string { done, error := image_alpha_crop(image, 0.95); return done, error; }
flip_sides_case :: (image: *Image) -> bool, string { done, error := image_flip_horizontal(image); return done, error; }
flip_rows_case :: (image: *Image) -> bool, string { done, error := image_flip_vertical(image); return done, error; }
turn_case :: (image: *Image) -> bool, string { done, error := image_rotate_cw(image); return done, error; }
half_turn_case :: (image: *Image) -> bool, string { done, error := image_rotate(image, 180); return done, error; }
rotate_case :: (image: *Image) -> bool, string { done, error := image_rotate(image, 57); return done, error; }
grow_case :: (image: *Image) -> bool, string { done, error := image_resize(image, 30, 4); return done, error; }
nearest_case :: (image: *Image) -> bool, string { done, error := image_resize_nn(image, 5, 20); return done, error; }
levels_case :: (image: *Image) -> bool, string { done, error := image_mipmaps(image); return done, error; }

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
