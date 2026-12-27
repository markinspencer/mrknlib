#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";

Format_Case :: struct {
    format: PixelFormat;
    reference: u32;
    bytes_per_pixel: s64;
    written: string;
    read: [6] Color;
}

Format_Name :: struct {
    format: PixelFormat;
    reference: u32;
}

Size_Case :: struct {
    width, height: s32;
    format: PixelFormat;
    mipmaps: s32;
    bytes: s64;
}

PALETTE :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 128}, .{0, 0, 255, 0},
    .{51, 102, 204, 51}, .{0, 0, 0, 255}, .{255, 255, 255, 50},
];

GRAY_READ :: Color.[
    .{76, 76, 76, 255}, .{150, 150, 150, 255}, .{29, 29, 29, 255},
    .{98, 98, 98, 255}, .{0, 0, 0, 255}, .{255, 255, 255, 255},
];

GRAY_ALPHA_READ :: Color.[
    .{76, 76, 76, 255}, .{150, 150, 150, 128}, .{29, 29, 29, 0},
    .{98, 98, 98, 51}, .{0, 0, 0, 255}, .{255, 255, 255, 50},
];

OPAQUE_READ :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 255}, .{0, 0, 255, 255},
    .{51, 102, 204, 255}, .{0, 0, 0, 255}, .{255, 255, 255, 255},
];

R5G6B5_READ :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 255}, .{0, 0, 255, 255},
    .{49, 101, 206, 255}, .{0, 0, 0, 255}, .{255, 255, 255, 255},
];

R5G5B5A1_READ :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 255}, .{0, 0, 255, 0},
    .{49, 99, 206, 255}, .{0, 0, 0, 255}, .{255, 255, 255, 0},
];

R4G4B4A4_READ :: Color.[
    .{255, 0, 0, 255}, .{0, 255, 0, 136}, .{0, 0, 255, 0},
    .{51, 102, 204, 51}, .{0, 0, 0, 255}, .{255, 255, 255, 51},
];

UNCOMPRESSED :: Format_Case.[
    .{.UNCOMPRESSED_GRAYSCALE, Raylib.PIXELFORMAT_UNCOMPRESSED_GRAYSCALE, 1, "4c961d6200ff", GRAY_READ},
    .{.UNCOMPRESSED_GRAY_ALPHA, Raylib.PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA, 2, "4cff96801d00623300ffff32", GRAY_ALPHA_READ},
    .{.UNCOMPRESSED_R5G6B5, Raylib.PIXELFORMAT_UNCOMPRESSED_R5G6B5, 2, "00f8e0071f0039330000ffff", R5G6B5_READ},
    .{.UNCOMPRESSED_R8G8B8, Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8, 3, "ff000000ff000000ff3366cc000000ffffff", OPAQUE_READ},
    .{.UNCOMPRESSED_R5G5B5A1, Raylib.PIXELFORMAT_UNCOMPRESSED_R5G5B5A1, 2, "01f8c1073e0033330100feff", R5G5B5A1_READ},
    .{.UNCOMPRESSED_R4G4B4A4, Raylib.PIXELFORMAT_UNCOMPRESSED_R4G4B4A4, 2, "0ff0080ff000c3360f00f3ff", R4G4B4A4_READ},
    .{.UNCOMPRESSED_R8G8B8A8, Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8A8, 4, "ff0000ff00ff00800000ff003366cc33000000ffffffff32", PALETTE},
    .{.UNCOMPRESSED_R32, Raylib.PIXELFORMAT_UNCOMPRESSED_R32, 4, "8716993ea245163fd578e93d9487c53e000000000000803f", GRAY_READ},
    .{.UNCOMPRESSED_R32G32B32, Raylib.PIXELFORMAT_UNCOMPRESSED_R32G32B32, 12,
        "0000803f0000000000000000000000000000803f0000000000000000000000000000803fcdcc4c3ecdcccc3ecdcc4c3f0000000000000000000000000000803f0000803f0000803f",
        OPAQUE_READ},
    .{.UNCOMPRESSED_R32G32B32A32, Raylib.PIXELFORMAT_UNCOMPRESSED_R32G32B32A32, 16,
        "0000803f00000000000000000000803f000000000000803f000000008180003f00000000000000000000803f00000000cdcc4c3ecdcccc3ecdcc4c3fcdcc4c3e0000000000000000000000000000803f0000803f0000803f0000803fc9c8483e",
        PALETTE},
    .{.UNCOMPRESSED_R16, Raylib.PIXELFORMAT_UNCOMPRESSED_R16, 2, "c934b2384c2f2c360000003c", GRAY_READ},
    .{.UNCOMPRESSED_R16G16B16, Raylib.PIXELFORMAT_UNCOMPRESSED_R16G16B16, 6,
        "003c000000000000003c000000000000003c66326636663a000000000000003c003c003c", OPAQUE_READ},
    .{.UNCOMPRESSED_R16G16B16A16, Raylib.PIXELFORMAT_UNCOMPRESSED_R16G16B16A16, 8,
        "003c00000000003c0000003c0000043800000000003c000066326636663a6632000000000000003c003c003c003c4632", PALETTE},
];

COMPRESSED :: Format_Name.[
    .{.COMPRESSED_DXT1_RGB, Raylib.PIXELFORMAT_COMPRESSED_DXT1_RGB},
    .{.COMPRESSED_DXT1_RGBA, Raylib.PIXELFORMAT_COMPRESSED_DXT1_RGBA},
    .{.COMPRESSED_DXT3_RGBA, Raylib.PIXELFORMAT_COMPRESSED_DXT3_RGBA},
    .{.COMPRESSED_DXT5_RGBA, Raylib.PIXELFORMAT_COMPRESSED_DXT5_RGBA},
    .{.COMPRESSED_ETC1_RGB, Raylib.PIXELFORMAT_COMPRESSED_ETC1_RGB},
    .{.COMPRESSED_ETC2_RGB, Raylib.PIXELFORMAT_COMPRESSED_ETC2_RGB},
    .{.COMPRESSED_ETC2_EAC_RGBA, Raylib.PIXELFORMAT_COMPRESSED_ETC2_EAC_RGBA},
    .{.COMPRESSED_PVRT_RGB, Raylib.PIXELFORMAT_COMPRESSED_PVRT_RGB},
    .{.COMPRESSED_PVRT_RGBA, Raylib.PIXELFORMAT_COMPRESSED_PVRT_RGBA},
    .{.COMPRESSED_ASTC_4x4_RGBA, Raylib.PIXELFORMAT_COMPRESSED_ASTC_4x4_RGBA},
    .{.COMPRESSED_ASTC_8x8_RGBA, Raylib.PIXELFORMAT_COMPRESSED_ASTC_8x8_RGBA},
];

SIZES :: Size_Case.[
    .{3, 2, .UNCOMPRESSED_R8G8B8A8, 1, 24},
    .{5, 3, .UNCOMPRESSED_GRAYSCALE, 1, 15}, .{5, 3, .UNCOMPRESSED_GRAY_ALPHA, 1, 30}, .{5, 3, .UNCOMPRESSED_R5G6B5, 1, 30}, .{5, 3, .UNCOMPRESSED_R8G8B8, 1, 45},
    .{5, 3, .UNCOMPRESSED_R5G5B5A1, 1, 30}, .{5, 3, .UNCOMPRESSED_R4G4B4A4, 1, 30}, .{5, 3, .UNCOMPRESSED_R8G8B8A8, 1, 60}, .{5, 3, .UNCOMPRESSED_R32, 1, 60},
    .{5, 3, .UNCOMPRESSED_R32G32B32, 1, 180}, .{5, 3, .UNCOMPRESSED_R32G32B32A32, 1, 240}, .{5, 3, .UNCOMPRESSED_R16, 1, 30}, .{5, 3, .UNCOMPRESSED_R16G16B16, 1, 90},
    .{5, 3, .UNCOMPRESSED_R16G16B16A16, 1, 120},
    .{5, 5, .COMPRESSED_DXT1_RGB, 1, 32}, .{5, 5, .COMPRESSED_DXT1_RGBA, 1, 32}, .{5, 5, .COMPRESSED_DXT3_RGBA, 1, 64}, .{5, 5, .COMPRESSED_DXT5_RGBA, 1, 64},
    .{5, 5, .COMPRESSED_ETC1_RGB, 1, 32}, .{5, 5, .COMPRESSED_ETC2_RGB, 1, 32}, .{5, 5, .COMPRESSED_ETC2_EAC_RGBA, 1, 64}, .{5, 5, .COMPRESSED_ASTC_4x4_RGBA, 1, 64},
    .{5, 3, .COMPRESSED_DXT1_RGB, 1, 16}, .{3, 5, .COMPRESSED_DXT1_RGB, 1, 16}, .{1, 1, .COMPRESSED_DXT1_RGB, 1, 8}, .{1, 1, .COMPRESSED_DXT5_RGBA, 1, 16},
    .{4, 4, .COMPRESSED_ETC1_RGB, 1, 8}, .{1, 1, .COMPRESSED_ETC1_RGB, 1, 8}, .{17, 3, .COMPRESSED_ETC2_EAC_RGBA, 1, 80},
    .{7, 5, .COMPRESSED_ASTC_4x4_RGBA, 1, 64}, .{9, 3, .COMPRESSED_ASTC_4x4_RGBA, 1, 48},
    .{9, 3, .COMPRESSED_ASTC_8x8_RGBA, 1, 32}, .{3, 17, .COMPRESSED_ASTC_8x8_RGBA, 1, 48}, .{8, 8, .COMPRESSED_ASTC_8x8_RGBA, 1, 16}, .{1, 1, .COMPRESSED_ASTC_8x8_RGBA, 1, 16},
    .{4, 4, .COMPRESSED_PVRT_RGB, 1, 32}, .{1, 1, .COMPRESSED_PVRT_RGBA, 1, 32}, .{12, 4, .COMPRESSED_PVRT_RGB, 1, 48}, .{16, 16, .COMPRESSED_PVRT_RGBA, 1, 128},
    .{5, 3, .UNCOMPRESSED_R8G8B8A8, 3, 72}, .{5, 5, .COMPRESSED_DXT1_RGB, 3, 48}, .{9, 3, .COMPRESSED_ASTC_8x8_RGBA, 4, 80}, .{1, 7, .UNCOMPRESSED_GRAYSCALE, 3, 11},
    .{2147483647, 1, .UNCOMPRESSED_GRAYSCALE, 1, 2147483647},
];

compared: s64;
rounded_up: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

expect :: (name: string, actual: Color, expected: Color) {
    require(actual == expected, "% expected %, got %", name, expected, actual);
}

bytes_from_hex :: (text: string) -> [] u8 {
    bytes := NewArray(text.count / 2, u8);
    for * bytes {
        it.* = string_to_int(string.{2, text.data + it_index * 2}, base = 16, T = u8);
    }
    return bytes;
}

hex :: (bytes: [] u8) -> string {
    builder: String_Builder;
    for bytes print_to_builder(*builder, "%", formatInt(it, base = 16, minimum_digits = 2));
    return builder_to_string(*builder,, allocator = temp);
}

expect_bytes :: (name: string, actual: [] u8, expected: [] u8) {
    require(cast(string) actual == cast(string) expected, "% expected %, got %", name, hex(expected), hex(actual));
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

check_formats :: () {
    require(type_info(PixelFormat).values.count == 24, "PixelFormat does not have 24 members");
    for UNCOMPRESSED {
        require(cast(u32) it.format == it.reference, "% has value %", it.format, cast(s32) it.format);
        require(bytes_per_pixel(it.format) == it.bytes_per_pixel, "% has % bytes", it.format, bytes_per_pixel(it.format));
    }
    for COMPRESSED {
        require(cast(u32) it.format == it.reference, "% has value %", it.format, cast(s32) it.format);
        require(bytes_per_pixel(it.format) == 0, "% has a byte count for one pixel", it.format);
    }
    print("Formats\n");
}

check_sizes :: () {
    for SIZES {
        bytes, error := get_pixel_data_size(it.width, it.height, it.format, it.mipmaps);
        require(!error && bytes == it.bytes, "% by % % with % levels needs % bytes, got % %",
            it.width, it.height, it.format, it.mipmaps, it.bytes, bytes, error);
    }

    rejected := Size_Case.[
        .{0, 1, .UNCOMPRESSED_R8G8B8A8, 1, 0}, .{1, 0, .UNCOMPRESSED_R8G8B8A8, 1, 0}, .{-1, 1, .UNCOMPRESSED_R8G8B8A8, 1, 0}, .{1, -2147483648, .UNCOMPRESSED_R8G8B8A8, 1, 0}, .{-4, -4, .UNCOMPRESSED_R8G8B8A8, 1, 0},
        .{5, 3, .UNCOMPRESSED_R8G8B8A8, 0, 0}, .{5, 3, .UNCOMPRESSED_R8G8B8A8, -1, 0}, .{5, 3, .UNCOMPRESSED_R8G8B8A8, 4, 0}, .{1, 1, .UNCOMPRESSED_R8G8B8A8, 2, 0},
        .{4, 4, cast(PixelFormat) 0, 1, 0}, .{4, 4, cast(PixelFormat) 25, 1, 0}, .{4, 4, cast(PixelFormat) -1, 1, 0},
        .{2147483647, 2147483647, .UNCOMPRESSED_R32G32B32A32, 1, 0}, .{2147483647, 2147483647, .UNCOMPRESSED_GRAYSCALE, 31, 0}, .{2147483647, 2147483647, .COMPRESSED_DXT5_RGBA, 1, 0},
        .{65536, 65536, .UNCOMPRESSED_GRAYSCALE, 1, 0}, .{65536, 32768, .UNCOMPRESSED_GRAYSCALE, 1, 0}, .{2147483647, 1, .UNCOMPRESSED_GRAYSCALE, 2, 0},
    ];
    for rejected {
        bytes, error := get_pixel_data_size(it.width, it.height, it.format, it.mipmaps);
        require(bytes == 0 && error.count > 0, "% by % % with % levels gave % bytes", it.width, it.height, cast(s32) it.format, it.mipmaps, bytes);
    }

    require(full_mip_levels(1, 1) == 1 && full_mip_levels(5, 3) == 3 && full_mip_levels(4, 4) == 3, "full_mip_levels is wrong");
    require(full_mip_levels(1, 7) == 3 && full_mip_levels(2147483647, 1) == 31, "full_mip_levels ignores an edge");
    require(full_mip_levels(0, 0) == 0 && full_mip_levels(-5, -5) == 0, "full_mip_levels accepts an empty size");
    width, height := next_mip_size(5, 1);
    require(width == 2 && height == 1, "after 5 by 1 comes % by %", width, height);

    for UNCOMPRESSED for side: s32.[1, 3, 8, 17] {
        reference := Raylib.GetPixelDataSize(side, 7, xx it.reference);
        require(get_pixel_data_size(side, 7, it.format) == reference, "% by 7 % differs from raylib", side, it.format);
    }
    for COMPRESSED {
        reference := Raylib.GetPixelDataSize(16, 24, xx it.reference);
        require(get_pixel_data_size(16, 24, it.format) == reference, "16 by 24 % differs from raylib", it.format);
    }
    print("Sizes\n");
}

check_known_bytes :: () {
    for test: UNCOMPRESSED {
        expected := bytes_from_hex(test.written);
        buffer: [128] u8;
        guard: u8 = 0xa5;
        for * buffer it.* = guard;

        target := array_view(buffer, 7, expected.count);
        ok, error := write_pixels(target, test.format, PALETTE);
        require(ok && !error, "% write failed: %", test.format, error);
        expect_bytes(tprint("% written", test.format), target, expected);
        for buffer {
            inside := it_index >= 7 && it_index < 7 + expected.count;
            require(inside || it == guard, "% wrote outside its bytes at %", test.format, it_index);
        }

        colors: [6] Color;
        ok, error = read_pixels(expected, test.format, colors);
        require(ok && !error, "% read failed: %", test.format, error);
        for colors {
            expect(tprint("% pixel %", test.format, it_index), it, test.read[it_index]);
            pixel := array_view(expected, it_index * test.bytes_per_pixel);
            single, single_error := get_pixel_color(pixel, test.format);
            require(!single_error, "% single read failed: %", test.format, single_error);
            expect(tprint("% single pixel %", test.format, it_index), single, test.read[it_index]);
        }

        for PALETTE {
            pixel: [16] u8;
            ok, error = set_pixel_color(pixel, it, test.format);
            require(ok && !error, "% single write failed: %", test.format, error);
            single := array_view(pixel, 0, test.bytes_per_pixel);
            expect_bytes(tprint("% single write %", test.format, it_index), single,
                array_view(expected, it_index * test.bytes_per_pixel, test.bytes_per_pixel));
        }
    }
    print("Known bytes in % formats\n", UNCOMPRESSED.count);
}

expect_exact_gray :: (value: float32) {
    single: [1] float32;
    write_pixels(.{4, cast(*u8) *single}, .UNCOMPRESSED_R32, Vector4.[.{value, value, value, 1}]);
    require(single[0] == value, "three channels of % gave gray %", value, single[0]);
}

check_float_pixels :: () {
    wild := Vector4.[.{1.5, -0.5, FLOAT32_NAN, 0.5}, .{FLOAT32_INFINITY, -FLOAT32_INFINITY, 0, FLOAT32_NAN}];
    clamped := Color.[.{255, 0, 0, 128}, .{255, 0, 0, 0}];
    colors: [2] Color;
    read_pixels(.{size_of(type_of(wild)), cast(*u8) *wild}, .UNCOMPRESSED_R32G32B32A32, colors);
    for colors expect("float outside 0 to 1", it, clamped[it_index]);

    narrow: [4] u8;
    write_pixels(narrow, .UNCOMPRESSED_R4G4B4A4, wild);
    expect_bytes("4-bit clamp", narrow, u8.[0x08, 0xf0, 0x00, 0xf0]);
    write_pixels(narrow, .UNCOMPRESSED_R5G5B5A1, wild);
    expect_bytes("1-bit alpha clamp", narrow, u8.[0x01, 0xf8, 0x00, 0xf8]);
    write_pixels(narrow, .UNCOMPRESSED_R5G6B5, wild);
    expect_bytes("6-bit clamp", narrow, u8.[0x00, 0xf8, 0x00, 0xf8]);
    write_pixels(array_view(narrow, 0, 2), .UNCOMPRESSED_GRAYSCALE, wild);
    expect_bytes("NaN gray", array_view(narrow, 0, 1), u8.[0]);

    halves := bytes_from_hex("004000bc0100ff7b007c00fc00000080");
    values: [2] Vector4;
    read_pixels(halves, .UNCOMPRESSED_R16G16B16A16, values);
    require(values[0] == .{2, -1, 1.0 / 16777216.0, 65504}, "half floats read as %", values[0]);
    require(values[1].x == FLOAT32_INFINITY && values[1].y == -FLOAT32_INFINITY, "half infinities read as %", values[1]);
    written: [16] u8;
    write_pixels(written, .UNCOMPRESSED_R16G16B16A16, values);
    expect_bytes("half floats written back", written, halves);

    edges := Vector4.[.{65519, 65520, 1 + 1.0 / 2048.0, 1 + 3.0 / 2048.0}, .{-2, 1.0e-9, 1.0e30, FLOAT32_NAN}];
    write_pixels(written, .UNCOMPRESSED_R16G16B16A16, edges);
    expect_bytes("rounded half floats", array_view(written, 0, 14), bytes_from_hex("ff7b007c003c023c00c00000007c"));
    read_pixels(written, .UNCOMPRESSED_R16G16B16A16, values);
    require(isnan(values[1].w), "a NaN half read as %", values[1].w);

    for float32.[-7, 3.4e38, FLOAT32_INFINITY] expect_exact_gray(it);
    for 0..1000 expect_exact_gray(it / 1000.0);
    print("Float pixels\n");
}

operator == :: (a: Vector4, b: Vector4) -> bool {
    return a.x == b.x && a.y == b.y && a.z == b.z && a.w == b.w;
}

check_rejected_spans :: () {
    colors: [2] Color;
    values: [2] Vector4;
    for UNCOMPRESSED {
        short: [31] u8;
        bytes := array_view(short, 0, it.bytes_per_pixel * 2 - 1);
        require(!read_pixels(bytes, it.format, colors), "% read past its bytes", it.format);
        require(!read_pixels(bytes, it.format, values), "% read values past its bytes", it.format);
        require(!write_pixels(bytes, it.format, PALETTE), "% wrote past its bytes", it.format);
        for bytes require(it == 0, "a rejected write changed a byte");
        color, error := get_pixel_color(array_view(short, 0, it.bytes_per_pixel - 1), it.format);
        require(error.count > 0 && color == BLANK, "% read a pixel from too few bytes", it.format);
        require(read_pixels(.[], it.format, cast([] Color) .[]), "% failed on no pixels", it.format);
    }
    for PixelFormat.[.COMPRESSED_DXT1_RGB, .COMPRESSED_ASTC_8x8_RGBA, cast(PixelFormat) 0, cast(PixelFormat) 25, cast(PixelFormat) -1] {
        block: [16] u8;
        color, read_error := get_pixel_color(block, it);
        require(read_error.count > 0 && color == BLANK, "format % gave a color", cast(s32) it);
        written, error := set_pixel_color(block, RED, it);
        require(!written && error.count > 0, "format % was written", cast(s32) it);
        for block require(it == 0, "a rejected write changed a byte");
    }
    print("Rejected spans\n");
}

check_lossless_formats :: () {
    words := NewArray(65536, u16);
    for * words it.* = cast(u16) it_index;
    bytes: [] u8 = .{words.count * 2, cast(*u8) words.data};
    again := NewArray(bytes.count, u8);
    colors := NewArray(65536, Color);
    values := NewArray(65536, Vector4);

    for PixelFormat.[.UNCOMPRESSED_R5G6B5, .UNCOMPRESSED_R5G5B5A1, .UNCOMPRESSED_R4G4B4A4, .UNCOMPRESSED_GRAY_ALPHA] {
        read_pixels(bytes, it, colors);
        write_pixels(again, it, colors);
        require(cast(string) bytes == cast(string) again, "% changed after a trip through Color", it);
        read_pixels(bytes, it, values);
        write_pixels(again, it, values);
        require(cast(string) bytes == cast(string) again, "% changed after a trip through Vector4", it);
    }

    read_pixels(bytes, .UNCOMPRESSED_R16, values);
    write_pixels(again, .UNCOMPRESSED_R16, values);
    halves: [] u16 = .{65536, cast(*u16) again.data};
    for halves {
        was_nan := (it_index & 0x7fff) > 0x7c00;
        is_nan := (it & 0x7fff) > 0x7c00;
        require(was_nan == is_nan && (was_nan || it == words[it_index]), "half % became %", it_index, it);
    }
    print("Lossless formats\n");
}

expect_same_or_one_more :: (name: string, ours: [] u8, theirs: [] u8, largest: s64 = 1) {
    for ours {
        difference := cast(s64) it - theirs[it_index];
        require(difference >= 0 && difference <= largest, "% gave %, raylib gave %", name, hex(ours), hex(theirs));
        compared += 1;
        rounded_up += ifx difference > 0 then 1 else 0;
    }
}

check_raylib_pixels :: () {
    source := noise(16 * 1024);
    for test: UNCOMPRESSED {
        halves := test.format == .UNCOMPRESSED_R16 || test.format == .UNCOMPRESSED_R16G16B16 || test.format == .UNCOMPRESSED_R16G16B16A16;
        floats := test.format == .UNCOMPRESSED_R32 || test.format == .UNCOMPRESSED_R32G32B32 || test.format == .UNCOMPRESSED_R32G32B32A32;
        for 0..1023 {
            pixel := array_view(source, it * 16, 16);
            values := cast(*float32) pixel.data;
            words := cast(*u16) pixel.data;
            for channel: 0..3 {
                if floats values[channel] = pixel[channel * 4 + 1] / 255.0;
                if halves words[channel] &= 0x3bff;
            }
            color := get_pixel_color(pixel, test.format);
            reference := Raylib.GetPixelColor(pixel.data, xx test.reference);
            expect_same_or_one_more(tprint("% read", test.format), .{4, *color.r}, .{4, *reference.r});
        }
    }
    print("raylib GetPixelColor: % channels, % rounded up\n", compared, rounded_up);
    compared = 0;
    rounded_up = 0;

    colors := noise(4 * 4096);
    for test: UNCOMPRESSED {
        if test.reference > Raylib.PIXELFORMAT_UNCOMPRESSED_R8G8B8A8 continue;
        for 0..4095 {
            color := (cast(*Color) colors.data)[it];
            ours, theirs: [4] u8;
            set_pixel_color(ours, color, test.format);
            Raylib.SetPixelColor(theirs.data, .{color.r, color.g, color.b, color.a}, xx test.reference);
            luminance := test.format == .UNCOMPRESSED_GRAYSCALE || test.format == .UNCOMPRESSED_GRAY_ALPHA;
            expect_same_or_one_more(tprint("% write", test.format), ours, theirs, ifx luminance then 1 else 0);
        }
    }
    print("raylib SetPixelColor: % bytes, % rounded up\n", compared, rounded_up);
}

main :: () {
    check_formats();
    check_sizes();
    check_known_bytes();
    check_float_pixels();
    check_rejected_spans();
    check_lossless_formats();
    check_raylib_pixels();
    print("PASS pixels\n");
}
