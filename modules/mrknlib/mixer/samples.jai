Samples :: struct {
    values: [] float32;
    channels: s64;
    source_channels: s64;
    users: s64;
}

replace_start :: (voice: *Voice, values: [] float32) -> bool {
    stop(voice);
    samples := voice.next_samples;
    if is_heard(voice.mixer, samples) {
        samples = copy_for_next_start(voice.mixer, samples);
        if !samples return false;
    }
    memcpy(samples.values.data, values.data, values.count * size_of(float32));
    return true;
}

release :: (samples: *Samples, allocator: Allocator) {
    if !samples return;
    samples.users -= 1;
    if samples.users > 0 return;
    free(samples.values.data, allocator);
    free(samples, allocator);
}

#scope_module

use :: (slot: **Samples, samples: *Samples) {
    slot.* = samples;
    samples.users += 1;
}

read_samples :: (voice: *Voice, target: *float32, wanted: s64) -> frames: s64, ended: bool {
    values, channels := voice.samples.values, voice.channels;
    frames := min(wanted, values.count / channels - voice.position);
    memcpy(target, values.data + voice.position * channels, frames * channels * size_of(float32));
    voice.position += frames;
    return frames, voice.position * channels == values.count;
}

#scope_file

is_heard :: (mixer: *Mixer, samples: *Samples) -> bool {
    changing(mixer);
    for mixer.voices if it.playing && it.samples == samples return true;
    return false;
}

copy_for_next_start :: (mixer: *Mixer, samples: *Samples) -> *Samples {
    allocator := mixer.voices.allocator;
    push_allocator(allocator);
    size := samples.values.count * size_of(float32);
    memory := alloc(size);
    if !memory return null;
    memcpy(memory, samples.values.data, size);
    copy := New(Samples);
    copy.* = .{values = .{samples.values.count, memory}, channels = samples.channels, source_channels = samples.source_channels};
    for mixer.voices {
        if it.next_samples != samples continue;
        use(*it.next_samples, copy);
        release(samples, allocator);
    }
    return copy;
}
