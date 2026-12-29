#scope_module

Side_Sizes :: struct {
    end: s64;
    main_begin: s64;
    main_bits: s64;
}

Granule :: struct {
    bits: s64;
    pairs: s64;
    gain: s64;
    scale_code: s64;
    scale_shift: s64;
    block_type: Block_Type;
    mixed: bool;
    raises_high_bands: bool;
    second_quad_tree: bool;
    trees: [3] u8;
    region_bands: [3] u8;
    window_gains: [3] u8;
    shared_scales: u8;
    band_sizes: *u8;
    long_bands: s64;
    short_bands: s64;
}

Block_Type :: enum u8 {
    LONG;
    START;
    SHORT;
    STOP;
}

measure_side_info :: (frame: [] u8, header: Header) -> Side_Sizes, valid: bool {
    MOST_PAIRS :: 288;
    WINDOW_WITHOUT_TYPE :: 0b100;
    sizes := Side_Sizes.{end = head_size_of(header) + size_of_side_info(header)};
    if frame.count < sizes.end return sizes, false;
    bits := bits_of_side_info(frame, header);
    sizes.main_begin = read_main_begin(*bits, header);
    take_shared_scales(*bits, header);

    size := ifx is_mpeg_1(header) then 59 else 63;
    window_position := ifx is_mpeg_1(header) then 33 else 38;
    first := bits.position;
    for 0..granules_of(header) * channels_of(header) - 1 {
        bits.position = first + it * size;
        bits_and_pairs := take(*bits, 21);
        if bits_and_pairs & 511 > MOST_PAIRS return sizes, false;
        sizes.main_bits += bits_and_pairs >> 9;
        bits.position = first + it * size + window_position;
        if take(*bits, 3) == WINDOW_WITHOUT_TYPE return sizes, false;
    }
    return sizes, sizes.main_bits <= (sizes.main_begin + frame.count - sizes.end) * 8;
}

read_granules :: (frame: [] u8, header: Header) -> [4] Granule {
    granules: [4] Granule = ---;
    bits := bits_of_side_info(frame, header);
    read_main_begin(*bits, header);
    shared_scales := take_shared_scales(*bits, header);
    channels := channels_of(header);
    for 0..granules_of(header) * channels - 1 {
        granule := *granules[it];
        read_granule(*bits, header, granule);
        granule.shared_scales = 0;
        if it >= channels && granule.block_type != .SHORT && granules[it - channels].block_type != .SHORT {
            granule.shared_scales = xx ((shared_scales >> (4 * (2 * channels - 1 - it))) & 15);
        }
    }
    return granules;
}

granules_of :: inline (header: Header) -> s64 {
    return ifx is_mpeg_1(header) then 2 else 1;
}

#scope_file

LONG_BANDS :: [23] u8.[
    .[6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54, 0],
    .[12, 12, 12, 12, 12, 12, 16, 20, 24, 28, 32, 40, 48, 56, 64, 76, 90, 2, 2, 2, 2, 2, 0],
    .[6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54, 0],
    .[6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 18, 22, 26, 32, 38, 46, 54, 62, 70, 76, 36, 0],
    .[6, 6, 6, 6, 6, 6, 8, 10, 12, 14, 16, 20, 24, 28, 32, 38, 46, 52, 60, 68, 58, 54, 0],
    .[4, 4, 4, 4, 4, 4, 6, 6, 8, 8, 10, 12, 16, 20, 24, 28, 34, 42, 50, 54, 76, 158, 0],
    .[4, 4, 4, 4, 4, 4, 6, 6, 6, 8, 10, 12, 16, 18, 22, 28, 34, 40, 46, 54, 54, 192, 0],
    .[4, 4, 4, 4, 4, 4, 6, 6, 8, 10, 12, 16, 20, 24, 30, 38, 46, 56, 68, 84, 102, 26, 0],
];

SHORT_BANDS :: [13] u8.[
    .[4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 30, 40, 18],
    .[8, 8, 8, 12, 16, 20, 24, 28, 36, 2, 2, 2, 26],
    .[4, 4, 4, 6, 6, 8, 10, 14, 18, 26, 32, 42, 18],
    .[4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 32, 44, 12],
    .[4, 4, 4, 6, 8, 10, 12, 14, 18, 24, 30, 40, 18],
    .[4, 4, 4, 4, 6, 8, 10, 12, 14, 18, 22, 30, 56],
    .[4, 4, 4, 4, 6, 6, 10, 12, 14, 16, 20, 26, 66],
    .[4, 4, 4, 4, 6, 8, 12, 16, 20, 26, 34, 42, 12],
];

MPEG_1_LONG_BANDS_IN_MIXED :: 8;
MPEG_2_LONG_BANDS_IN_MIXED :: 6;
FIRST_SHORT_BAND_IN_MIXED :: 3;
FIRST_MPEG_1_RATE :: 5;
WINDOWS :: 3;

SEPARATE_BANDS :: #run list_short_bands(0);
MIXED_BANDS :: #run list_short_bands(FIRST_SHORT_BAND_IN_MIXED);

list_short_bands :: (first_short_band: s64) -> [8][40] u8 {
    lists: [8][40] u8;
    for rate: 0..lists.count - 1 {
        end := 0;
        if first_short_band {
            end = ifx rate < FIRST_MPEG_1_RATE then MPEG_2_LONG_BANDS_IN_MIXED else MPEG_1_LONG_BANDS_IN_MIXED;
            for 0..end - 1 lists[rate][it] = LONG_BANDS[rate][it];
        }
        for band: first_short_band..SHORT_BANDS[rate].count - 1 for 0..WINDOWS - 1 {
            lists[rate][end] = SHORT_BANDS[rate][band];
            end += 1;
        }
    }
    return lists;
}

bits_of_side_info :: (frame: [] u8, header: Header) -> Bits {
    return .{frame.data + head_size_of(header), 0, size_of_side_info(header) * 8};
}

read_main_begin :: (bits: *Bits, header: Header) -> s64 {
    channels := channels_of(header);
    if !is_mpeg_1(header) return take(bits, 8 + channels) >> channels;
    main_begin := take(bits, 9);
    bits.position += ifx channels == 1 then 5 else 3;
    return main_begin;
}

take_shared_scales :: (bits: *Bits, header: Header) -> s64 {
    return ifx is_mpeg_1(header) then take(bits, 4 * channels_of(header)) else 0;
}

size_of_side_info :: (header: Header) -> s64 {
    mono := channels_of(header) == 1;
    if is_mpeg_1(header) return ifx mono then 17 else 32;
    return ifx mono then 9 else 17;
}

read_granule :: (bits: *Bits, header: Header, granule: *Granule) {
    granule.bits = take(bits, 12);
    granule.pairs = take(bits, 9);
    granule.gain = take(bits, 8);
    granule.scale_code = take(bits, ifx is_mpeg_1(header) then 4 else 9);
    if take(bits, 1) {
        granule.block_type = cast(Block_Type) take(bits, 2);
        granule.mixed = take(bits, 1) != 0;
        granule.trees[0] = xx take(bits, 5);
        granule.trees[1] = xx take(bits, 5);
        granule.region_bands[0] = ifx granule.block_type == .SHORT && !granule.mixed then 9 else 8;
        granule.region_bands[1] = 255;
        for * granule.window_gains it.* = xx take(bits, 3);
    }
    else {
        granule.block_type = .LONG;
        granule.mixed = false;
        for * granule.trees it.* = xx take(bits, 5);
        granule.region_bands[0] = xx (take(bits, 4) + 1);
        granule.region_bands[1] = xx (take(bits, 3) + 1);
        granule.region_bands[2] = 255;
    }
    list_bands(granule, header);
    HIGH_BANDS_CODE :: 500;
    granule.raises_high_bands = granule.scale_code >= HIGH_BANDS_CODE;
    if is_mpeg_1(header) granule.raises_high_bands = take(bits, 1) != 0;
    granule.scale_shift = take(bits, 1) + 1;
    granule.second_quad_tree = take(bits, 1) != 0;
}

list_bands :: (granule: *Granule, header: Header) {
    rate := band_list_of(header);
    granule.short_bands = 0;
    if granule.block_type != .SHORT {
        granule.band_sizes = LONG_BANDS[rate].data;
        granule.long_bands = 22;
        return;
    }
    if !granule.mixed {
        granule.band_sizes = SEPARATE_BANDS[rate].data;
        granule.long_bands = 0;
        granule.short_bands = 39;
        return;
    }
    granule.band_sizes = MIXED_BANDS[rate].data;
    granule.long_bands = ifx is_mpeg_1(header) then MPEG_1_LONG_BANDS_IN_MIXED else MPEG_2_LONG_BANDS_IN_MIXED;
    granule.short_bands = 30;
}

band_list_of :: (header: Header) -> s64 {
    index := rate_index_of(header);
    if is_mpeg_1(header) return 5 + index;
    if is_mpeg_2_5(header) return max(index - 1, 0);
    return 2 + index;
}
