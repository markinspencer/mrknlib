wave_format :: (wave: *Wave, sample_rate: int, sample_size: int, channels: int) -> bool, error: string {
    _, invalid := samples_to_edit(wave.*);
    if invalid return false, invalid;
    if !can_store(sample_size) return false, tprint("Samples can have 8, 16 or 32 bits, not %.", sample_size);
    if sample_rate < 1 || sample_rate > S32_MAX return false, tprint("A wave cannot have % samples per second.", sample_rate);
    if channels < 1 || channels > MOST_CHANNELS return false, tprint("A wave can have 1 to % channels, not %.", MOST_CHANNELS, channels);

    push_allocator(wave.allocator);
    changed := wave.*;
    changed.allocator = .{};
    error := change_format(*changed, sample_rate, sample_size, channels);
    if error {
        unload_wave(changed);
        return false, error;
    }
    if changed.data.data == wave.data.data return true, "";
    unload_wave(wave.*);
    wave.* = changed;
    return true, "";
}

#scope_file

#import "Basic";
#import "Math";

MOST_CHANNELS :: 256;

change_format :: (wave: *Wave, sample_rate: s64, sample_size: s64, channels: s64) -> error: string {
    if channels != wave.channels || sample_rate != wave.sample_rate {
        error := change(wave, size_for_mixing(wave, sample_rate, sample_size), with_sample_size);
        if !error error = change(wave, channels, with_channels);
        if !error error = change(wave, sample_rate, with_sample_rate);
        if error return error;
    }
    return change(wave, sample_size, with_sample_size);
}

change :: (wave: *Wave, value: s64, changed_by: (wave: Wave, value: s64) -> (Wave, string)) -> error: string {
    changed, error := changed_by(wave.*, value);
    if error return error;
    if changed.data.data != wave.data.data unload_wave(wave.*);
    wave.* = changed;
    return "";
}

size_for_mixing :: (wave: *Wave, sample_rate: s64, sample_size: s64) -> s64 {
    if sample_rate != wave.sample_rate return 32;
    if sample_size != 8 return sample_size;
    return ifx wave.sample_size == 16 then 16 else 32;
}

with_sample_size :: (wave: Wave, sample_size: s64) -> Wave, error: string {
    if sample_size == wave.sample_size return wave, "";
    result, error := allocate_wave(wave.frame_count, wave.sample_rate, sample_size, wave.channels);
    if error return .{}, error;

    count := cast(s64) wave.frame_count * wave.channels;
    source, target := wave.data.data, result.data.data;
    if wave.sample_size == {
        case 8;
            if sample_size == 16 convert_all(source, cast(*s16) target, count);
            else convert_all(source, cast(*float32) target, count);
        case 16;
            if sample_size == 8 convert_all(cast(*s16) source, target, count);
            else convert_all(cast(*s16) source, cast(*float32) target, count);
        case 32;
            if sample_size == 8 convert_all(cast(*float32) source, target, count);
            else convert_all(cast(*float32) source, cast(*s16) target, count);
    }
    return result, "";
}

convert_all :: (source: *$From, target: *$To, count: s64) {
    for 0..count - 1 convert(source[it], target + it);
}

convert :: inline (sample: u8, target: *s16) {
    target.* = cast(s16) (((cast(s32) sample) - 128) * 256);
}

convert :: inline (sample: u8, target: *float32) {
    target.* = (cast(float32) sample) * (2.0 / 255) - 1;
}

convert :: inline (sample: s16, target: *u8) {
    target.* = cast(u8) ((sample >> 8) + 128);
}

convert :: inline (sample: s16, target: *float32) {
    target.* = (cast(float32) sample) / 32768;
}

convert :: inline (sample: float32, target: *u8) {
    target.* = cast(u8) ((within_range(sample) + 1) * 127.5);
}

convert :: inline (sample: float32, target: *s16) {
    target.* = cast(s16) (within_range(sample) * 32767);
}

within_range :: inline (sample: float32) -> float32 {
    if !(sample > -1) return -1;
    return ifx sample < 1 then sample else 1;
}
