#import "Basic";
#import "Math";
#import "mrknlib";

GUARD :: 64;
GUARD_BYTE :: 0xa5;

FORMATS :: PixelFormat.[
    .UNCOMPRESSED_GRAYSCALE, .UNCOMPRESSED_GRAY_ALPHA, .UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4, .UNCOMPRESSED_R8G8B8A8,
    .UNCOMPRESSED_R32, .UNCOMPRESSED_R32G32B32, .UNCOMPRESSED_R32G32B32A32, .UNCOMPRESSED_R16, .UNCOMPRESSED_R16G16B16, .UNCOMPRESSED_R16G16B16A16
];

Letter :: struct {
    letter: u8;
    color: Color;
}

LETTERS :: Letter.[
    .{#char ".", BLANK}, .{#char "R", RED}, .{#char "G", GREEN}, .{#char "B", BLUE},
    .{#char "W", WHITE}, .{#char "Y", YELLOW}, .{#char "K", BLACK}
];

Tracker :: struct {
    original: Allocator;
    live: s64;
    requests: s64;
    refuse: bool;
}

Paint :: enum {
    CLEAR;
    PIXEL;
    POSITION;
    LINE;
    LINE_STRIP;
    TRIANGLE;
    TRIANGLE_GRADIENT;
    TRIANGLE_LINES;
    TRIANGLE_FAN;
    TRIANGLE_STRIP;
    RECTANGLE;
    TURNED_RECTANGLE;
    RECTANGLE_GRADIENT;
    RECTANGLE_LINES;
    CIRCLE;
    CIRCLE_GRADIENT;
    CIRCLE_LINES;
    IMAGE;
    IMAGE_REGION;
}

NUMBERS_USED :: s64.[0, 0, 2, 4, 8, 6, 6, 6, 8, 8, 4, 7, 4, 4, 2, 3, 2, 4, 11];
MOST_NUMBERS :: 11;

seed: u32 = 88172645;

random_below :: (limit: s64) -> s64 {
    seed ^= seed << 13;
    seed ^= seed >> 17;
    seed ^= seed << 5;
    return seed % limit;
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
        if tracker.refuse return null;
        if !old_memory tracker.live += 1;
    }
    if mode == .FREE && old_memory tracker.live -= 1;
    return tracker.original.proc(mode, size, old_size, old_memory, tracker.original.data);
}

letter_of :: (color: Color) -> u8 {
    for LETTERS if it.color == color return it.letter;
    return #char "?";
}

color_of :: (letter: u8) -> Color {
    for LETTERS if it.letter == letter return it.color;
    require(false, "no color for letter %", letter);
    return BLANK;
}

image_of :: (rows: ..string) -> Image {
    image, error := gen_image_color(cast(s32) rows[0].count, cast(s32) rows.count, BLANK);
    require(!error, "a test image failed: %", error);
    colors: [] Color = .{image.data.count / 4, cast(*Color) image.data.data};
    for row, y: rows for x: 0..row.count-1 colors[y * row.count + x] = color_of(row[x]);
    return image;
}

expect_picture :: (name: string, image: *Image, rows: ..string) {
    require(image.width == rows[0].count && image.height == rows.count, "% is % by %", name, image.width, image.height);
    for row, y: rows for x: 0..row.count-1 {
        letter := letter_of(get_image_color(image.*, cast(s32) x, cast(s32) y));
        if letter == row[x] continue;
        print("% differs at %, %\n", name, x, y);
        for line: 0..image.height-1 {
            for column: 0..image.width-1 print_character(letter_of(get_image_color(image.*, column, line)));
            print("\n");
        }
        require(false, "% is wrong", name);
    }
    unload_image(image.*);
}

expect_colors :: (name: string, image: *Image, expected: ..Color) {
    require(image.width * image.height == expected.count, "% has % by % pixels", name, image.width, image.height);
    for expected {
        x, y := cast(s32) it_index % image.width, cast(s32) it_index / image.width;
        color := get_image_color(image.*, x, y);
        require(color == it, "% at %, % is % instead of %", name, x, y, color, it);
    }
    unload_image(image.*);
}

canvas :: (width: s32, height: s32, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    image, error := gen_image_color(width, height, BLANK);
    if !error _, error = image_format(*image, format);
    require(!error, "a canvas failed: %", error);
    return image;
}

check_pixels_and_lines :: () {
    image := canvas(5, 4);
    image_draw_pixel(*image, 0, 0, RED);
    image_draw_pixel(*image, 4, 3, GREEN);
    image_draw_pixel(*image, .{2.9, 1.9}, BLUE);
    for s32.[-1, 5] { image_draw_pixel(*image, it, 1, WHITE); image_draw_pixel(*image, .{cast(float32) it, 1}, WHITE); }
    for s32.[-1, 4] { image_draw_pixel(*image, 1, it, WHITE); image_draw_pixel(*image, .{1, cast(float32) it}, WHITE); }
    expect_picture("pixels", *image, "R....", "..B..", ".....", "....G");

    for forward: bool.[true, false] {
        image = canvas(9, 6);
        if forward image_draw_line(*image, .{1, 1}, .{7, 4}, RED);
        else image_draw_line(*image, .{7, 4}, .{1, 1}, RED);
        expect_picture("shallow line", *image,
            ".........", ".R.......", "..RR.....", "....RR...", "......RR.", ".........");
    }

    image = canvas(4, 3);
    image_draw_line(*image, .{-2, 1}, .{6, 1}, RED);
    expect_picture("line past both sides", *image, "....", "RRRR", "....");

    image = canvas(3, 4);
    image_draw_line(*image, .{1, 9}, .{1, -9}, RED);
    expect_picture("line past top and bottom", *image, ".R.", ".R.", ".R.", ".R.");

    image = canvas(6, 5);
    image_draw_line(*image, .{2, 0}, .{3, 4}, 3, RED);
    expect_picture("steep line 3 wide", *image, ".RRR..", ".RRR..", "..RRR.", "..RRR.", "..RRR.");

    image = canvas(6, 5);
    image_draw_line(*image, .{1, 2}, .{4, 2}, 2, RED);
    expect_picture("level line 2 wide", *image, "......", "......", ".RRRR.", ".RRRR.", "......");

    image = canvas(5, 5);
    image_draw_line(*image, .{0, 0}, .{4, 4}, 2, RED);
    expect_picture("diagonal line 2 wide", *image, "RR...", ".RR..", "..RR.", "...RR", "....R");

    image = canvas(5, 3);
    image_draw_line(*image, .{1.4, 0.6}, .{1.4, 0.6}, RED);
    image_draw_line(*image, .{3, 2}, .{3, 2}, 3, GREEN);
    image_draw_line(*image, .{0, 0}, .{4, 0}, 0, BLUE);
    image_draw_line(*image, .{0, 0}, .{4, 0}, -7, BLUE);
    expect_picture("lines of one point and no thickness", *image, ".....", ".R...", "..GGG");

    image = canvas(5, 4);
    image_draw_line(*image, .{-1.2, 0}, .{-1.2, 3}, RED);
    image_draw_line(*image, .{-0.5, 0}, .{-0.5, 3}, GREEN);
    expect_picture("lines rounded to the nearest pixel", *image, "G....", "G....", "G....", "G....");

    image = canvas(6, 4);
    image_draw_line_strip(*image, .[.{0, 3}, .{0, 0}, .{3, 0}, .{3, 0}, .{3, 2}], RED);
    image_draw_line_strip(*image, .[.{5, 3}], GREEN);
    image_draw_line_strip(*image, .[], GREEN);
    expect_picture("line strip", *image, "RRRR..", "R..R..", "R..R..", "R.....");
    print("Pixels and lines\n");
}

check_triangles :: () {
    corners := Vector2.[.{1, 1}, .{7, 1}, .{1, 4}];
    for first: 0..2 for step: 1..2 {
        image := canvas(9, 6);
        image_draw_triangle(*image, corners[first], corners[(first + step) % 3], corners[(first + 2 * step) % 3], RED);
        expect_picture("triangle in each corner order", *image,
            ".........", ".RRRRRRR.", ".RRRRR...", ".RRR.....", ".R.......", ".........");
    }

    image := canvas(5, 5);
    image_draw_triangle_lines(*image, .{0, 0}, .{4, 0}, .{0, 4}, RED);
    expect_picture("triangle outline", *image, "RRRRR", "R..R.", "R.R..", "RR...", "R....");

    image = canvas(4, 4);
    image_draw_triangle(*image, .{-9, -9}, .{30, -9}, .{-9, 30}, RED);
    expect_picture("triangle around the image", *image, "RRRR", "RRRR", "RRRR", "RRRR");

    image = canvas(4, 4);
    image_draw_triangle(*image, .{1, 1}, .{1, 1}, .{1, 1}, RED);
    image_draw_triangle(*image, .{0, 3}, .{3, 3}, .{1, 3}, GREEN);
    image_draw_triangle(*image, .{2.2, 1.2}, .{2.8, 1.2}, .{2.2, 1.8}, BLUE);
    expect_picture("triangles without area", *image, "....", ".R..", "....", "GGGG");

    image = canvas(6, 6);
    image_draw_triangle_fan(*image, .[.{0, 0}, .{4, 0}, .{4, 4}, .{0, 4}], RED);
    image_draw_triangle_fan(*image, .[.{5, 5}, .{5, 0}], GREEN);
    image_draw_triangle_fan(*image, .[], GREEN);
    expect_picture("fan", *image, "RRRRR.", "RRRRR.", "RRRRR.", "RRRRR.", "RRRRR.", "......");

    image = canvas(5, 5);
    image_draw_triangle_strip(*image, .[.{0, 0}, .{0, 3}, .{3, 0}, .{3, 3}], RED);
    image_draw_triangle_strip(*image, .[.{4, 4}, .{4, 0}], GREEN);
    expect_picture("strip", *image, "RRRR.", "RRRR.", "RRRR.", "RRRR.", ".....");
    print("Triangles\n");
}

check_shared_edges :: () {
    both_total := 0;
    for 1..2000 {
        lower_left, upper_right := canvas(24, 17), canvas(24, 17);
        together := canvas(24, 17);
        a, b, c, d := Vector2.{0, 0}, Vector2.{0, 16}, Vector2.{23, 0}, Vector2.{23, 16};
        image_draw_triangle(*lower_left, a, b, d, RED);
        image_draw_triangle(*upper_right, a, c, d, RED);
        for y: 0..cast(s32) 16 for x: 0..cast(s32) 22 {
            on_edge := y * 23 == x * 16;
            left, right := get_image_color(lower_left, x, y) == RED, get_image_color(upper_right, x, y) == RED;
            require(left || right, "pixel %, % between two triangles is empty", x, y);
            require((left && right) == on_edge, "pixel %, % away from the shared edge is painted twice", x, y);
            if left && right both_total += 1;
        }

        pivot := Vector2.{random_below(23000) / 1000.0, random_below(16000) / 1000.0};
        border: [9] Vector2;
        border[0] = .{0, 0};
        border[1] = .{random_below(23000) / 1000.0, 0};
        border[2] = .{23, 0};
        border[3] = .{23, random_below(16000) / 1000.0};
        border[4] = .{23, 16};
        border[5] = .{random_below(23000) / 1000.0, 16};
        border[6] = .{0, 16};
        border[7] = .{0, random_below(16000) / 1000.0};
        border[8] = .{0, 0};
        for 1..8 image_draw_triangle(*together, pivot, border[it - 1], border[it], RED);
        for y: 0..cast(s32) 16 for x: 0..cast(s32) 23 {
            require(get_image_color(together, x, y) == RED, "eight triangles around % leave a gap at %, %", pivot, x, y);
        }
        unload_image(lower_left);
        unload_image(upper_right);
        unload_image(together);
    }
    print("Shared edges, 2000 fans without a gap\n");
}

check_rectangles :: () {
    image := canvas(6, 5);
    image_draw_rectangle(*image, .{1, 2, 4, 2}, RED);
    expect_picture("rectangle", *image, "......", "......", ".RRRR.", ".RRRR.", "......");

    image = canvas(6, 5);
    image_draw_rectangle(*image, .{-2, -2, 4, 3}, RED);
    image_draw_rectangle(*image, .{4, -1, 9, 2}, GREEN);
    image_draw_rectangle(*image, .{-1, 3, 2, 9}, BLUE);
    image_draw_rectangle(*image, .{5, 4, 1, 1}, WHITE);
    expect_picture("rectangles past each corner", *image, "RR..GG", "......", "......", "B.....", "B....W");

    image = canvas(4, 3);
    image_draw_rectangle(*image, .{1, 1, 0, 2}, RED);
    image_draw_rectangle(*image, .{1, 1, 2, 0}, RED);
    image_draw_rectangle(*image, .{3, 2, -2, -2}, RED);
    image_draw_rectangle(*image, .{1, 1, 0.9, 2}, RED);
    image_draw_rectangle(*image, .{4, 0, 2, 3}, RED);
    image_draw_rectangle(*image, .{0, 3, 4, 2}, RED);
    image_draw_rectangle(*image, .{-2, 0, 2, 3}, RED);
    image_draw_rectangle(*image, .{0, 0, 0, 5}, .{}, 57, RED);
    image_draw_rectangle(*image, .{0, 0, -3, 5}, .{}, 57, RED);
    image_draw_rectangle_gradient(*image, .{2, 2, -2, -2}, RED, GREEN, BLUE, WHITE);
    expect_picture("empty rectangles", *image, "....", "....", "....");

    image = canvas(4, 3);
    image_draw_rectangle(*image, .{0.5, 0.5, 9, 9}, RED);
    expect_picture("rectangle with fractions around the image", *image, "RRRR", "RRRR", "RRRR");

    image = canvas(9, 7);
    image_draw_rectangle(*image, .{3, 2, 6, 2}, .{3, 1}, 90, RED);
    expect_picture("rectangle after a quarter turn", *image,
        ".....RR..", ".....RR..", ".....RR..", ".....RR..", ".....RR..", ".....RR..", ".........");

    image = canvas(4, 3);
    image_draw_rectangle(*image, .{0.5, 0.5, 2, 1}, .{}, 0, RED);
    expect_picture("rectangle whose edges cross pixel centers", *image, "RR..", "....", "....");

    image = canvas(4, 3);
    image_draw_rectangle(*image, .{2.5, 0.5, 2, 2}, .{}, 90, RED);
    expect_picture("the same after a quarter turn", *image, ".RR.", ".RR.", "....");

    image = canvas(8, 8);
    image_draw_rectangle(*image, .{2, 2, 4, 4}, .{2, 2}, 45, RED);
    expect_picture("rectangle after an eighth turn", *image,
        "........", "........", "...RR...", "..RRRR..", "..RRRR..", "...RR...", "........", "........");

    image = canvas(8, 7);
    image_draw_rectangle_lines(*image, .{1, 1, 6, 5}, 1, RED);
    expect_picture("border", *image,
        "........", ".RRRRRR.", ".R....R.", ".R....R.", ".R....R.", ".RRRRRR.", "........");

    image = canvas(8, 7);
    image_draw_rectangle_lines(*image, .{1, 1, 6, 5}, 2, RED);
    expect_picture("border 2 wide", *image,
        "........", ".RRRRRR.", ".RRRRRR.", ".RR..RR.", ".RRRRRR.", ".RRRRRR.", "........");

    image = canvas(6, 5);
    image_draw_rectangle_lines(*image, .{1, 1, 4, 3}, 2000000000, RED);
    image_draw_rectangle_lines(*image, .{0, 0, 6, 5}, 0, GREEN);
    image_draw_rectangle_lines(*image, .{0, 0, 6, 5}, -3, GREEN);
    expect_picture("border wider than its rectangle", *image, "......", ".RRRR.", ".RRRR.", ".RRRR.", "......");

    image = canvas(5, 4);
    image_draw_rectangle_lines(*image, .{-2, 1, 5, 9}, 1, RED);
    expect_picture("border past the corner", *image, ".....", "RRR..", "..R..", "..R..");
    print("Rectangles\n");
}

check_circles :: () {
    image := canvas(9, 9);
    image_draw_circle(*image, .{4, 4}, 3, RED);
    expect_picture("circle", *image, ".........", "...RRR...", "..RRRRR..", ".RRRRRRR.", ".RRRRRRR.",
        ".RRRRRRR.", "..RRRRR..", "...RRR...", ".........");

    image = canvas(9, 9);
    image_draw_circle_lines(*image, .{4, 4}, 4, RED);
    expect_picture("circle outline", *image, "...RRR...", "..R...R..", ".R.....R.", "R.......R", "R.......R",
        "R.......R", ".R.....R.", "..R...R..", "...RRR...");

    image = canvas(5, 4);
    image_draw_circle(*image, .{0, 0}, 3, RED);
    expect_picture("circle at a corner", *image, "RRRR.", "RRRR.", "RRR..", "RR...");

    image = canvas(5, 3);
    image_draw_circle(*image, .{1, 1}, 0, RED);
    image_draw_circle_lines(*image, .{3, 1}, 0, GREEN);
    image_draw_circle(*image, .{2, 1}, -1, BLUE);
    image_draw_circle_lines(*image, .{2, 1}, -1, BLUE);
    image_draw_circle_gradient(*image, .{2, 1}, 0, BLUE, BLUE);
    image_draw_circle_gradient(*image, .{2, 1}, -4, BLUE, BLUE);
    expect_picture("circles without a radius", *image, ".....", ".R.G.", ".....");

    image = canvas(3, 4);
    image_draw_circle(*image, .{1, 2}, 50, RED);
    image_draw_circle_lines(*image, .{1, 2}, 50, GREEN);
    expect_picture("circle around the image", *image, "RRR", "RRR", "RRR", "RRR");
    print("Circles\n");
}

check_huge_shapes :: () {
    image := canvas(5, 4);
    image_draw_line(*image, .{-1000000000, -1000000000}, .{1000000000, 1000000000}, RED);
    expect_picture("line between far corners", *image, "R....", ".R...", "..R..", "...R.");

    image = canvas(5, 4);
    image_draw_line(*image, .{0, 0}, .{1000000000, 500000000}, RED);
    expect_picture("line to a far point", *image, "R....", ".RR..", "...RR", ".....");

    image = canvas(5, 3);
    image_draw_line(*image, .{-3000000, -1000000}, .{3000000, 1000000}, RED);
    expect_picture("line with a slope of one third", *image, "RR...", "..RRR", ".....");

    image = canvas(5, 4);
    image_draw_line(*image, .{0, 1}, .{4, 1}, 2147483647, RED);
    expect_picture("line of the largest thickness", *image, "RRRRR", "RRRRR", "RRRRR", "RRRRR");

    image = canvas(5, 4);
    image_draw_circle(*image, .{-1000000000, 2}, 1000000000, RED);
    image_draw_circle_lines(*image, .{1000000000, 2}, 999999936, GREEN);
    expect_picture("circle that ends in the first column", *image, "R....", "R....", "R....", "R....");

    image = canvas(5, 4);
    image_draw_triangle(*image, .{-1000000000, 2}, .{1000000000, 2}, .{0, 1000000000}, RED);
    image_draw_rectangle(*image, .{3, -1000000000, 1000000000, 2000000000}, GREEN);
    expect_picture("triangle and rectangle past the image", *image, "...GG", "...GG", "RRRGG", "RRRGG");
    print("Huge shapes\n");
}

check_gradients :: () {
    red, green, blue := Color.{200, 0, 0, 255}, Color.{0, 200, 0, 255}, Color.{0, 0, 200, 255};
    image := canvas(2, 2);
    image_draw_rectangle_gradient(*image, .{0, 0, 2, 2}, red, green, blue, .{200, 200, 0, 255});
    expect_colors("four corner colors", *image,
        .{200, 0, 0, 255}, .{200, 100, 0, 255}, .{100, 100, 0, 255}, .{100, 100, 50, 255});

    image = canvas(4, 1);
    image_draw_rectangle_gradient(*image, .{-2, 0, 8, 1}, .{0, 0, 0, 0}, .{0, 0, 0, 0}, .{80, 160, 240, 255}, .{80, 160, 240, 255});
    expect_colors("clipped level gradient", *image,
        .{20, 40, 60, 64}, .{30, 60, 90, 96}, .{40, 80, 120, 128}, .{50, 100, 150, 159});

    image = canvas(5, 5);
    image_draw_triangle_gradient(*image, .{0, 0}, .{4, 0}, .{0, 4}, red, green, blue);
    expect_colors("three corner colors", *image,
        .{200, 0, 0, 255}, .{150, 50, 0, 255}, .{100, 100, 0, 255}, .{50, 150, 0, 255}, .{0, 200, 0, 255},
        .{150, 0, 50, 255}, .{100, 50, 50, 255}, .{50, 100, 50, 255}, .{0, 150, 50, 255}, BLANK,
        .{100, 0, 100, 255}, .{50, 50, 100, 255}, .{0, 100, 100, 255}, BLANK, BLANK,
        .{50, 0, 150, 255}, .{0, 50, 150, 255}, BLANK, BLANK, BLANK,
        .{0, 0, 200, 255}, BLANK, BLANK, BLANK, BLANK);

    image = canvas(4, 4);
    image_draw_triangle_gradient(*image, .{0, 0}, .{3, 0}, .{0, 3}, red, green, blue);
    center := get_image_color(image, 1, 1);
    require(center == .{67, 67, 67, 255}, "the center of a triangle is %", center);
    unload_image(image);

    image = canvas(5, 1);
    image_draw_triangle_gradient(*image, .{0, 0}, .{4, 0}, .{4, 0}, .{0, 0, 0, 255}, red, red);
    expect_colors("gradient triangle without area", *image,
        .{0, 0, 0, 255}, .{50, 0, 0, 255}, .{100, 0, 0, 255}, .{150, 0, 0, 255}, .{200, 0, 0, 255});

    image = canvas(5, 3);
    image_draw_circle_gradient(*image, .{2.5, 0.5}, 2.5, .{200, 0, 40, 255}, .{0, 200, 40, 255});
    side := Color.{21, 179, 40, 255};
    expect_colors("gradient from a center", *image,
        .{40, 160, 40, 255}, .{120, 80, 40, 255}, .{200, 0, 40, 255}, .{120, 80, 40, 255}, .{40, 160, 40, 255},
        side, .{87, 113, 40, 255}, .{120, 80, 40, 255}, .{87, 113, 40, 255}, side,
        BLANK, side, .{40, 160, 40, 255}, side, BLANK);
    print("Gradients\n");
}

check_image_placement :: () {
    source := image_of("RG", "BW", "YK");
    defer unload_image(source);

    image := canvas(5, 4);
    image_draw_image(*image, source, 2, 1);
    expect_picture("image", *image, ".....", "..RG.", "..BW.", "..YK.");

    image = canvas(5, 4);
    image_draw_image(*image, source, -1, -1);
    image_draw_image(*image, source, 4, -2);
    image_draw_image(*image, source, -1, 3);
    image_draw_image(*image, source, 4, 2);
    image_draw_image(*image, source, 5, 0);
    image_draw_image(*image, source, 0, 4);
    expect_picture("images past each corner", *image, "W...Y", "K....", "....R", "G...B");

    image = canvas(3, 3);
    image_draw_image(*image, source, .{3, 0}, 90, 1);
    expect_picture("image after a quarter turn", *image, "YBR", "KWG", "...");
    image = canvas(3, 3);
    image_draw_image(*image, source, .{2, 3}, 180, 1);
    expect_picture("image after a half turn", *image, "KY.", "WB.", "GR.");
    image = canvas(3, 3);
    image_draw_image(*image, source, .{0, 2}, -90, 1);
    expect_picture("image after a quarter turn back", *image, "GWK", "RBY", "...");
    image = canvas(3, 3);
    image_draw_image(*image, source, .{0, 0}, 360, 1);
    expect_picture("image after a full turn", *image, "RG.", "BW.", "YK.");

    image = canvas(5, 6);
    image_draw_image(*image, source, .{0, 0}, 0, 2);
    expect_picture("image at twice the size", *image, "RRGG.", "RRGG.", "BBWW.", "BBWW.", "YYKK.", "YYKK.");
    image = canvas(5, 6);
    image_draw_image(*image, source, .{4, 6}, 0, -2);
    expect_picture("image at a scale of -2", *image, "KKYY.", "KKYY.", "WWBB.", "WWBB.", "GGRR.", "GGRR.");
    image = canvas(3, 2);
    image_draw_image(*image, source, .{0, 0}, 0, 0);
    image_draw_image(*image, source, .{0, 0, 2, 3}, .{0, 0, 0, 2}, .{}, 0);
    image_draw_image(*image, source, .{0, 0, 0, 3}, .{0, 0, 3, 2}, .{}, 0);
    image_draw_image(*image, source, .{2, 0, 5, 3}, .{0, 0, 3, 2}, .{}, 0);
    image_draw_image(*image, source, .{-5, -5, 5, 5}, .{0, 0, 3, 2}, .{}, 0);
    expect_picture("images without a size", *image, "...", "...");

    wide := image_of("RGBW", "WBGR");
    defer unload_image(wide);
    image = canvas(3, 2);
    image_draw_image(*image, wide, .{0, 0}, 0, 0.5);
    expect_picture("image at half the size", *image, "BR.", "...");

    image = canvas(6, 3);
    doubled := image_from_image(wide, .{1, 0, 2, 2});
    image_resize_nn(*doubled, 4, 2);
    image_draw_image(*image, doubled, 1, 1);
    unload_image(doubled);
    expect_picture("region at twice the width", *image, "......", ".GGBB.", ".BBGG.");
    image = canvas(6, 2);
    image_draw_image(*image, wide, .{-1, 0, 2, 1}, .{0, 0, 2, 1}, .{}, 0);
    image_draw_image(*image, wide, .{3, -4, 9, 5}, .{3, 0, 3, 2}, .{}, 0);
    expect_picture("regions partly outside the source", *image, "RR.WWW", "...WWW");
    image = canvas(5, 2);
    image_draw_image(*image, wide, .{0, 0, 4, 2}, .{-1.75, -0.5, 4.5, 2.5}, .{}, 0);
    expect_picture("region at a fraction before the first pixel", *image, "GBW..", "BGR..");
    image = canvas(6, 6);
    image_draw_image(*image, source, .{0, 0, 2, 2}, .{2, 2, 4, 2}, .{2, 1}, 90);
    expect_picture("region turned around its middle", *image,
        "......", "...BR.", "...BR.", "...WG.", "...WG.", "......");

    atlas := image_of("KKKK", "KRGK", "KKKK");
    image = canvas(4, 3);
    image_draw_image(*image, atlas, .{1, 1, 2, 1}, .{3, 0, 2, 1}, .{}, 90);
    unload_image(atlas);
    expect_picture("two atlas cells after a quarter turn", *image, "..R.", "..G.", "....");

    image = canvas(8, 8);
    red := gen_image_color(4, 4, RED);
    image_draw_image(*image, red, .{0, 0, 4, 4}, .{2, 2, 4, 4}, .{2, 2}, 45);
    unload_image(red);
    expect_picture("image after an eighth turn", *image,
        "........", "........", "...RR...", "..RRRR..", "..RRRR..", "...RR...", "........", "........");
    print("Image placement\n");
}

check_scaled_regions :: () {
    Scaled :: struct {
        inside, region, destination: Rectangle;
    }
    cases := Scaled.[
        .{.{2, 1, 4, 5}, .{2, 1, 4, 5}, .{3, 2, 11, 9}},
        .{.{0, 0, 9, 7}, .{0, 0, 9, 7}, .{1, 1, 4, 3}},
        .{.{0, 0, 9, 7}, .{0, 0, 9, 7}, .{-40, -30, 100, 90}},
        .{.{5, 4, 4, 3}, .{5, 4, 40, 30}, .{15, 14, 10, 12}},
        .{.{0, 0, 9, 7}, .{0, 0, 9, 7}, .{-6, 3, 9, 30}},
    ];
    source := random_image(9, 7);
    defer unload_image(source);
    for cases for degrees: float32.[0, 360] {
        image := canvas(20, 16);
        image_clear_background(*image, BLUE);
        expected := image_copy(image);
        done, error := image_draw_image(*image, source, it.region, it.destination, .{3, 2}, degrees);
        require(done, "scaling a region failed: %", error);
        piece := image_from_image(source, it.inside);
        image_resize(*piece, xx it.destination.width, xx it.destination.height);
        image_draw_image(*expected, piece, xx it.destination.x, xx it.destination.y);
        expect_same_pixels(tprint("% scaled to %", it.region, it.destination), image, expected);
        unload_image(piece);
        unload_image(expected);
        unload_image(image);
    }

    image := canvas(3, 2);
    halves := image_of("RB");
    done, error := image_draw_image(*image, halves, .{0, 0, 2, 1}, .{-1000000000, -7, 2000000000, 100}, .{}, 0);
    require(done, "a huge destination failed: %", error);
    unload_image(halves);
    average_of_red_and_blue := Color.{115, 81, 148, 255};
    expect_colors("the middle of a huge scaled image", *image, average_of_red_and_blue, average_of_red_and_blue, average_of_red_and_blue,
        average_of_red_and_blue, average_of_red_and_blue, average_of_red_and_blue);
    print("Scaled regions\n");
}

check_blending :: () {
    image := canvas(3, 1);
    write_pixels(image.data, .UNCOMPRESSED_R8G8B8A8, Color.[.{0, 0, 255, 255}, .{0, 255, 0, 128}, .{9, 9, 9, 0}]);
    half_red := gen_image_color(3, 1, .{255, 0, 0, 128});
    image_draw_image(*image, half_red, 0, 0);
    unload_image(half_red);
    expect_colors("half red over three opacities", *image, .{128, 0, 127, 255}, .{170, 85, 0, 192}, .{255, 0, 0, 128});

    image = canvas(3, 1);
    image_clear_background(*image, BLACK);
    brown := gen_image_color(1, 1, .{200, 100, 50, 255});
    image_draw_image(*image, brown, 0, 0, .{128, 255, 0, 255});
    image_draw_image(*image, brown, 1, 0, .{255, 255, 255, 128});
    image_draw_image(*image, brown, 2, 0, .{255, 255, 255, 0});
    expect_colors("tints", *image, .{100, 100, 0, 255}, .{100, 50, 25, 255}, BLACK);

    image = canvas(2, 1);
    image_clear_background(*image, BLACK);
    image_format(*brown, .UNCOMPRESSED_R8G8B8);
    image_draw_image(*image, brown, 0, 0, .{128, 255, 0, 255});
    unload_image(brown);
    expect_colors("tint of a source without alpha", *image, .{100, 100, 0, 255}, BLACK);

    image = canvas(2, 1);
    image_clear_background(*image, BLUE);
    image_draw_rectangle(*image, .{0, 0, 1, 1}, .{255, 0, 0, 128});
    expect_colors("a shape replaces the pixel", *image, .{255, 0, 0, 128}, BLUE);

    image = canvas(2, 1, .UNCOMPRESSED_R5G6B5);
    image_clear_background(*image, BLACK);
    half_white := gen_image_color(1, 1, .{255, 255, 255, 128});
    image_draw_image(*image, half_white, 0, 0);
    unload_image(half_white);
    packed := cast(*u16) image.data.data;
    require(packed[0] == 0x8410 && packed[1] == 0, "half white over black in R5G6B5 is % %", packed[0], packed[1]);
    unload_image(image);

    bright := canvas(4, 1, .UNCOMPRESSED_R32G32B32A32);
    write_pixels(bright.data, .UNCOMPRESSED_R32G32B32A32, Vector4.[.{4, 0.25, -1, 1}, .{4, 0, 0, 0.5}, .{7, 7, 7, 0}, .{7, 7, 7, FLOAT32_NAN}]);
    image = canvas(4, 1, .UNCOMPRESSED_R32G32B32A32);
    write_pixels(image.data, .UNCOMPRESSED_R32G32B32A32, Vector4.[.{FLOAT32_INFINITY, 0, 0, 1}, .{0, 2, 0, 1}, .{0.1, 0.2, 0.3, 0.4}, .{0.1, 0.2, 0.3, 0.4}]);
    image_draw_image(*image, bright, 0, 0);
    unload_image(bright);
    values := cast(*Vector4) image.data.data;
    expected := Vector4.[.{4, 0.25, -1, 1}, .{2, 1, 0, 1}, .{0.1, 0.2, 0.3, 0.4}, .{0.1, 0.2, 0.3, 0.4}];
    for expected require(memcmp(*values[it_index], *it, size_of(Vector4)) == 0, "float pixel % is %", it_index, values[it_index]);
    unload_image(image);

    for opacity: 0..255 {
        bottom, top := canvas(256, 1), canvas(256, 1);
        for x: 0..255 {
            set_pixel_color(array_view(bottom.data, x * 4), .{cast(u8) x, 77, 200, cast(u8) (255 - x)}, .UNCOMPRESSED_R8G8B8A8);
            set_pixel_color(array_view(top.data, x * 4), .{cast(u8) (255 - x), 180, cast(u8) x, cast(u8) opacity}, .UNCOMPRESSED_R8G8B8A8);
        }
        image_draw_image(*bottom, top, 0, 0);
        for x: 0..255 {
            under := opacity * 255;
            weight := (255 - x) * (255 - opacity);
            total := under + weight;
            if total == 0 continue;
            exact := Vector3.{((255 - x) * under + x * weight) / cast(float32) total,
                (180 * under + 77 * weight) / cast(float32) total, (x * under + 200 * weight) / cast(float32) total};
            color := get_image_color(bottom, cast(s32) x, 0);
            require(abs(color.r - exact.x) < 0.501 && abs(color.g - exact.y) < 0.501 &&
                abs(color.b - exact.z) < 0.501 && abs(color.a - total / 255.0) < 0.501,
                "opacity % over % is % instead of % and %", opacity, 255 - x, color, exact, total / 255.0);
        }
        unload_image(bottom);
        unload_image(top);
    }
    print("Blending\n");
}

random_image :: (width: s32, height: s32, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8) -> Image {
    image := canvas(width, height, format);
    pixel_size := bytes_per_pixel(format);
    for 0..width * height - 1 {
        color := Color.{cast(u8) random_below(256), cast(u8) random_below(256), cast(u8) random_below(256), cast(u8) random_below(256)};
        set_pixel_color(array_view(image.data, it * pixel_size), color, format);
    }
    return image;
}

expect_same_pixels :: (name: string, actual: Image, expected: Image) {
    require(cast(string) actual.data == cast(string) expected.data, "% differs from the expected picture", name);
}

check_overlap :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    for PixelFormat.[.UNCOMPRESSED_R8G8B8A8, .UNCOMPRESSED_R8G8B8, .UNCOMPRESSED_R32G32B32A32] {
        for position: Vector2.[.{2, 1}, .{-2, -1}, .{0, 0}, .{0, 1}, .{1, 0}] for turned: bool.[false, true] {
            image := random_image(9, 7, it);
            copy, expected := image_copy(image), image_copy(image);
            degrees: float32 = ifx turned then 23 else 0;
            painted, error := image_draw_image(*image, image, position, degrees, 1.5, .{255, 200, 255, 180});
            require(painted, "painting an image on itself failed: %", error);
            image_draw_image(*expected, copy, position, degrees, 1.5, .{255, 200, 255, 180});
            expect_same_pixels("an image painted on itself", image, expected);
            image_draw_image(*image, image, .{1, 1, 5, 4}, .{position.x, position.y, 8, 5}, .{}, 0);
            unload_image(copy);
            copy = image_copy(expected);
            image_draw_image(*expected, copy, .{1, 1, 5, 4}, .{position.x, position.y, 8, 5}, .{}, 0);
            expect_same_pixels("a region painted on its own image", image, expected);
            unload_image(image);
            unload_image(copy);
            unload_image(expected);
        }
    }

    memory := random_image(6, 8);
    expected := image_copy(memory);
    upper := Image.{width = 6, height = 5, data = array_view(memory.data, 0, 120)};
    lower := Image.{width = 6, height = 5, data = array_view(memory.data, 72, 120)};
    copy := image_copy(upper);
    image_draw_image(*lower, upper, 0, 0);
    target := Image.{width = 6, height = 5, data = array_view(expected.data, 72, 120)};
    image_draw_image(*target, copy, 0, 0);
    expect_same_pixels("borrowed images that share rows", memory, expected);
    unload_image(memory);
    unload_image(expected);
    unload_image(copy);
    require(tracker.live == 0, "painting left % allocations", tracker.live);

    image := random_image(8, 8);
    before := image_copy(image);
    tracker.refuse = true;
    painted, error := image_draw_image(*image, image, 1, 1);
    tracker.refuse = false;
    require(!painted && error.count > 0, "painting an image on itself without memory succeeded");
    expect_same_pixels("a refused call", image, before);
    unload_image(image);
    unload_image(before);
    require(tracker.live == 0, "a refused copy left % allocations", tracker.live);
    print("Overlap\n");
}

check_mip_levels :: () {
    tracker := Tracker.{original = context.allocator};
    push_allocator(track, *tracker);
    image := canvas(8, 6, .UNCOMPRESSED_R8G8B8);
    image_clear_background(*image, BLUE);
    image_mipmaps(*image);
    level, level_ok := image_level(image, 1);
    require(level_ok && image_draw_pixel(*level, 3, 2, RED), "painting a level failed");
    require(image.mipmaps == 4 && get_image_color(image_level(image, 1), 3, 2) == RED, "a painted level did not reach its image");
    require(get_image_color(image, 3, 2) == BLUE, "painting a level changed the first level");
    image_draw_image(*image, level, 0, 0);
    require(get_image_color(image, 3, 2) == RED && get_image_color(image, 4, 2) == BLUE, "a level was not painted on its image");
    require(is_image_valid(image) && image.mipmaps == 1 && image.data.count == 144,
        "a painted image has % levels and % bytes", image.mipmaps, image.data.count);
    unload_image(image);
    require(tracker.live == 0, "an image with dropped levels left % allocations", tracker.live);
    print("Mip levels\n");
}

paint :: (kind: Paint, image: *Image, source: Image, n: [MOST_NUMBERS] float32, thickness: s32 = 1) -> bool, error: string {
    a, b, c, d := Vector2.{n[0], n[1]}, Vector2.{n[2], n[3]}, Vector2.{n[4], n[5]}, Vector2.{n[6], n[7]};
    rectangle := Rectangle.{n[0], n[1], n[2], n[3]};
    ok: bool;
    error: string;
    if #complete kind == {
        case .CLEAR;              ok, error = image_clear_background(image, RED);
        case .PIXEL;              ok, error = image_draw_pixel(image, thickness, -thickness, RED);
        case .POSITION;           ok, error = image_draw_pixel(image, a, RED);
        case .LINE;               ok, error = image_draw_line(image, a, b, thickness, RED);
        case .LINE_STRIP;         ok, error = image_draw_line_strip(image, .[a, b, c, d], RED);
        case .TRIANGLE;           ok, error = image_draw_triangle(image, a, b, c, RED);
        case .TRIANGLE_GRADIENT;  ok, error = image_draw_triangle_gradient(image, a, b, c, RED, GREEN, BLUE);
        case .TRIANGLE_LINES;     ok, error = image_draw_triangle_lines(image, a, b, c, RED);
        case .TRIANGLE_FAN;       ok, error = image_draw_triangle_fan(image, .[a, b, c, d], RED);
        case .TRIANGLE_STRIP;     ok, error = image_draw_triangle_strip(image, .[a, b, c, d], RED);
        case .RECTANGLE;          ok, error = image_draw_rectangle(image, rectangle, RED);
        case .TURNED_RECTANGLE;   ok, error = image_draw_rectangle(image, rectangle, .{n[5], n[6]}, n[4], RED);
        case .RECTANGLE_GRADIENT; ok, error = image_draw_rectangle_gradient(image, rectangle, RED, GREEN, BLUE, WHITE);
        case .RECTANGLE_LINES;    ok, error = image_draw_rectangle_lines(image, rectangle, thickness, RED);
        case .CIRCLE;             ok, error = image_draw_circle(image, a, thickness, RED);
        case .CIRCLE_GRADIENT;    ok, error = image_draw_circle_gradient(image, a, n[2], RED, BLUE);
        case .CIRCLE_LINES;       ok, error = image_draw_circle_lines(image, a, thickness, RED);
        case .IMAGE;              ok, error = image_draw_image(image, source, a, n[3], n[2]);
        case .IMAGE_REGION;
            ok, error = image_draw_image(image, source, rectangle, .{n[4], n[5], n[6], n[7]}, .{n[9], n[10]}, n[8]);
    }
    return ok, error;
}

expect_refusal :: (name: string, kind: Paint, image: Image, source: Image, numbers: [MOST_NUMBERS] float32) {
    attempt := image;
    before: [512] u8;
    memcpy(before.data, image.data.data, min(image.data.count, before.count));
    ok, error := paint(kind, *attempt, source, numbers);
    require(!ok && error.count > 0, "% with % succeeded", kind, name);
    require(memcmp(*attempt, *image, size_of(Image)) == 0, "% with % changed the image", kind, name);
    require(memcmp(before.data, image.data.data, min(image.data.count, before.count)) == 0,
        "% with % changed the pixels", kind, name);
}

check_refusals :: () {
    good := float32.[1, 1, 3, 2, 2, 3, 1, 2, 0.5, 1, 1];
    image := gen_image_color(5, 4, BLUE);
    image_mipmaps(*image);
    source := gen_image_color(2, 2, GREEN);
    defer unload_image(image);
    defer unload_image(source);

    calls := 0;
    for kind: Paint.CLEAR..Paint.IMAGE_REGION {
        for slot: 0..NUMBERS_USED[cast(s64) kind]-1 for float32.[FLOAT32_NAN, FLOAT32_INFINITY, -FLOAT32_INFINITY] {
            numbers := good;
            numbers[slot] = it;
            expect_refusal(tprint("% as number %", it, slot), kind, image, source, numbers);
            calls += 1;
        }

        pixels: [80] u8;
        broken := Image.{width = 5, height = 4, data = pixels};
        expect_refusal("an empty image", kind, .{}, source, good);
        broken.width = 0; expect_refusal("a width of 0", kind, broken, source, good);
        broken.width = -5; expect_refusal("a negative width", kind, broken, source, good);
        broken.width = 6; expect_refusal("too few pixels", kind, broken, source, good);
        broken.width = 5; broken.format = xx 99; expect_refusal("an unknown format", kind, broken, source, good);
        broken.format = .COMPRESSED_DXT1_RGB; broken.data.count = 16;
        require(is_image_valid(broken), "the compressed test image is invalid");
        expect_refusal("a compressed image", kind, broken, source, good);
        if kind >= .IMAGE {
            expect_refusal("a compressed source", kind, image, broken, good);
            expect_refusal("an empty source", kind, image, .{}, good);
        }
        ok, error := paint(kind, *Image.{width = 5, height = 4, data = pixels}, source, good);
        require(ok && !error, "% with good numbers failed: %", kind, error);
    }
    for s64.[2, 3, 6, 7] {
        numbers := good;
        numbers[it] = -1;
        expect_refusal(tprint("-1 as number %", it), .IMAGE_REGION, image, source, numbers);
    }
    print("Refusals, % calls with a NaN or infinity\n", calls);
}

check_bounds :: () {
    extremes := float32.[0, -1, 1, 0.5, -0.5, cast(float32) 1.0e-40, 3, 255, 256, 32767, 32768, 65536, 16777216, 1000000000, -1000000000,
        2147483648, -2147483648, cast(float32) 1.0e19, cast(float32) -1.0e19, cast(float32) 3.4e38, cast(float32) -3.4e38];
    thicknesses := s32.[0, 1, 2, 3, -1, 1000000000, 2147483647, -2147483648];
    calls := 0;
    for format: FORMATS for kind: Paint.CLEAR..Paint.IMAGE_REGION for 1..400 {
        width, height := cast(s32) (1 + random_below(20)), cast(s32) (1 + random_below(20));
        size := width * height * bytes_per_pixel(format);
        memory: [GUARD + 20 * 20 * 16 + GUARD] u8;
        memset(memory.data, GUARD_BYTE, memory.count);
        image := Image.{width = width, height = height, format = format, data = array_view(memory, GUARD, size)};
        image_clear_background(*image, BLUE);

        numbers: [MOST_NUMBERS] float32;
        for * numbers {
            if random_below(3) it.* = extremes[random_below(extremes.count)];
            else it.* = random_below(60000) / 1000.0 - 20;
        }
        if it % 2 for * numbers it.* = random_below(60000) / 1000.0 - 20;
        ok, error := paint(kind, *image, image, numbers, thicknesses[random_below(thicknesses.count)]);
        negative_size := kind == .IMAGE_REGION && (numbers[2] < 0 || numbers[3] < 0 || numbers[6] < 0 || numbers[7] < 0);
        require(ok != negative_size, "% with % in % returned % %", kind, numbers, format, ok, error);
        for 0..GUARD-1 require(memory[it] == GUARD_BYTE, "% with % wrote before a % image", kind, numbers, format);
        for GUARD+size..memory.count-1 require(memory[it] == GUARD_BYTE, "% with % wrote after a % image", kind, numbers, format);
        calls += 1;
    }
    print("Bounds, % random calls\n", calls);
}

main :: () {
    check_pixels_and_lines();
    check_triangles();
    check_shared_edges();
    check_rectangles();
    check_circles();
    check_huge_shapes();
    check_gradients();
    check_image_placement();
    check_scaled_regions();
    check_blending();
    check_overlap();
    check_mip_levels();
    check_refusals();
    check_bounds();
    print("PASS image_paint\n");
}
