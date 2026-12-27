#load "image_editing/support.jai";

check_linear_gradients :: () {
    expect_gray_gradient("downward", 5, 3, 0, u8.[0, 0, 0, 0, 0, 128, 128, 128, 128, 128, 255, 255, 255, 255, 255]);
    expect_gray_gradient("rightward", 5, 2, 90, u8.[0, 64, 128, 191, 255, 0, 64, 128, 191, 255]);
    expect_gray_gradient("upward", 2, 3, 180, u8.[255, 255, 128, 128, 0, 0]);
    expect_gray_gradient("leftward", 3, 2, -90, u8.[255, 128, 0, 255, 128, 0]);
    expect_gray_gradient("down and right", 3, 2, 45, u8.[0, 85, 170, 85, 170, 255]);
    expect_gray_gradient("up and right", 3, 2, 135, u8.[85, 170, 255, 0, 85, 170]);
    expect_gray_gradient("one pixel", 1, 1, 57, u8.[128]);
    expect_gray_gradient("across a column", 1, 3, 90, u8.[128, 128, 128]);

    image, error := gen_image_gradient_linear(3, 1, 90, .{10, 20, 30, 40}, .{50, 0, 30, 240});
    require(!error, "the colored gradient failed: %", error);
    expect_colors("colored gradient", image, 3, 1, Color.[.{10, 20, 30, 40}, .{30, 10, 30, 140}, .{50, 0, 30, 240}]);
    unload_image(image);
    print("Linear gradients\n");
}

expect_gray_gradient :: (name: string, width: s32, height: s32, degrees: s32, expected: [] u8) {
    image, error := gen_image_gradient_linear(width, height, degrees, BLACK, WHITE);
    require(!error, "% failed: %", name, error);
    require(image.format == .UNCOMPRESSED_R8G8B8A8, "% is %", name, image.format);
    expect_reds(name, image, width, height, expected);
    unload_image(image);
}

check_centered_gradients :: () {
    soft := gen_image_gradient_radial(5, 4, 0, BLACK, WHITE);
    expect_reds("radial gradient", soft, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 230, 143, 143, 230,
        255, 191, 64, 64, 191,
        255, 230, 143, 143, 230,
    ]);
    unload_image(soft);
    half := gen_image_gradient_radial(5, 4, 0.5, BLACK, WHITE);
    expect_reds("radial gradient with a solid middle", half, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 205, 30, 30, 205,
        255, 128, 0, 0, 128,
        255, 205, 30, 30, 205,
    ]);
    unload_image(half);
    disk := gen_image_gradient_radial(5, 4, 1, BLACK, WHITE);
    expect_reds("solid disk", disk, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 0, 0, 0, 0,
        255, 0, 0, 0, 0,
        255, 0, 0, 0, 0,
    ]);
    unload_image(disk);

    square := gen_image_gradient_square(5, 4, 0, BLACK, WHITE);
    expect_reds("square gradient", square, 5, 4, u8.[
        255, 255, 255, 255, 255,
        255, 153, 128, 128, 153,
        255, 153, 51, 51, 153,
        255, 153, 128, 128, 153,
    ]);
    unload_image(square);
    framed := gen_image_gradient_square(5, 4, 0.5, .{0, 0, 0, 10}, .{255, 100, 0, 210});
    expect_colors("square gradient with a solid middle", framed, 5, 4, Color.[
        .{255, 100, 0, 210}, .{255, 100, 0, 210}, .{255, 100, 0, 210}, .{255, 100, 0, 210}, .{255, 100, 0, 210},
        .{255, 100, 0, 210}, .{51, 20, 0, 50}, .{0, 0, 0, 10}, .{0, 0, 0, 10}, .{51, 20, 0, 50},
        .{255, 100, 0, 210}, .{51, 20, 0, 50}, .{0, 0, 0, 10}, .{0, 0, 0, 10}, .{51, 20, 0, 50},
        .{255, 100, 0, 210}, .{51, 20, 0, 50}, .{0, 0, 0, 10}, .{0, 0, 0, 10}, .{51, 20, 0, 50},
    ]);
    unload_image(framed);
    print("Centered gradients\n");
}

check_checks :: () {
    image, error := gen_image_checked(5, 3, 2, 1, RED, BLUE);
    require(!error, "the checked image failed: %", error);
    expect_colors("checked image", image, 5, 3, Color.[
        RED, RED, BLUE, BLUE, RED,
        BLUE, BLUE, RED, RED, BLUE,
        RED, RED, BLUE, BLUE, RED,
    ]);
    unload_image(image);
    image = gen_image_checked(3, 2, 2147483647, 2147483647, RED, BLUE);
    expect_colors("one large cell", image, 3, 2, Color.[RED, RED, RED, RED, RED, RED]);
    unload_image(image);
    print("Checked images\n");
}

lowest_value :: (low: int, high: int) -> s32 { return xx low; }
highest_value :: (low: int, high: int) -> s32 { return xx high; }

expect_noise :: (name: string, share: float32, next_value: (low: int, high: int) -> s32, expected: Color) {
    image, error := gen_image_white_noise(3, 2, share, next_value);
    require(!error, "% failed: %", name, error);
    expect_colors(name, image, 3, 2, Color.[expected, expected, expected, expected, expected, expected]);
    unload_image(image);
}

check_white_noise :: () {
    expect_noise("a share of 0", 0, get_random_value, BLACK);
    expect_noise("a share of 1", 1, get_random_value, WHITE);
    expect_noise("the lowest value at a small share", 0.001, lowest_value, WHITE);
    expect_noise("the highest value at a large share", 0.999, highest_value, BLACK);

    set_random_seed(7);
    first := gen_image_white_noise(200, 100, 0.3);
    second := gen_image_white_noise(200, 100, 0.3);
    set_random_seed(7);
    repeated := gen_image_white_noise(200, 100, 0.3);
    expect_same_bytes("noise from the same seed", repeated.data, first.data);
    require(cast(string) first.data != cast(string) second.data, "two noise images in a row are equal");
    white := 0;
    colors := load_image_colors(first);
    for colors {
        require(it == WHITE || it == BLACK, "white noise has the color %", it);
        if it == WHITE white += 1;
    }
    require(white > 5675 && white < 6325, "a share of 0.3 made % of 20000 pixels white", white);
    array_free(colors);
    unload_image(first);
    unload_image(second);
    unload_image(repeated);

    set_random_seed(7);
    expected := get_random_value(0, 1000000);
    set_random_seed(7);
    other := gen_image_cellular(20, 20, 4, highest_value);
    unload_image(other);
    require(get_random_value(0, 1000000) == expected, "a passed generator still advanced the shared one");
    print("White noise, % of 20000 white at a share of 0.3\n", white);
}

check_cells :: () {
    image, error := gen_image_cellular(5, 4, 4, lowest_value);
    require(!error, "the cellular image failed: %", error);
    expect_reds("cells with points in their corners", image, 5, 4, u8.[
        0, 64, 128, 192, 255,
        64, 91, 143, 202, 255,
        128, 143, 181, 231, 255,
        192, 202, 231, 255, 255,
    ]);
    unload_image(image);
    image = gen_image_cellular(5, 4, 2, lowest_value);
    expect_reds("two columns of cells", image, 5, 4, u8.[
        0, 128, 0, 128, 255,
        128, 181, 128, 181, 255,
        0, 128, 0, 128, 255,
        128, 181, 128, 181, 255,
    ]);
    unload_image(image);
    image = gen_image_cellular(3, 2, 4, lowest_value);
    expect_reds("an image smaller than a cell", image, 3, 2, u8.[255, 255, 255, 255, 255, 255]);
    unload_image(image);
    image = gen_image_cellular(3, 2, 1);
    expect_reds("cells of one pixel", image, 3, 2, u8.[0, 0, 0, 0, 0, 0]);
    unload_image(image);
    print("Cells\n");
}

check_perlin_noise :: () {
    image, error := gen_image_perlin_noise(3, 4, 0, 0, 3);
    require(!error, "Perlin noise failed: %", error);
    expect_reds("Perlin noise at whole coordinates", image, 3, 4, u8.[128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128]);
    unload_image(image);

    whole := gen_image_perlin_noise(40, 30, 0, 0, 4);
    moved := gen_image_perlin_noise(40, 30, 7, 5, 4);
    varied := false;
    for y: 0..cast(s32) 24 for x: 0..cast(s32) 32 {
        color := get_image_color(moved, x, y);
        require(color == get_image_color(whole, x + 7, y + 5), "offset noise does not continue at %, %", x, y);
        if color.r != 128 varied = true;
    }
    require(varied, "Perlin noise is flat");
    unload_image(whole);
    unload_image(moved);

    for float32.[0, FLOAT32_MIN, -5, 1000000, FLOAT32_MAX] for offset: s32.[0, -2147483648, 2147483647] {
        extreme, extreme_error := gen_image_perlin_noise(3, 2, offset, offset, it);
        require(!extreme_error, "a scale of % failed: %", it, extreme_error);
        expect_image("extreme Perlin noise", extreme, 3, 2, .UNCOMPRESSED_R8G8B8A8);
        unload_image(extreme);
    }
    print("Perlin noise\n");
}

check_bad_arguments :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    image, error := gen_image_perlin_noise(3, 2, 0, 0, FLOAT32_NAN);
    expect_no_image("a NaN scale", image, error);
    image, error = gen_image_perlin_noise(3, 2, 0, 0, FLOAT32_INFINITY);
    expect_no_image("an infinite scale", image, error);
    for float32.[-0.001, 1.001, FLOAT32_NAN, FLOAT32_INFINITY] {
        image, error = gen_image_gradient_radial(3, 2, it, RED, BLUE);
        expect_no_image("a bad radial share", image, error);
        image, error = gen_image_gradient_square(3, 2, it, RED, BLUE);
        expect_no_image("a bad square share", image, error);
        image, error = gen_image_white_noise(3, 2, it);
        expect_no_image("a bad white share", image, error);
    }
    for s32.[0, -1, -2147483648] {
        image, error = gen_image_checked(3, 2, it, 1, RED, BLUE);
        expect_no_image("a bad cell width", image, error);
        image, error = gen_image_checked(3, 2, 1, it, RED, BLUE);
        expect_no_image("a bad cell height", image, error);
        image, error = gen_image_cellular(3, 2, it);
        expect_no_image("a bad cell size", image, error);
        expect_bad_size(it, 2);
        expect_bad_size(3, it);
    }
    expect_bad_size(2147483647, 2147483647);
    require(tracker.requests == 0, "a bad argument reached the allocator");
    print("Bad arguments\n");
}

expect_bad_size :: (width: s32, height: s32) {
    image, error := gen_image_gradient_linear(width, height, 0, RED, BLUE);
    expect_no_image("a gradient of a bad size", image, error);
    image, error = gen_image_gradient_radial(width, height, 0, RED, BLUE);
    expect_no_image("a radial gradient of a bad size", image, error);
    image, error = gen_image_gradient_square(width, height, 0, RED, BLUE);
    expect_no_image("a square gradient of a bad size", image, error);
    image, error = gen_image_checked(width, height, 1, 1, RED, BLUE);
    expect_no_image("a checked image of a bad size", image, error);
    image, error = gen_image_white_noise(width, height, 0.5);
    expect_no_image("white noise of a bad size", image, error);
    image, error = gen_image_perlin_noise(width, height, 0, 0, 1);
    expect_no_image("Perlin noise of a bad size", image, error);
    image, error = gen_image_cellular(width, height, 1);
    expect_no_image("a cellular image of a bad size", image, error);
}

check_refused_allocations :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    for 1..2 {
        tracker.requests = 0;
        tracker.refused_request = it;
        image, error := gen_image_cellular(9, 8, 2);
        expect_no_image("a refused cellular image", image, error);
        require(tracker.requests == it, "refusing allocation % left % requests", it, tracker.requests);
        require(tracker.live == 0, "refusing allocation % left % allocations", it, tracker.live);
    }
    tracker.requests = 0;
    tracker.refused_request = 1;
    image, error := gen_image_gradient_linear(9, 8, 0, RED, BLUE);
    expect_no_image("a refused gradient", image, error);

    tracker.refused_request = 0;
    image, error = gen_image_cellular(9, 8, 2);
    require(!error && tracker.live == 1, "a cellular image left % allocations: %", tracker.live, error);
    unload_image(image);
    require(tracker.live == 0, "% allocations are left", tracker.live);
    print("Refused allocations\n");
}

START :: Color.{255, 7, 90, 20};
END :: Color.{3, 250, 90, 240};

check_raylib_gradients :: () {
    straight, slanted, centered, checks: Difference;
    sizes := s32.[160, 100, 100, 161, 37, 37];
    for index: 0..2 {
        width, height := sizes[index * 2], sizes[index * 2 + 1];
        for degrees: s32.[0, 45, 90, 135, 180, 225, 270, 315, 20] {
            ours := gen_image_gradient_linear(width, height, degrees, START, END);
            theirs := Raylib.GenImageGradientLinear(width, height, degrees, raylib_color(START), raylib_color(END));
            if degrees == 0 || degrees == 90 {
                compare_with_raylib(*straight, tprint("% degrees", degrees), ours, theirs, -1, 1);
            } else {
                limit := 2 * 255 / (min(width, height) + 1) + 2;
                compare_with_raylib(*slanted, tprint("% degrees", degrees), ours, theirs, -limit, limit);
            }
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        for float32.[0, 0.25, 0.9] {
            ours := gen_image_gradient_radial(width, height, it, START, END);
            theirs := Raylib.GenImageGradientRadial(width, height, it, raylib_color(START), raylib_color(END));
            compare_with_raylib(*centered, "radial gradient", ours, theirs, 0, 1);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
            ours = gen_image_gradient_square(width, height, it, START, END);
            theirs = Raylib.GenImageGradientSquare(width, height, it, raylib_color(START), raylib_color(END));
            compare_with_raylib(*centered, "square gradient", ours, theirs, 0, 1);
            unload_image(ours);
            Raylib.UnloadImage(theirs);
        }
        ours := gen_image_checked(width, height, 7, 11, START, END);
        theirs := Raylib.GenImageChecked(width, height, 7, 11, raylib_color(START), raylib_color(END));
        compare_with_raylib(*checks, "checked image", ours, theirs, 0, 0);
        unload_image(ours);
        Raylib.UnloadImage(theirs);
    }
    report("GenImageGradientLinear at 0 and 90 degrees", straight);
    report("GenImageGradientLinear at other angles", slanted);
    report("GenImageGradientRadial and Square", centered);
    report("GenImageChecked", checks);
}

raylib_percent :: (low: int, high: int) -> s32 {
    return cast(s32) (Raylib.GetRandomValue(0, 99) * (high + 1) / 100);
}

raylib_value :: (low: int, high: int) -> s32 {
    return Raylib.GetRandomValue(xx low, xx high);
}

check_raylib_noise :: () {
    white, perlin, cells: Difference;
    for float32.[0, 0.25, 0.5, 1] {
        Raylib.SetRandomSeed(5);
        ours := gen_image_white_noise(61, 47, it, raylib_percent);
        Raylib.SetRandomSeed(5);
        theirs := Raylib.GenImageWhiteNoise(61, 47, it);
        compare_with_raylib(*white, "white noise", ours, theirs, 0, 0);
        unload_image(ours);
        Raylib.UnloadImage(theirs);
    }
    sizes := s32.[96, 64, 50, 90];
    for index: 0..1 for scale: float32.[1, 4.5, 20] for offset: s32.[0, 300, -77] {
        width, height := sizes[index * 2], sizes[index * 2 + 1];
        ours := gen_image_perlin_noise(width, height, offset, 2 * offset, scale);
        theirs := Raylib.GenImagePerlinNoise(width, height, offset, 2 * offset, scale);
        compare_with_raylib(*perlin, "Perlin noise", ours, theirs, 0, 1);
        unload_image(ours);
        Raylib.UnloadImage(theirs);
    }
    for s32.[1, 5, 16, 200] {
        Raylib.SetRandomSeed(9);
        ours := gen_image_cellular(90, 70, it, raylib_value);
        Raylib.SetRandomSeed(9);
        theirs := Raylib.GenImageCellular(90, 70, it);
        compare_with_raylib(*cells, "cellular image", ours, theirs, 0, 1);
        unload_image(ours);
        Raylib.UnloadImage(theirs);
    }
    report("GenImageWhiteNoise", white);
    report("GenImagePerlinNoise", perlin);
    report("GenImageCellular", cells);
}

main :: () {
    Raylib.SetTraceLogLevel(7);
    check_linear_gradients();
    check_centered_gradients();
    check_checks();
    check_white_noise();
    check_cells();
    check_perlin_noise();
    check_bad_arguments();
    check_refused_allocations();
    check_raylib_gradients();
    check_raylib_noise();
    print("PASS image patterns\n");
}
