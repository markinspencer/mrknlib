#scope_module

LINES :: 576;
MOST_OVERREAD :: 1720;

read_spectrum :: (bits: *Bits, granule: Granule, gains: *float32, end: s64, spectrum: *float32) -> filled_lines: s64 {
    walk := Walk.{granule.band_sizes, gains, spectrum, 0, 0.0};
    position := read_pairs(bits.bytes, bits.position, granule, *walk);
    read_quads(bits.bytes, position, end, granule.second_quad_tree, *walk);
    bits.position = end;
    return walk.lines - spectrum;
}

#scope_file

Walk :: struct {
    band: *u8;
    gains: *float32;
    lines: *float32;
    pairs_left: s64;
    gain: float32;
}

enter_band :: inline (walk: *Walk) {
    walk.pairs_left = walk.band.* >> 1;
    walk.gain = walk.gains.*;
    walk.band += 1;
    walk.gains += 1;
}

read_pairs :: (bytes: *u8, first: s64, granule: Granule, walk: *Walk) -> s64 {
    position := first;
    pairs := granule.pairs;
    region := 0;
    while pairs > 0 {
        tree := granule.trees[region];
        bands := granule.region_bands[region];
        region += 1;
        while pairs > 0 && bands > 0 {
            enter_band(walk);
            count := min(pairs, walk.pairs_left);
            position = read_band(bytes, position, tree, walk.gain, walk.lines, count);
            walk.lines += count * 2;
            walk.pairs_left -= count;
            pairs -= count;
            bands -= 1;
        }
    }
    return position;
}

read_band :: (bytes: *u8, first: s64, tree_index: s64, gain: float32, lines: *float32, count: s64) -> s64 {
    ROOT_BITS :: 5;
    tree := TREES.data + TREE_STARTS[tree_index];
    extra_bits := cast(s64) EXTRA_BITS[tree_index];
    position := first;
    line := lines;
    for 1..count {
        window := peek(bytes, position);
        size := ROOT_BITS;
        leaf := cast(s64) tree[window >> (64 - ROOT_BITS)];
        while leaf < 0 {
            window <<= cast(u64) size;
            position += size;
            size = leaf & 7;
            leaf = tree[cast(s64) (window >> cast(u64) (64 - size)) - (leaf >> 3)];
        }
        position += leaf >> 11;
        window <<= cast(u64) ((leaf >> 8) & 7);
        values := s64.[leaf & 15, (leaf >> 4) & 15];
        if extra_bits && (values[0] == ESCAPE || values[1] == ESCAPE) {
            position += read_long_pair(window, values, extra_bits, gain, line);
        }
        else {
            line[0] = signed_power(values[0], window) * gain;
            if values[0] window <<= 1;
            line[1] = signed_power(values[1], window) * gain;
        }
        line += 2;
    }
    return position;
}

ESCAPE :: 15;

signed_power :: inline (value: s64, window: u64) -> float32 {
    return (POWERS_OF_4_3.data + FIRST_POWER)[value - 16 * cast(s64) (window >> 63)];
}

read_long_pair :: (first_window: u64, values: [2] s64, extra_bits: s64, gain: float32, line: *float32) -> bits: s64 {
    window := first_window;
    bits := 0;
    for values {
        value := it;
        if value == ESCAPE {
            value += cast(s64) (window >> cast(u64) (64 - extra_bits));
            window <<= cast(u64) extra_bits;
            bits += extra_bits;
        }
        magnitude := gain * power_of_4_3(value);
        line[it_index] = ifx window >> 63 then -magnitude else magnitude;
        if value window <<= 1;
    }
    return bits;
}

read_quads :: (bytes: *u8, first: s64, end: s64, second_tree: bool, walk: *Walk) {
    tree := QUAD_TREES[cast(s64) second_tree].data;
    position := first;
    while true {
        window := peek(bytes, position);
        leaf := cast(u64) tree[window >> 60];
        if !(leaf & 8) leaf = cast(u64) tree[(leaf >> 3) + ((window << 4) >> (64 - (leaf & 3)))];
        window <<= leaf & 7;
        position += cast(s64) (leaf & 7);
        if position > end return;
        for half: 0..1 {
            if !walk.pairs_left {
                if !walk.band.* return;
                enter_band(walk);
            }
            walk.pairs_left -= 1;
            for 0..1 {
                if leaf & 128 {
                    walk.lines[it] = ifx window >> 63 then -walk.gain else walk.gain;
                    window <<= 1;
                    position += 1;
                }
                leaf <<= 1;
            }
            walk.lines += 2;
        }
    }
}

power_of_4_3 :: (value: s64) -> float32 {
    FULL_TABLE :: 129;
    if value < FULL_TABLE return POWERS_OF_4_3[FIRST_POWER + value];
    scale: float32 = 256.0;
    scaled := value;
    if value < 1024 {
        scale = 16.0;
        scaled <<= 3;
    }
    rounding := (2 * scaled) & 64;
    fraction := cast(float32) ((scaled & 63) - rounding) / cast(float32) ((scaled & ~63) + rounding);
    THIRDS :: cast(float32) 4.0 / 3.0;
    NINTHS :: cast(float32) 2.0 / 9.0;
    power := POWERS_OF_4_3[FIRST_POWER + ((scaled + rounding) >> 6)];
    return power * (1.0 + fraction * (THIRDS + fraction * NINTHS)) * scale;
}
