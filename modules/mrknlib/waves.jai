Wave :: struct {
    frame_count: u32;
    sample_rate: u32;
    sample_size: u32;
    channels: u32;
    data: [] u8;
    allocator: Allocator;
}

is_wave_valid :: (wave: Wave) -> bool {
    _, error := samples_of(wave);
    return !error;
}

unload_wave :: (wave: Wave) {
    owns_data := wave.data.data && wave.allocator.proc;
    if owns_data free(wave.data.data, wave.allocator);
}

wave_copy :: (wave: Wave) -> Wave, error: string {
    samples, invalid := samples_of(wave);
    if invalid return .{}, invalid;
    copy, error := allocate_wave(wave.frame_count, wave.sample_rate, wave.sample_size, wave.channels);
    if error return .{}, error;
    memcpy(copy.data.data, samples.data, samples.count);
    return copy, "";
}

wave_crop :: (wave: *Wave, init_frame: int, final_frame: int) -> bool, error: string {
    samples, invalid := samples_to_edit(wave.*);
    if invalid return false, invalid;
    if init_frame < 0 || init_frame >= final_frame || final_frame > wave.frame_count {
        return false, tprint("Choose frames from 0 to %. The first must lie before the last.", wave.frame_count);
    }
    part := wave.*;
    frame_size := samples.count / wave.frame_count;
    part.frame_count = cast(u32) (final_frame - init_frame);
    part.data = array_view(samples, init_frame * frame_size, part.frame_count * frame_size);

    push_allocator(wave.allocator);
    cropped, error := wave_copy(part);
    if error return false, error;
    unload_wave(wave.*);
    wave.* = cropped;
    return true, "";
}

load_wave_samples :: (wave: Wave) -> [] float32, error: string {
    bytes, invalid := samples_of(wave);
    if invalid return .[], invalid;
    count := bytes.count / (wave.sample_size / 8);
    memory := alloc(count * size_of(float32));
    if !memory return .[], NO_MEMORY_FOR_SAMPLES;

    samples := [] float32.{count, memory};
    if wave.sample_size == {
        case 8;  for * samples it.* = ((cast(float32) bytes[it_index]) - 128) / 128;
        case 16; for * samples it.* = (cast(float32) (cast(*s16) bytes.data)[it_index]) / 32768;
        case 32; memcpy(memory, bytes.data, bytes.count);
    }
    return samples, "";
}

#scope_module

NO_MEMORY_FOR_SAMPLES :: "There is not enough memory for the samples.";
MOST_SAMPLE_BYTES :: 1 << 31;

samples_of :: (wave: Wave) -> [] u8, error: string {
    if !wave.frame_count || !wave.sample_rate || !wave.channels return .[], "The wave needs at least one frame, a sample rate and channels.";
    if !can_store(wave.sample_size) return .[], tprint("The wave has samples with % bits. They can have 8, 16 or 32.", wave.sample_size);
    size := cast(s64) wave.frame_count * wave.channels * (wave.sample_size / 8);
    if !wave.data.data || wave.data.count < size return .[], "The data is too short for the frames, channels and sample size of the wave.";
    return array_view(wave.data, 0, size), "";
}

samples_to_edit :: (wave: Wave) -> [] u8, error: string {
    samples, invalid := samples_of(wave);
    if invalid return .[], invalid;
    if !wave.allocator.proc return .[], "This wave borrows its samples. Edit a wave_copy() of it.";
    return samples, "";
}

can_store :: (sample_size: s64) -> bool {
    return sample_size == 8 || sample_size == 16 || sample_size == 32;
}

allocate_wave :: (frame_count: s64, sample_rate: s64, sample_size: s64, channels: s64) -> Wave, error: string {
    frame_size := channels * sample_size / 8;
    if frame_count > MOST_SAMPLE_BYTES / frame_size return .{}, "A wave can have up to 2 GiB of samples.";
    memory := alloc(frame_count * frame_size);
    if !memory return .{}, NO_MEMORY_FOR_SAMPLES;
    return .{
        frame_count = cast(u32) frame_count,
        sample_rate = cast(u32) sample_rate,
        sample_size = cast(u32) sample_size,
        channels = cast(u32) channels,
        data = .{frame_count * frame_size, memory},
        allocator = context.allocator
    }, "";
}

#scope_file

#import "Basic";
