gen_image_color :: (width: int, height: int, color: Color) -> Image, error: string {
    image, error := blank_image(width, height);
    if error return .{}, error;
    fill_pixels(image, color);
    return image, "";
}

gen_image_gradient_linear :: (width: int, height: int, direction: int, start: Color, end: Color) -> Image, error: string {
    image, error := blank_image(width, height);
    if error return .{}, error;

    right, down := gradient_direction(direction);
    reach := (Math.abs(right) * (width - 1) + Math.abs(down) * (height - 1)) / 2;
    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        along := (x - (width - 1) / 2.0) * right + (y - (height - 1) / 2.0) * down;
        amount := ifx reach > 0 then along / reach / 2 + 0.5 else 0.5;
        pixel.* = color_lerp(start, end, cast(float32) amount);
        pixel += 1;
    }
    return image, "";
}

gen_image_gradient_radial :: (width: int, height: int, density: float32, inner: Color, outer: Color) -> Image, error: string {
    if !is_share(density) return .{}, BAD_DENSITY;
    image, error := blank_image(width, height);
    if error return .{}, error;

    radius := min(width, height) / 2.0;
    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        across, down := x - width / 2.0, y - height / 2.0;
        distance := Math.sqrt(across * across + down * down) / radius;
        pixel.* = color_lerp(inner, outer, fade_amount(distance, density));
        pixel += 1;
    }
    return image, "";
}

gen_image_gradient_square :: (width: int, height: int, density: float32, inner: Color, outer: Color) -> Image, error: string {
    if !is_share(density) return .{}, BAD_DENSITY;
    image, error := blank_image(width, height);
    if error return .{}, error;

    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        across := Math.abs(x - width / 2.0) / (width / 2.0);
        down := Math.abs(y - height / 2.0) / (height / 2.0);
        pixel.* = color_lerp(inner, outer, fade_amount(max(across, down), density));
        pixel += 1;
    }
    return image, "";
}

gen_image_checked :: (width: int, height: int, checks_x: int, checks_y: int, col1: Color, col2: Color) -> Image, error: string {
    if checks_x < 1 || checks_y < 1 return .{}, "The cells of a checked image need a width and height of at least 1.";
    image, error := blank_image(width, height);
    if error return .{}, error;

    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        is_second := ((x / checks_x) ^ (y / checks_y)) & 1;
        pixel.* = ifx is_second then col2 else col1;
        pixel += 1;
    }
    return image, "";
}

gen_image_white_noise :: (width: int, height: int, factor: float32,
                          next_value: (low: int, high: int) -> s32 = get_random_value) -> Image, error: string {
    if !is_share(factor) return .{}, "The factor of a noise image must be from 0 to 1.";
    image, error := gen_image_color(width, height, BLACK);
    if error return .{}, error;

    limit := factor * NOISE_STEPS;
    pixel := cast(*Color) image.data.data;
    for 1..width * height {
        if next_value(0, NOISE_STEPS - 1) < limit pixel.* = WHITE;
        pixel += 1;
    }
    return image, "";
}

gen_image_perlin_noise :: (width: int, height: int, offset_x: int, offset_y: int, scale: float32) -> Image, error: string {
    if !Math.is_finite(scale) return .{}, "The scale of a noise image must be a finite number.";
    image, error := blank_image(width, height);
    if error return .{}, error;

    step := cast(float64) scale / min(width, height);
    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        noise := layered_noise((cast(float64) x + offset_x) * step, (cast(float64) y + offset_y) * step);
        value := cast(float32) ((noise + 1) / 2);
        pixel.* = color_from_normalized(.{value, value, value, 1});
        pixel += 1;
    }
    return image, "";
}

gen_image_cellular :: (width: int, height: int, tile_size: int,
                       next_value: (low: int, high: int) -> s32 = get_random_value) -> Image, error: string {
    if tile_size < 1 return .{}, "The tiles of a cellular image need a size of at least 1.";
    image, error := blank_image(width, height);
    if error return .{}, error;

    columns, rows := width / tile_size, height / tile_size;
    points: [] Cell_Point;
    defer free(points.data);
    if columns * rows > 0 {
        points = .{columns * rows, alloc(columns * rows * size_of(Cell_Point))};
        if !points.data {
            unload_image(image);
            return .{}, "Could not allocate memory for the cells of the image.";
        }
    }
    for * points {
        it.y = cast(float64) ((it_index / columns) * tile_size) + next_value(0, tile_size - 1);
        it.x = cast(float64) ((it_index % columns) * tile_size) + next_value(0, tile_size - 1);
    }

    pixel := cast(*Color) image.data.data;
    for y: 0..height - 1 for x: 0..width - 1 {
        column, row := x / tile_size, y / tile_size;
        nearest: float64 = Math.FLOAT64_INFINITY;
        for near_row: max(row - 1, 0)..min(row + 1, rows - 1) {
            for near_column: max(column - 1, 0)..min(column + 1, columns - 1) {
                point := points[near_row * columns + near_column];
                nearest = min(nearest, (x - point.x) * (x - point.x) + (y - point.y) * (y - point.y));
            }
        }
        step := min(Math.sqrt(nearest) * 256 / tile_size, 255.0);
        value := cast,trunc(u8) (step + 0.5);
        pixel.* = .{value, value, value, 255};
        pixel += 1;
    }
    return image, "";
}

gen_image_text :: (width: int, height: int, text: string) -> Image, error: string {
    image, error := blank_image(width, height, .UNCOMPRESSED_GRAYSCALE);
    if error return .{}, error;
    memcpy(image.data.data, text.data, min(text.count, image.data.count));
    return image, "";
}

image_text :: (text: string, font_size: int, color: Color) -> Image, error: string {
    size, spacing := default_text_size(font_size);
    image, error := image_text(get_font_default(), text, size, spacing, color);
    return image, error;
}

image_text :: (font: Font, text: string, font_size: float32, spacing: float32, tint: Color = WHITE) -> Image, error: string {
    area, error := text_area(font, text, font_size, spacing);
    if error return .{}, error;
    image:, error = blank_image(whole_pixels(area.x), whole_pixels(area.y));
    if error return .{}, error;
    ok:, error = image_draw_text(*image, font, text, .{}, font_size, spacing, tint);
    if !ok {
        unload_image(image);
        return .{}, error;
    }
    return image, "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

NOISE_STEPS : s32 : 0x100_0000;
NOISE_LAYERS :: 6;
AXIS_TOLERANCE :: 0.000001;
BAD_DENSITY :: "The density of a gradient must be from 0 to 1.";

Cell_Point :: struct {
    x, y: float64;
}

whole_pixels :: (length: float32) -> s64 {
    return cast,trunc(s64) clamp(Math.floor(cast(float64) length + 0.5), 0, Math.S32_MAX);
}

is_share :: (value: float32) -> bool {
    return value >= 0 && value <= 1;
}

gradient_direction :: (degrees: s64) -> right: float64, down: float64 {
    angle := (degrees % 360) * Math.PI64 / 180;
    right, down := Math.sin(angle), Math.cos(angle);
    if Math.abs(right) < AXIS_TOLERANCE right = 0;
    if Math.abs(down) < AXIS_TOLERANCE down = 0;
    return right, down;
}

fade_amount :: (distance: float64, density: float32) -> float32 {
    if distance <= density return 0;
    if distance >= 1 return 1;
    return cast(float32) ((distance - density) / (1 - cast(float64) density));
}

layered_noise :: (x: float64, y: float64) -> float64 {
    sum: float64;
    frequency, strength := 1.0, 1.0;
    for layer: 0..NOISE_LAYERS - 1 {
        sum += gradient_noise(x * frequency, y * frequency, layer) * strength;
        frequency *= 2;
        strength /= 2;
    }
    return sum;
}

gradient_noise :: (x: float64, y: float64, layer: s64) -> float64 {
    column, right := lattice_cell(x);
    row, down := lattice_cell(y);
    left_hash := NOISE_HASHES[(column + layer) & 255];
    right_hash := NOISE_HASHES[(((column + 1) & 255) + layer) & 255];
    slice := 1 << layer;

    top_left := corner_noise(left_hash, row, slice, right, down);
    bottom_left := corner_noise(left_hash, row + 1, slice, right, down - 1);
    top_right := corner_noise(right_hash, row, slice, right - 1, down);
    bottom_right := corner_noise(right_hash, row + 1, slice, right - 1, down - 1);

    across, along := ease(right), ease(down);
    left := top_left + (bottom_left - top_left) * along;
    return left + (top_right + (bottom_right - top_right) * along - left) * across;
}

lattice_cell :: (position: float64) -> cell: s64, fraction: float64 {
    wrapped := position - Math.floor(position / 256) * 256;
    cell := Math.floor(wrapped);
    return cast(s64) cell, wrapped - cell;
}

corner_noise :: (column_hash: s64, row: s64, slice: s64, right: float64, down: float64) -> float64 {
    corner_hash := NOISE_HASHES[(column_hash + row) & 255];
    slope := NOISE_SLOPES[NOISE_SLOPE_OF_HASH[(corner_hash + slice) & 255]];
    return slope[0] * right + slope[1] * down;
}

ease :: (fraction: float64) -> float64 {
    return ((fraction * 6 - 15) * fraction + 10) * fraction * fraction * fraction;
}

NOISE_SLOPES :: [2] float64.[
    .[1, 1], .[-1, 1], .[1, -1], .[-1, -1], .[1, 0], .[-1, 0],
    .[1, 0], .[-1, 0], .[0, 1], .[0, -1], .[0, 1], .[0, -1],
];

NOISE_HASHES :: u8.[
    23, 125, 161, 52, 103, 117, 70, 37, 247, 101, 203, 169, 124, 126, 44, 123,
    152, 238, 145, 45, 171, 114, 253, 10, 192, 136, 4, 157, 249, 30, 35, 72,
    175, 63, 77, 90, 181, 16, 96, 111, 133, 104, 75, 162, 93, 56, 66, 240,
    8, 50, 84, 229, 49, 210, 173, 239, 141, 1, 87, 18, 2, 198, 143, 57,
    225, 160, 58, 217, 168, 206, 245, 204, 199, 6, 73, 60, 20, 230, 211, 233,
    94, 200, 88, 9, 74, 155, 33, 15, 219, 130, 226, 202, 83, 236, 42, 172,
    165, 218, 55, 222, 46, 107, 98, 154, 109, 67, 196, 178, 127, 158, 13, 243,
    65, 79, 166, 248, 25, 224, 115, 80, 68, 51, 184, 128, 232, 208, 151, 122,
    26, 212, 105, 43, 179, 213, 235, 148, 146, 89, 14, 195, 28, 78, 112, 76,
    250, 47, 24, 251, 140, 108, 186, 190, 228, 170, 183, 139, 39, 188, 244, 246,
    132, 48, 119, 144, 180, 138, 134, 193, 82, 182, 120, 121, 86, 220, 209, 3,
    91, 241, 149, 85, 205, 150, 113, 216, 31, 100, 41, 164, 177, 214, 153, 231,
    38, 71, 185, 174, 97, 201, 29, 95, 7, 92, 54, 254, 191, 118, 34, 221,
    131, 11, 163, 99, 234, 81, 227, 147, 156, 176, 17, 142, 69, 12, 110, 62,
    27, 255, 0, 194, 59, 116, 242, 252, 19, 21, 187, 53, 207, 129, 64, 135,
    61, 40, 167, 237, 102, 223, 106, 159, 197, 189, 215, 137, 36, 32, 22, 5,
];

NOISE_SLOPE_OF_HASH :: u8.[
    7, 9, 5, 0, 11, 1, 6, 9, 3, 9, 11, 1, 8, 10, 4, 7,
    8, 6, 1, 5, 3, 10, 9, 10, 0, 8, 4, 1, 5, 2, 7, 8,
    7, 11, 9, 10, 1, 0, 4, 7, 5, 0, 11, 6, 1, 4, 2, 8,
    8, 10, 4, 9, 9, 2, 5, 7, 9, 1, 7, 2, 2, 6, 11, 5,
    5, 4, 6, 9, 0, 1, 1, 0, 7, 6, 9, 8, 4, 10, 3, 1,
    2, 8, 8, 9, 10, 11, 5, 11, 11, 2, 6, 10, 3, 4, 2, 4,
    9, 10, 3, 2, 6, 3, 6, 10, 5, 3, 4, 10, 11, 2, 9, 11,
    1, 11, 10, 4, 9, 4, 11, 0, 4, 11, 4, 0, 0, 0, 7, 6,
    10, 4, 1, 3, 11, 5, 3, 4, 2, 9, 1, 3, 0, 1, 8, 0,
    6, 7, 8, 7, 0, 4, 6, 10, 8, 2, 3, 11, 11, 8, 0, 2,
    4, 8, 3, 0, 0, 10, 6, 1, 2, 2, 4, 5, 6, 0, 1, 3,
    11, 9, 5, 5, 9, 6, 9, 8, 3, 8, 1, 8, 9, 6, 9, 11,
    10, 7, 5, 6, 5, 9, 1, 3, 7, 0, 2, 10, 11, 2, 6, 1,
    3, 11, 7, 7, 2, 1, 7, 3, 0, 8, 1, 1, 5, 0, 6, 10,
    11, 11, 0, 2, 7, 0, 10, 8, 3, 5, 7, 1, 11, 1, 0, 7,
    9, 0, 11, 5, 10, 3, 2, 3, 5, 9, 7, 9, 8, 4, 6, 5,
];
