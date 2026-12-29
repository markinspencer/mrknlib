#scope_module

BANDS :: 32;
SLOTS :: 18;
OVERLAP :: SLOTS / 2;

reorder :: (granule: Granule, spectrum: *float32, long_subbands: s64) {
    first := long_subbands * SLOTS;
    ordered: [LINES] float32 = ---;
    source := spectrum + first;
    end := first;
    band := granule.band_sizes + granule.long_bands;
    while band.* {
        size := cast(s64) band.*;
        for 0..size - 1 {
            ordered[end] = source[it];
            ordered[end + 1] = source[it + size];
            ordered[end + 2] = source[it + size * 2];
            end += 3;
        }
        source += size * 3;
        band += 3;
    }
    memcpy(spectrum + first, ordered.data + first, (LINES - first) * size_of(float32));
}

reduce_aliases :: (spectrum: *float32, edges: s64) {
    COSINES :: float32.[0.8574929, 0.881742, 0.94962865, 0.9833146, 0.9955178, 0.9991606, 0.9998992, 0.99999315];
    SINES :: float32.[0.51449573, 0.47173196, 0.31337744, 0.1819132, 0.09457419, 0.04096558, 0.01419856, 0.00369997];
    for edge: 1..edges {
        lines := spectrum + edge * SLOTS;
        for 0..7 {
            above, below := lines[it], lines[-1 - it];
            lines[it] = above * COSINES[it] - below * SINES[it];
            lines[-1 - it] = above * SINES[it] + below * COSINES[it];
        }
    }
}

to_subbands :: (spectrum: *float32, overlap: *float32, type: Block_Type, long_subbands: s64, busy_subbands: s64) {
    WINDOWS :: [18] float32.[
        .[0.99904823, 0.9914449, 0.976296, 0.95371693, 0.9238795, 0.8870108, 0.8433915, 0.7933533, 0.7372773,
          0.04361938, 0.13052619, 0.2164396, 0.3007058, 0.38268343, 0.4617486, 0.53729963, 0.6087614, 0.6755902],
        .[1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.9914449, 0.9238795, 0.7933533,
          0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.13052619, 0.38268343, 0.6087614],
    ];
    for 0..long_subbands - 1 transform_long(spectrum + it * SLOTS, overlap + it * OVERLAP, WINDOWS[0].data);
    if type == .SHORT {
        for long_subbands..busy_subbands - 1 transform_short(spectrum + it * SLOTS, overlap + it * OVERLAP);
    }
    else {
        window := WINDOWS[cast(s64) (type == .STOP)].data;
        for long_subbands..busy_subbands - 1 transform_long(spectrum + it * SLOTS, overlap + it * OVERLAP, window);
    }
    invert_odd_slots(spectrum);
}

#scope_file

transform_long :: (lines: *float32, overlap: *float32, window: *float32) {
    COSINES :: float32.[
        0.7372773, 0.7933533, 0.8433915, 0.8870108, 0.9238795, 0.95371693, 0.976296, 0.9914449, 0.99904823
    ];
    SINES :: float32.[
        0.6755902, 0.6087614, 0.53729963, 0.4617486, 0.38268343, 0.3007058, 0.2164396, 0.13052619, 0.04361938
    ];
    evens, odds: [9] float32 = ---;
    evens[0] = -lines[0];
    odds[0] = lines[17];
    for 0..3 {
        odds[8 - 2 * it] = lines[4 * it + 1] - lines[4 * it + 2];
        evens[1 + 2 * it] = lines[4 * it + 1] + lines[4 * it + 2];
        odds[7 - 2 * it] = lines[4 * it + 4] - lines[4 * it + 3];
        evens[2 + 2 * it] = -(lines[4 * it + 3] + lines[4 * it + 4]);
    }
    transform_nine(evens.data);
    transform_nine(odds.data);
    for 0..3 odds[1 + 2 * it] = -odds[1 + 2 * it];

    rising, falling: [9] float32 = ---;
    for 0..8 {
        earlier := overlap[it];
        sum := evens[it] * SINES[it] + odds[it] * COSINES[it];
        overlap[it] = evens[it] * COSINES[it] - odds[it] * SINES[it];
        rising[it] = earlier * window[it] - sum * window[9 + it];
        falling[it] = earlier * window[9 + it] + sum * window[it];
    }
    for 0..8 {
        lines[it] = rising[it];
        lines[17 - it] = falling[it];
    }
}

transform_nine :: inline (values: *float32) {
    v0, v2, v4, v6, v8 := values[0], values[2], values[4], values[6], values[8];
    half := v0 + v6 * 0.5;
    v0 -= v6;
    a := (v4 + v2) * 0.9396926;
    b := (v8 + v2) * 0.76604444;
    c := (v4 - v8) * 0.17364818;
    v4 += v8 - v2;
    even_2 := v0 - v4 * 0.5;
    middle := v4 + v0;
    even_3 := half - b + c;
    even_1 := half - a + b;
    even_0 := half + a - c;

    v1, v3, v5, v7 := values[1], values[3], values[5], values[7];
    v3 *= 0.8660254;
    d := (v5 + v1) * 0.9848077;
    e := (v5 - v7) * 0.34202015;
    f := (v1 + v7) * 0.64278764;
    odd_2 := (v1 - v5 - v7) * 0.8660254;
    odd_3 := d - v3 - f;
    odd_0 := e - v3 - d;
    odd_1 := e + v3 - f;

    values[0] = even_0 - odd_0;
    values[1] = even_2 + odd_2;
    values[2] = even_1 - odd_1;
    values[3] = even_3 + odd_3;
    values[4] = middle;
    values[5] = even_3 - odd_3;
    values[6] = even_1 + odd_1;
    values[7] = even_2 - odd_2;
    values[8] = even_0 + odd_0;
}

transform_short :: (lines: *float32, overlap: *float32) {
    copied: [SLOTS] float32 = ---;
    memcpy(copied.data, lines, size_of(type_of(copied)));
    memcpy(lines, overlap, 6 * size_of(float32));
    transform_window(copied.data, lines + 6, overlap + 6);
    transform_window(copied.data + 1, lines + 12, overlap + 6);
    transform_window(copied.data + 2, overlap, overlap + 6);
}

transform_window :: (lines: *float32, output: *float32, overlap: *float32) {
    COSINES :: float32.[0.7933533, 0.9238795, 0.9914449];
    SINES :: float32.[0.6087614, 0.38268343, 0.13052619];
    evens := transform_three(-lines[0], lines[6] + lines[3], lines[12] + lines[9]);
    odds := transform_three(lines[15], lines[12] - lines[9], lines[6] - lines[3]);
    odds[1] = -odds[1];
    for 0..2 {
        earlier := overlap[it];
        sum := evens[it] * SINES[it] + odds[it] * COSINES[it];
        overlap[it] = evens[it] * COSINES[it] - odds[it] * SINES[it];
        output[it] = earlier * COSINES[2 - it] - sum * SINES[2 - it];
        output[5 - it] = earlier * SINES[2 - it] + sum * COSINES[2 - it];
    }
}

transform_three :: inline (first: float32, second: float32, third: float32) -> [3] float32 {
    turned := second * 0.8660254;
    half := first - third * 0.5;
    return .[half + turned, first + third, half - turned];
}

invert_odd_slots :: (samples: *float32) {
    for 0..BANDS / 2 - 1 {
        band := samples + (it * 2 + 1) * SLOTS;
        for slot: 0..SLOTS / 2 - 1 band[slot * 2 + 1] = -band[slot * 2 + 1];
    }
}

#import "Basic";
