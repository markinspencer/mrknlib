#scope_module

unpack_etc_block :: (block: *u8, format: PixelFormat) -> [16] Color {
    if format != .COMPRESSED_ETC2_EAC_RGBA return unpack_colors(big_endian(block));
    colors := unpack_colors(big_endian(block + 8));
    alpha := big_endian(block);
    base, factor := bits(alpha, 56, 8), bits(alpha, 52, 4);
    offsets := ALPHA_OFFSETS[bits(alpha, 48, 4)];
    for 0..15 {
        offset := offsets[bits(alpha, 45 - 3 * it, 3)];
        colors[row_first(it)].a = to_byte(base + offset * factor);
    }
    return colors;
}

#scope_file

#import "Basic";
#import "Math";
renderer_types :: #import "mrknlib/renderer_types";
PixelFormat :: renderer_types.PixelFormat;

Channels :: [3] s64;

BRIGHTNESS_OFFSETS :: [2] s64.[
    .[2, 8], .[5, 17], .[9, 29], .[13, 42], .[18, 60], .[24, 80], .[33, 106], .[47, 183]
];

PAINT_DISTANCES :: s64.[3, 6, 11, 16, 23, 32, 41, 64];

ALPHA_OFFSETS :: [8] s64.[
    .[-3, -6, -9, -15, 2, 5, 8, 14],
    .[-3, -7, -10, -13, 2, 6, 9, 12],
    .[-2, -5, -8, -13, 1, 4, 7, 12],
    .[-2, -4, -6, -13, 1, 3, 5, 12],
    .[-3, -6, -8, -12, 2, 5, 7, 11],
    .[-3, -7, -9, -11, 2, 6, 8, 10],
    .[-4, -7, -8, -11, 3, 6, 7, 10],
    .[-3, -5, -8, -11, 2, 4, 7, 10],
    .[-2, -6, -8, -10, 1, 5, 7, 9],
    .[-2, -5, -8, -10, 1, 4, 7, 9],
    .[-2, -4, -8, -10, 1, 3, 7, 9],
    .[-2, -5, -7, -10, 1, 4, 6, 9],
    .[-3, -4, -7, -10, 2, 3, 6, 9],
    .[-1, -2, -3, -10, 0, 1, 2, 9],
    .[-4, -6, -8, -9, 3, 5, 7, 8],
    .[-3, -5, -7, -9, 2, 4, 6, 8]
];

unpack_colors :: (block: u64) -> [16] Color {
    has_differences := bits(block, 33, 1) == 1;
    if !has_differences {
        first := s64.[bits(block, 60, 4) * 17, bits(block, 52, 4) * 17, bits(block, 44, 4) * 17];
        second := s64.[bits(block, 56, 4) * 17, bits(block, 48, 4) * 17, bits(block, 40, 4) * 17];
        return unpack_halves(block, first, second);
    }
    first, second: Channels;
    for 0..2 {
        base := bits(block, 59 - 8 * it, 5);
        changed := base + signed_three_bits(bits(block, 56 - 8 * it, 3));
        if changed < 0 || changed > 31 {
            if it == {
                case 0; return paint(block, single_color_paints(block));
                case 1; return paint(block, paired_color_paints(block));
                case 2; return unpack_gradient(block);
            }
        }
        first[it], second[it] = widened(base, 5), widened(changed, 5);
    }
    return unpack_halves(block, first, second);
}

unpack_halves :: (block: u64, first: Channels, second: Channels) -> [16] Color {
    is_split_into_rows := bits(block, 32, 1) == 1;
    colors: [16] Color = ---;
    for 0..15 {
        x, y := it / EDGE, it % EDGE;
        is_first := ifx is_split_into_rows then y < 2 else x < 2;
        offsets := BRIGHTNESS_OFFSETS[bits(block, ifx is_first then 37 else 34, 3)];
        offset := offsets[bits(block, it, 1)];
        if bits(block, 16 + it, 1) offset = -offset;
        colors[row_first(it)] = brightened(ifx is_first then first else second, offset);
    }
    return colors;
}

paint :: (block: u64, paints: [4] Color) -> [16] Color {
    colors: [16] Color = ---;
    for 0..15 colors[row_first(it)] = paints[2 * bits(block, 16 + it, 1) + bits(block, it, 1)];
    return colors;
}

single_color_paints :: (block: u64) -> [4] Color {
    first := s64.[(bits(block, 59, 2) * 4 + bits(block, 56, 2)) * 17, bits(block, 52, 4) * 17, bits(block, 48, 4) * 17];
    second := s64.[bits(block, 44, 4) * 17, bits(block, 40, 4) * 17, bits(block, 36, 4) * 17];
    distance := PAINT_DISTANCES[bits(block, 34, 2) * 2 + bits(block, 32, 1)];
    return .[brightened(first, 0), brightened(second, distance), brightened(second, 0), brightened(second, -distance)];
}

paired_color_paints :: (block: u64) -> [4] Color {
    first := s64.[
        bits(block, 59, 4) * 17,
        (bits(block, 56, 3) * 2 + bits(block, 52, 1)) * 17,
        (bits(block, 51, 1) * 8 + bits(block, 47, 3)) * 17
    ];
    second := s64.[bits(block, 43, 4) * 17, bits(block, 39, 4) * 17, bits(block, 35, 4) * 17];
    is_first_larger := ifx number_of(first) >= number_of(second) then 1 else 0;
    distance := PAINT_DISTANCES[bits(block, 34, 1) * 4 + bits(block, 32, 1) * 2 + is_first_larger];
    return .[brightened(first, distance), brightened(first, -distance), brightened(second, distance), brightened(second, -distance)];
}

unpack_gradient :: (block: u64) -> [16] Color {
    origin := s64.[
        widened(bits(block, 57, 6), 6),
        widened(bits(block, 56, 1) * 64 + bits(block, 49, 6), 7),
        widened(bits(block, 48, 1) * 32 + bits(block, 43, 2) * 8 + bits(block, 39, 3), 6)
    ];
    right := s64.[
        widened(bits(block, 34, 5) * 2 + bits(block, 32, 1), 6), widened(bits(block, 25, 7), 7), widened(bits(block, 19, 6), 6)
    ];
    below := s64.[widened(bits(block, 13, 6), 6), widened(bits(block, 6, 7), 7), widened(bits(block, 0, 6), 6)];
    colors: [16] Color = ---;
    for * colors {
        x, y := it_index % EDGE, it_index / EDGE;
        channels: Channels = ---;
        for * channel, c: channels {
            channel.* = (x * (right[c] - origin[c]) + y * (below[c] - origin[c]) + 4 * origin[c] + 2) >> 2;
        }
        it.* = brightened(channels, 0);
    }
    return colors;
}

brightened :: (channels: Channels, offset: s64) -> Color {
    return .{to_byte(channels[0] + offset), to_byte(channels[1] + offset), to_byte(channels[2] + offset), 255};
}

number_of :: (channels: Channels) -> s64 {
    return (channels[0] << 16) | (channels[1] << 8) | channels[2];
}

widened :: (value: s64, count: s64) -> s64 {
    return (value << (8 - count)) | (value >> (2 * count - 8));
}

signed_three_bits :: (value: s64) -> s64 {
    return ifx value >= 4 then value - 8 else value;
}

bits :: (block: u64, lowest: s64, count: s64) -> s64 {
    return cast(s64) ((block >> cast(u64) lowest) & ((cast(u64) 1 << cast(u64) count) - 1));
}

big_endian :: (bytes: *u8) -> u64 {
    value: u64;
    for 0..7 value = (value << 8) | bytes[it];
    return value;
}

row_first :: (column_first: s64) -> s64 {
    return (column_first % EDGE) * EDGE + column_first / EDGE;
}
