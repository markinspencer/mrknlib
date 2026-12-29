#scope_module

FRAMES_PER_BLOCK :: 384;
SLOTS_PER_BLOCK :: FRAMES_PER_BLOCK / BANDS;

Subbands :: struct {
    band_count: s64;
    stereo_count: s64;
    codes: [BANDS][2] u8;
    scales: [BANDS][2][3] float32;
}

read_subbands :: (bits: *Bits, header: Header) -> Subbands {
    subbands: Subbands;
    layouts := choose_layouts(header, *subbands);
    read_codes(bits, layouts, *subbands);

    choices: [BANDS][2] u8;
    for band: 0..subbands.band_count - 1 for side: 0..1 {
        if subbands.codes[band][side] choices[band][side] = xx ifx layer_of(header) == 1 then 2 else take(bits, 2);
    }
    for band: 0..subbands.band_count - 1 for side: 0..1 {
        read_scales(bits, subbands.codes[band][side], choices[band][side], subbands.scales[band][side].data);
    }
    for subbands.stereo_count..subbands.band_count - 1 subbands.codes[it][1] = 0;
    return subbands;
}

read_block :: (bits: *Bits, subbands: *Subbands, group: s64, scale: s64, left: *float32) {
    slot := 0;
    while slot < SLOTS_PER_BLOCK {
        for band: 0..subbands.band_count - 1 for side: 0..1 {
            code := cast(s64) subbands.codes[band][side];
            if code read_group(bits, code, group, left + side * LINES + band * SLOTS + slot);
        }
        slot += group;
    }
    if bits.position > bits.end {
        memset(left, 0, 2 * LINES * size_of(float32));
        return;
    }
    shared := subbands.stereo_count * SLOTS;
    memcpy(left + LINES + shared, left + shared, (subbands.band_count * SLOTS - shared) * size_of(float32));
    for band: 0..subbands.band_count - 1 for side: 0..1 {
        lines := left + side * LINES + band * SLOTS;
        for 0..SLOTS_PER_BLOCK - 1 lines[it] *= subbands.scales[band][side][scale];
    }
}

#scope_file

Layout :: struct {
    first_code: s64;
    code_bits: s64;
    band_count: s64;
}

choose_layouts :: (header: Header, subbands: *Subbands) -> [] Layout {
    LAYER_1 :: Layout.[.{76, 4, 32}];
    LAYER_2_MPEG_2 :: Layout.[.{60, 4, 4}, .{44, 3, 7}, .{44, 2, 19}];
    LAYER_2 :: Layout.[.{0, 4, 3}, .{16, 4, 8}, .{32, 3, 12}, .{40, 2, 7}];
    LAYER_2_LOW_RATE :: Layout.[.{44, 4, 2}, .{44, 3, 10}];
    KILOBITS_OF_FREE_SIZE :: 192;
    RATE_48000 :: 1;
    RATE_32000 :: 2;

    layouts: [] Layout;
    rate := rate_index_of(header);
    kilobits := kilobits_of(header) / channels_of(header);
    if !kilobits kilobits = KILOBITS_OF_FREE_SIZE;
    if layer_of(header) == 1 {
        layouts = LAYER_1;
        subbands.band_count = 32;
    }
    else if !is_mpeg_1(header) {
        layouts = LAYER_2_MPEG_2;
        subbands.band_count = 30;
    }
    else if kilobits < 56 {
        layouts = LAYER_2_LOW_RATE;
        subbands.band_count = ifx rate == RATE_32000 then 12 else 8;
    }
    else {
        layouts = LAYER_2;
        subbands.band_count = ifx kilobits >= 96 && rate != RATE_48000 then 30 else 27;
    }
    stereo_count := BANDS;
    if mode_of(header) == .MONO stereo_count = 0;
    if mode_of(header) == .JOINT stereo_count = (mode_extension_of(header) + 1) * 4;
    subbands.stereo_count = min(stereo_count, subbands.band_count);
    return layouts;
}

read_codes :: (bits: *Bits, layouts: [] Layout, subbands: *Subbands) {
    CODES :: u8.[
        0, 17, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16,
        0, 17, 18, 3, 19, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 16,
        0, 17, 18, 3, 19, 4, 5, 16,
        0, 17, 18, 16,
        0, 17, 18, 19, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
        0, 17, 18, 3, 19, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
        0, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16
    ];
    band := 0;
    for layout: layouts for 1..layout.band_count {
        if band == subbands.band_count return;
        code := CODES[layout.first_code + take(bits, layout.code_bits)];
        subbands.codes[band][0] = code;
        if band < subbands.stereo_count code = CODES[layout.first_code + take(bits, layout.code_bits)];
        subbands.codes[band][1] = ifx subbands.stereo_count then code else 0;
        band += 1;
    }
}

FIRST_GROUPED_CODE :: 17;

steps_of :: (code: s64) -> s64 {
    return ifx code < FIRST_GROUPED_CODE then (1 << code) - 1 else (2 << (code - FIRST_GROUPED_CODE)) + 1;
}

read_scales :: (bits: *Bits, code: s64, choice: s64, scales: *float32) {
    THIRD_STEPS :: float32.[9.536743e-07, 7.569318e-07, 6.007772e-07];
    READS :: [3] bool.[.[true, true, true], .[true, false, true], .[true, false, false], .[true, true, false]];
    if !code return;
    scale: float32;
    for reads, index: READS[choice] {
        if reads {
            exponent := take(bits, 6);
            doublings := cast(float32) ((1 << 21) >> (exponent / 3));
            scale = THIRD_STEPS[exponent % 3] / cast(float32) steps_of(code) * doublings;
        }
        scales[index] = scale;
    }
}

read_group :: (bits: *Bits, code: s64, count: s64, lines: *float32) {
    steps := steps_of(code);
    if code < FIRST_GROUPED_CODE {
        for 0..count - 1 lines[it] = cast(float32) (take(bits, code) - steps / 2);
        return;
    }
    GROUP_BITS :: s64.[5, 7, 10];
    value := take(bits, GROUP_BITS[code - FIRST_GROUPED_CODE]);
    for 0..count - 1 {
        lines[it] = cast(float32) (value % steps - steps / 2);
        value /= steps;
    }
}

#import "Basic";
