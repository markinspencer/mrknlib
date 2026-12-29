encode :: (samples: [] s16, channels: s64, sample_rate: s64) -> [] u8, error: string {
    if channels < 1 || channels > MOST_CHANNELS {
        return .[], tprint("QOA files have 1 to % channels, not %.", MOST_CHANNELS, channels);
    }
    if sample_rate < 1 || sample_rate > MOST_SAMPLE_RATE {
        return .[], tprint("QOA files have 1 to % samples per second, not %.", MOST_SAMPLE_RATE, sample_rate);
    }
    frame_count := samples.count / channels;
    if frame_count < 1 || frame_count > 0xffff_ffff return .[], tprint("QOA files cannot have % frames.", frame_count);

    size := FILE_HEADER_SIZE + size_of_blocks(frame_count, channels);
    bytes := [] u8.{size, alloc(size)};
    if !bytes.data return .[], "There is not enough memory for the QOA data.";
    end := bytes.data;
    write_big64(*end, cast(u64) ((MAGIC << 32) | frame_count));

    states: [MOST_CHANNELS] State;
    for * states it.weights = s32.[0, 0, -(1 << 13), 1 << 14];
    first := 0;
    while first < frame_count {
        frames := min(FRAMES_PER_BLOCK, frame_count - first);
        encode_block(*end, *states, samples.data + first * channels, frames, channels, sample_rate);
        first += FRAMES_PER_BLOCK;
    }
    return bytes, "";
}

#scope_file

#import "Basic";
#import "Bit_Operations";

SCALE_COUNT :: 16;
RECIPROCALS :: s32.[65536, 9363, 3121, 1457, 781, 475, 311, 216, 156, 117, 90, 71, 57, 47, 39, 32];
CODES :: s32.[7, 7, 7, 5, 5, 3, 3, 1, 0, 0, 2, 2, 4, 4, 6, 6, 6];
LARGE_WEIGHTS :: 0x8ff;

encode_block :: (end: **u8, states: *[MOST_CHANNELS] State, samples: *s16, frames: s64, channels: s64, sample_rate: s64) {
    write_big64(end, block_header(channels, sample_rate, frames));
    for channel: 0..channels - 1 {
        write_big64(end, packed(states.*[channel].history));
        write_big64(end, packed(states.*[channel].weights));
    }
    last_scales: [MOST_CHANNELS] s64;
    first := 0;
    while first < frames {
        count := min(FRAMES_PER_SLICE, frames - first);
        for channel: 0..channels - 1 {
            slice := encode_slice(*states.*[channel], *last_scales[channel], samples + first * channels + channel, count, channels);
            write_big64(end, slice);
        }
        first += FRAMES_PER_SLICE;
    }
}

encode_slice :: (state: *State, last_scale: *s64, samples: *s16, count: s64, channels: s64) -> u64 {
    first_state, first_scale := state.*, last_scale.*;
    least_error: u64 = 0xffff_ffff_ffff_ffff;
    best_slice: u64;
    for 0..SCALE_COUNT - 1 {
        scale := (it + first_scale) & (SCALE_COUNT - 1);
        attempt := first_state;
        slice, error := try_scale(*attempt, scale, samples, count, channels, least_error);
        if error >= least_error continue;
        least_error = error;
        best_slice = slice;
        state.* = attempt;
        last_scale.* = scale;
    }
    return best_slice << cast(u64) ((FRAMES_PER_SLICE - count) * 3);
}

try_scale :: inline (state: *State, scale: s64, samples: *s16, count: s64, channels: s64, limit: u64) -> slice: u64, error: u64 {
    residuals := RESIDUALS.data + 8 * scale;
    reciprocal := RECIPROCALS[scale];
    slice := cast(u64) scale;
    error: u64;
    for 0..count - 1 {
        sample := cast(s32) samples[it * channels];
        predicted := predict(state);
        scaled := divide(sample - predicted, reciprocal);
        code := CODES[clamp(scaled, -8, 8) + 8];
        restored := to_sample(predicted + residuals[code]);

        penalty := cast(s64) max(weight_energy(state) - LARGE_WEIGHTS, 0);
        difference := cast(s64) (sample - restored);
        error += cast(u64) (difference * difference + penalty * penalty);
        if error > limit break;

        update(state, restored, residuals[code]);
        slice = (slice << 3) | cast(u64) code;
    }
    return slice, error;
}

weight_energy :: inline (state: *State) -> s32 {
    using state;
    return (weights[0] * weights[0] + weights[1] * weights[1] + weights[2] * weights[2] + weights[3] * weights[3]) >> 18;
}

divide :: inline (value: s32, reciprocal: s32) -> s32 {
    rounded := (value * reciprocal + (1 << 15)) >> 16;
    return rounded + sign(value) - sign(rounded);
}

sign :: inline (value: s32) -> s32 {
    return cast(s32) (value > 0) - cast(s32) (value < 0);
}

packed :: (values: [4] s32) -> u64 {
    result: u64;
    for values result = (result << 16) | cast(u64) (it & 0xffff);
    return result;
}

write_big64 :: inline (end: **u8, value: u64) {
    (cast(*u64) end.*).* = byte_swap(value);
    end.* += size_of(u64);
}
