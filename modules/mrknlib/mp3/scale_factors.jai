#scope_module

MOST_BANDS :: 40;

read_gains :: (bits: *Bits, header: Header, granule: Granule, right: bool, places: *u8, gains: *float32) {
    scales: [MOST_BANDS] u8;
    if is_mpeg_1(header) read_scales_1(bits, granule, places, scales.data);
    else read_scales_2(bits, granule, right && has_intensity(header), places, scales.data);

    if granule.short_bands {
        shift := 3 - granule.scale_shift;
        for 0..granule.short_bands - 1 {
            scales[granule.long_bands + it] += granule.window_gains[it % 3] << shift;
        }
    }
    else if granule.raises_high_bands {
        FIRST_HIGH_BAND :: 11;
        RAISES :: u8.[1, 1, 1, 1, 2, 2, 3, 3, 3, 2];
        for RAISES scales[FIRST_HIGH_BAND + it_index] += it;
    }

    NEUTRAL_GAIN :: 214;
    MOST_GAIN :: 44;
    gain := granule.gain - NEUTRAL_GAIN - ifx has_middle_and_side(header) then 2 else 0;
    common := lower(1 << (MOST_GAIN / 4), MOST_GAIN - gain);
    for 0..granule.long_bands + granule.short_bands - 1 {
        gains[it] = lower(common, (cast(s64) scales[it]) << granule.scale_shift);
    }
}

lower :: (value: float32, quarter_steps: s64) -> float32 {
    ROOTS :: float32.[9.313226e-10, 7.831458e-10, 6.585445e-10, 5.537677e-10];
    MOST_QUARTER_STEPS :: 30 * 4;
    lowered, left := value, quarter_steps;
    while true {
        steps := min(left, MOST_QUARTER_STEPS);
        lowered *= ROOTS[steps & 3] * cast(float32) ((1 << 30) >> (steps >> 2));
        left -= steps;
        if left <= 0 return lowered;
    }
    return lowered;
}

#scope_file

LONG_PARTS :: 0;
MIXED_PARTS :: 1;
SHORT_PARTS :: 2;

kind_of_parts :: (granule: Granule) -> s64 {
    if !granule.short_bands return LONG_PARTS;
    return ifx granule.long_bands then MIXED_PARTS else SHORT_PARTS;
}

read_scales_1 :: (bits: *Bits, granule: Granule, places: *u8, scales: *u8) {
    PARTS :: [4] u8.[.[6, 5, 5, 5], .[8, 9, 6, 12], .[9, 9, 6, 12]];
    LOW_SIZES :: u8.[0, 0, 0, 0, 3, 1, 1, 1, 2, 2, 2, 3, 3, 3, 4, 4];
    HIGH_SIZES :: u8.[0, 1, 2, 3, 0, 1, 2, 3, 1, 2, 3, 1, 2, 3, 2, 3];
    first := 0;
    for count, part: PARTS[kind_of_parts(granule)] {
        size := ifx part < 2 then LOW_SIZES[granule.scale_code] else HIGH_SIZES[granule.scale_code];
        shared := granule.shared_scales & (cast(u8) 8 >> part);
        for first..first + count - 1 {
            if !shared places[it] = xx take(bits, size);
            scales[it] = places[it];
        }
        first += count;
    }
}

read_scales_2 :: (bits: *Bits, granule: Granule, holds_places: bool, places: *u8, scales: *u8) {
    PARTS :: [6][4] u8.[
        .[.[6, 5, 5, 5], .[6, 5, 7, 3], .[11, 10, 0, 0], .[7, 7, 7, 0], .[6, 6, 6, 3], .[8, 8, 5, 0]],
        .[.[6, 9, 9, 9], .[6, 9, 12, 6], .[15, 18, 0, 0], .[6, 15, 12, 0], .[6, 12, 9, 6], .[6, 18, 9, 0]],
        .[.[9, 9, 9, 9], .[9, 9, 12, 6], .[18, 18, 0, 0], .[12, 12, 12, 0], .[12, 9, 9, 6], .[15, 12, 9, 0]],
    ];
    RADICES :: [4] u8.[.[5, 5, 4, 4], .[5, 5, 4, 1], .[4, 3, 1, 1], .[5, 6, 6, 1], .[4, 4, 4, 1], .[4, 3, 1, 1]];
    PLACE_LAYOUTS :: 3;

    code := granule.scale_code;
    layout := 0;
    if holds_places {
        code >>= 1;
        layout = PLACE_LAYOUTS;
    }
    while true {
        choices := 1;
        for RADICES[layout] choices *= it;
        if code < choices break;
        code -= choices;
        layout += 1;
    }
    sizes: [4] s64;
    for < 0..3 {
        sizes[it] = code % RADICES[layout][it];
        code /= RADICES[layout][it];
    }

    first := 0;
    for count, part: PARTS[kind_of_parts(granule)][layout] {
        most := (1 << sizes[part]) - 1;
        for first..first + count - 1 {
            value := take(bits, sizes[part]);
            scales[it] = xx value;
            places[it] = xx ifx sizes[part] && value == most then NO_PLACE else value;
        }
        first += count;
    }
}
