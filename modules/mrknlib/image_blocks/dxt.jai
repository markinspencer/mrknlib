#scope_module

unpack_dxt_block :: (block: *u8, format: PixelFormat) -> [16] Color {
    if format == .COMPRESSED_DXT1_RGB || format == .COMPRESSED_DXT1_RGBA {
        colors := unpack_colors(block, can_have_three = true);
        if format == .COMPRESSED_DXT1_RGB for * colors it.a = 255;
        return colors;
    }

    colors := unpack_colors(block + 8, can_have_three = false);
    if format == .COMPRESSED_DXT3_RGBA {
        steps := (cast(*u64) block).*;
        for * colors it.a = cast(u8) (((steps >> (4 * it_index)) & 15) * 17);
        return colors;
    }
    alphas := alpha_palette(block[0], block[1]);
    indices := (cast(*u64) block).* >> 16;
    for * colors it.a = alphas[(indices >> (3 * it_index)) & 7];
    return colors;
}

#scope_file

#import "Basic";
renderer_types :: #import "mrknlib/renderer_types";
PixelFormat :: renderer_types.PixelFormat;

unpack_colors :: (block: *u8, can_have_three: bool) -> [16] Color {
    ends := cast(*u16) block;
    palette := color_palette(ends[0], ends[1], has_three = can_have_three && ends[0] <= ends[1]);
    indices := (cast(*u32) (block + 4)).*;
    colors: [16] Color = ---;
    for * colors it.* = palette[(indices >> (2 * it_index)) & 3];
    return colors;
}

color_palette :: (first: u16, second: u16, has_three: bool) -> [4] Color {
    palette: [4] Color;
    palette[0] = mixed_color(first, second, 1, 0);
    palette[1] = mixed_color(first, second, 0, 1);
    if has_three {
        palette[2] = mixed_color(first, second, 1, 1);
        palette[3] = .{0, 0, 0, 0};
    } else {
        palette[2] = mixed_color(first, second, 2, 1);
        palette[3] = mixed_color(first, second, 1, 2);
    }
    return palette;
}

mixed_color :: (first: u16, second: u16, first_share: s64, second_share: s64) -> Color {
    channel :: (shift: u16, highest: s64) -> u8 #expand {
        return mixed((first >> shift) & cast(u16) highest, (second >> shift) & cast(u16) highest, first_share, second_share, highest);
    }
    return .{channel(11, 31), channel(5, 63), channel(0, 31), 255};
}

alpha_palette :: (first: u8, second: u8) -> [8] u8 {
    alphas: [8] u8;
    alphas[0], alphas[1] = first, second;
    steps := ifx first > second then 7 else 5;
    for 1..steps-1 alphas[it + 1] = mixed(first, second, steps - it, it, 255);
    if first <= second alphas[6], alphas[7] = 0, 255;
    return alphas;
}

mixed :: (first: s64, second: s64, first_share: s64, second_share: s64, highest: s64) -> u8 {
    whole := highest * (first_share + second_share);
    return cast(u8) (((first * first_share + second * second_share) * 255 * 2 + whole) / (2 * whole));
}
