#scope_module

is_adpcm :: (encoding: Encoding) -> bool {
    return encoding == .MS_ADPCM || encoding == .IMA_ADPCM;
}

frames_in :: (encoding: Encoding, block_size: s64, channels: s64) -> s64 {
    header_size := channels * (ifx encoding == .MS_ADPCM then MS_HEADER_SIZE else IMA_HEADER_SIZE);
    if block_size < header_size return 0;
    codes := block_size - header_size;
    if encoding == .MS_ADPCM return 2 + codes * 2 / channels;
    return 1 + (codes / (IMA_GROUP_SIZE * channels)) * IMA_GROUP_FRAMES;
}

frames_in_blocks :: (encoding: Encoding, size: s64, block_size: s64, channels: s64) -> s64 {
    whole_blocks := size / block_size;
    return whole_blocks * frames_in(encoding, block_size, channels) + frames_in(encoding, size % block_size, channels);
}

decode_block :: (reader: *Reader) -> bool {
    channels := cast(s64) reader.channels;
    frames_per_block := frames_in(reader.encoding, reader.block_size, channels);
    index := reader.position / frames_per_block;
    start := index * reader.block_size;
    bytes := array_view(reader.data, start, min(reader.block_size, reader.data.count - start));

    reader.block.first_frame = index * frames_per_block;
    reader.block.frame_count = frames_in(reader.encoding, bytes.count, channels);
    samples := reader.block.samples.data;
    decoded := ifx reader.encoding == .MS_ADPCM then decode_ms_block(bytes, channels, samples)
        else decode_ima_block(bytes, channels, samples);
    if !decoded reader.block.frame_count = 0;
    return decoded;
}

#scope_file

MS_HEADER_SIZE :: 7;
IMA_HEADER_SIZE :: 4;
IMA_GROUP_SIZE :: 4;
IMA_GROUP_FRAMES :: 8;

MS_ADAPTATION :: s64.[230, 230, 230, 230, 307, 409, 512, 614, 768, 614, 512, 409, 307, 230, 230, 230];
MS_NEWEST_FACTORS :: s64.[256, 512, 0, 192, 240, 460, 392];
MS_OLDER_FACTORS :: s64.[0, -256, 0, 64, 0, -208, -232];

IMA_STEPS :: s64.[
    7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118,
    130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494, 544, 598, 658, 724, 796, 876, 963, 1060,
    1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484,
    7132, 7845, 8630, 9493, 10442, 11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767,
];
IMA_STEP_CHANGES :: s64.[-1, -1, -1, -1, 2, 4, 6, 8];

Ms_State :: struct {
    newest_factor, older_factor: s64;
    delta: s64;
    newest, older: s64;
}

decode_ms_block :: (bytes: [] u8, channels: s64, samples: *s16) -> bool {
    states: [2] Ms_State;
    for * array_view(states, 0, channels) {
        predictor := bytes[it_index];
        if predictor >= MS_NEWEST_FACTORS.count return false;
        it.newest_factor = MS_NEWEST_FACTORS[predictor];
        it.older_factor = MS_OLDER_FACTORS[predictor];
        it.delta = signed16(bytes, channels + it_index * 2);
        it.newest = signed16(bytes, channels * 3 + it_index * 2);
        it.older = signed16(bytes, channels * 5 + it_index * 2);
        samples[it_index] = xx it.older;
        samples[channels + it_index] = xx it.newest;
    }
    output := samples + 2 * channels;
    for array_view(bytes, MS_HEADER_SIZE * channels) {
        output[0] = decode_ms_code(*states[0], it >> 4);
        output[1] = decode_ms_code(*states[channels - 1], it & 15);
        output += 2;
    }
    return true;
}

decode_ms_code :: inline (state: *Ms_State, code: u8) -> s16 {
    signed_code := ifx code < 8 then cast(s64) code else cast(s64) code - 16;
    predicted := (state.newest * state.newest_factor + state.older * state.older_factor) >> 8;
    sample := clamp(predicted + signed_code * state.delta, -32768, 32767);
    state.delta = clamp((MS_ADAPTATION[code] * state.delta) >> 8, 16, 0x7fff_ffff);
    state.older = state.newest;
    state.newest = sample;
    return cast(s16) sample;
}

Ima_State :: struct {
    sample: s64;
    step_index: s64;
}

decode_ima_block :: (bytes: [] u8, channels: s64, samples: *s16) -> bool {
    states: [2] Ima_State;
    for * array_view(states, 0, channels) {
        header := it_index * IMA_HEADER_SIZE;
        it.sample = signed16(bytes, header);
        it.step_index = bytes[header + 2];
        if it.step_index >= IMA_STEPS.count return false;
        samples[it_index] = xx it.sample;
    }
    group_size := IMA_GROUP_SIZE * channels;
    codes := array_view(bytes, IMA_HEADER_SIZE * channels);
    output := samples + channels;
    while codes.count >= group_size {
        for channel: 0..channels - 1 {
            for byte: 0..IMA_GROUP_SIZE - 1 {
                pair := codes[channel * IMA_GROUP_SIZE + byte];
                output[(byte * 2) * channels + channel] = decode_ima_code(*states[channel], pair & 15);
                output[(byte * 2 + 1) * channels + channel] = decode_ima_code(*states[channel], pair >> 4);
            }
        }
        output += IMA_GROUP_FRAMES * channels;
        codes = array_view(codes, group_size);
    }
    return true;
}

decode_ima_code :: inline (state: *Ima_State, code: u8) -> s16 {
    step := IMA_STEPS[state.step_index];
    change := step >> 3;
    if code & 1 change += step >> 2;
    if code & 2 change += step >> 1;
    if code & 4 change += step;
    if code & 8 change = -change;
    state.sample = clamp(state.sample + change, -32768, 32767);
    state.step_index = clamp(state.step_index + IMA_STEP_CHANGES[code & 7], 0, IMA_STEPS.count - 1);
    return cast(s16) state.sample;
}

signed16 :: (bytes: [] u8, at: s64) -> s64 {
    return cast(s64) cast,trunc(s16) (cast(u16) bytes[at] | ((cast(u16) bytes[at + 1]) << 8));
}
