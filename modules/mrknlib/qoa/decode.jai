#scope_module

decode_block :: (reader: *Reader) -> bool {
    channels := cast(s64) reader.channels;
    index := reader.position / FRAMES_PER_BLOCK;
    first_frame := index * FRAMES_PER_BLOCK;
    frames := min(FRAMES_PER_BLOCK, reader.frame_count - first_frame);
    bytes := reader.data.data + size_of_blocks(first_frame, channels);
    if read_big64(bytes) != block_header(channels, reader.sample_rate, frames) return false;
    bytes += BLOCK_HEADER_SIZE;

    states: [MOST_CHANNELS] State = ---;
    for channel: 0..channels - 1 {
        states[channel] = read_state(bytes);
        bytes += STATE_SIZE;
    }
    samples := reader.block.samples.data;
    first := 0;
    while first < frames {
        count := min(FRAMES_PER_SLICE, frames - first);
        for channel: 0..channels - 1 {
            decode_slice(*states[channel], read_big64(bytes), samples + first * channels + channel, count, channels);
            bytes += SLICE_SIZE;
        }
        first += FRAMES_PER_SLICE;
    }
    reader.block.first_frame = first_frame;
    reader.block.frame_count = frames;
    return true;
}

#scope_file

read_state :: (bytes: *u8) -> State {
    state: State = ---;
    for 0..3 {
        state.history[it] = read_signed16(bytes + it * 2);
        state.weights[it] = read_signed16(bytes + 8 + it * 2);
    }
    return state;
}

read_signed16 :: inline (bytes: *u8) -> s32 {
    return cast(s32) cast,trunc(s16) ((cast(s32) bytes[0]) * 256 + bytes[1]);
}

decode_slice :: inline (shared_state: *State, slice: u64, samples: *s16, count: s64, channels: s64) {
    state := shared_state.*;
    residuals := RESIDUALS.data + 8 * cast(s64) (slice >> 60);
    codes := slice << 4;
    for 0..count - 1 {
        residual := residuals[codes >> 61];
        codes <<= 3;
        sample := to_sample(predict(*state) + residual);
        samples[it * channels] = cast,trunc(s16) sample;
        update(*state, sample, residual);
    }
    shared_state.* = state;
}

#import "Basic";
