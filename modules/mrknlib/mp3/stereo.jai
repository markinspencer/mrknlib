#scope_module

NO_PLACE :: 255;

combine_channels :: (header: Header, granule: Granule, right_granule: Granule, places: *u8, left: *float32) {
    if has_intensity(header) spread_bands(header, granule, right_granule.scale_code & 1, places, left);
    else if has_middle_and_side(header) separate(left, LINES);
}

#scope_file

separate :: (left: *float32, count: s64) {
    right := left + LINES;
    for 0..count - 1 {
        middle, side := left[it], right[it];
        left[it] = middle + side;
        right[it] = middle - side;
    }
}

spread_bands :: (header: Header, granule: Granule, step_shift: s64, places: *u8, left: *float32) {
    ROOT_2 :: 1.4142135;
    band_count := granule.long_bands + granule.short_bands;
    last := last_right_bands(left + LINES, granule.band_sizes, band_count);
    if granule.long_bands {
        highest := max(max(last[0], last[1]), last[2]);
        for * last it.* = highest;
    }
    fill_last_places(header, granule, last, places);

    scale := ifx has_middle_and_side(header) then cast(float32) ROOT_2 else 1.0;
    lines := left;
    for 0..band_count - 1 {
        size := cast(s64) granule.band_sizes[it];
        if it > last[it % 3] && is_place(header, places[it]) {
            left_gain, right_gain := gains_of_place(header, places[it], step_shift);
            place_lines(lines, size, left_gain * scale, right_gain * scale);
        }
        else if has_middle_and_side(header) separate(lines, size);
        lines += size;
    }
}

last_right_bands :: (right: *float32, band_sizes: *u8, band_count: s64) -> [3] s64 {
    last := s64.[-1, -1, -1];
    lines := right;
    for band: 0..band_count - 1 {
        for 0..band_sizes[band] - 1 if lines[it] != 0.0 {
            last[band % 3] = band;
            break;
        }
        lines += band_sizes[band];
    }
    return last;
}

fill_last_places :: (header: Header, granule: Granule, last: [3] s64, places: *u8) {
    MIDDLE_OF_MPEG_1 :: 3;
    neutral := ifx is_mpeg_1(header) then cast(u8) MIDDLE_OF_MPEG_1 else 0;
    windows := ifx granule.short_bands then 3 else 1;
    for 0..windows - 1 {
        band := granule.long_bands + granule.short_bands - windows + it;
        below := band - windows;
        places[band] = ifx last[it] >= below then neutral else places[below];
    }
}

is_place :: (header: Header, place: u8) -> bool {
    return place < (ifx is_mpeg_1(header) then cast(u8) 7 else 64);
}

gains_of_place :: (header: Header, place: u8, step_shift: s64) -> left: float32, right: float32 {
    PANS :: [2] float32.[
        .[0.0, 1.0], .[0.21132487, 0.7886751], .[0.3660254, 0.6339746], .[0.5, 0.5],
        .[0.6339746, 0.3660254], .[0.7886751, 0.21132487], .[1.0, 0.0]
    ];
    if is_mpeg_1(header) return PANS[place][0], PANS[place][1];
    quieter := lower(1.0, ((place + 1) >> 1) << step_shift);
    if place & 1 return quieter, 1.0;
    return 1.0, quieter;
}

place_lines :: (left: *float32, count: s64, left_gain: float32, right_gain: float32) {
    for 0..count - 1 {
        left[it + LINES] = left[it] * right_gain;
        left[it] = left[it] * left_gain;
    }
}
