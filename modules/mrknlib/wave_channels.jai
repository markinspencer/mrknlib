#scope_module

with_channels :: (wave: Wave, channels: s64) -> Wave, error: string {
    if channels == wave.channels return wave, "";
    if wave.channels != 1 && channels != 1 && max(cast(s64) wave.channels, channels) > MOST_SPEAKERS {
        return .{}, tprint("More than % channels can only become one channel.", MOST_SPEAKERS);
    }
    result, error := allocate_wave(wave.frame_count, wave.sample_rate, wave.sample_size, channels);
    if error return .{}, error;
    if wave.sample_size == 16 mix(wave, result, s16);
    else mix(wave, result, float32);
    return result, "";
}

#scope_file

#import "Basic";

MOST_SPEAKERS :: 8;

Speaker :: enum u8 {
    FRONT_LEFT;
    FRONT_RIGHT;
    CENTER;
    LOW;
    BACK_LEFT;
    BACK_RIGHT;
    BACK;
    LEFT;
    RIGHT;
}

LAYOUTS :: [] Speaker.[
    Speaker.[],
    Speaker.[],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER, .BACK],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER, .BACK_LEFT, .BACK_RIGHT],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER, .LOW, .LEFT, .RIGHT],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER, .LOW, .BACK, .LEFT, .RIGHT],
    Speaker.[.FRONT_LEFT, .FRONT_RIGHT, .CENTER, .LOW, .BACK_LEFT, .BACK_RIGHT, .LEFT, .RIGHT],
];

Directions :: struct {
    left, right, front, back: float32;
}

DIRECTIONS :: Directions.[
    .{left = 0.5, front = 0.5}, .{right = 0.5, front = 0.5}, .{front = 1}, .{},
    .{left = 0.5, back = 0.5}, .{right = 0.5, back = 0.5}, .{back = 1}, .{left = 1}, .{right = 1},
];

mix :: (wave: Wave, result: Wave, $Sample: Type) {
    source, target := cast(*Sample) wave.data.data, cast(*Sample) result.data.data;
    from, to := cast(s64) wave.channels, cast(s64) result.channels;
    if to == 1 {
        for 0..wave.frame_count - 1 target[it] = average([] Sample.{from, source + it * from});
        return;
    }
    if from == 1 {
        for 0..wave.frame_count - 1 for channel: 0..to - 1 target[it * to + channel] = source[it];
        return;
    }
    shares: [MOST_SPEAKERS][MOST_SPEAKERS] float32;
    for channel: 0..to - 1 for 0..from - 1 shares[channel][it] = share(LAYOUTS[from], it, LAYOUTS[to], channel);
    for 0..wave.frame_count - 1 {
        for channel: 0..to - 1 {
            target[it * to + channel] = blend(source + it * from, array_view(shares[channel], 0, from));
        }
    }
}

average :: inline (samples: [] s16) -> s16 {
    LOWEST :: -32768;
    height := 0;
    for samples height += cast(s64) it - LOWEST;
    return cast(s16) (height / samples.count + LOWEST);
}

average :: inline (samples: [] float32) -> float32 {
    sum: float32;
    for samples sum += it;
    return sum / samples.count;
}

share :: (from: [] Speaker, from_channel: s64, to: [] Speaker, to_channel: s64) -> float32 {
    speaker, target := from[from_channel], to[to_channel];
    if speaker == target return 1;
    if array_find(to, speaker) && array_find(from, target) return 0;
    a, b := DIRECTIONS[speaker], DIRECTIONS[target];
    return a.left * b.left + a.right * b.right + a.front * b.front + a.back * b.back;
}

blend :: inline (samples: *s16, shares: [] float32) -> s16 {
    sum: s32;
    for shares sum = clamp(sum + ((samples[it_index] * cast(s32) (it * 4096)) >> 12), -32768, 32767);
    return cast(s16) sum;
}

blend :: inline (samples: *float32, shares: [] float32) -> float32 {
    sum: float32;
    for shares sum += samples[it_index] * it;
    return sum;
}
