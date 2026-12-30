BUFFERS :: 2;

Buffers :: struct {
    memory: [] float32;
    frames: s64;
    first: s64;
    filled: s64;
    position: s64;
}

has_room :: (voice: *Voice) -> bool {
    changing(voice.mixer);
    return voice.buffers.memory && voice.buffers.filled < BUFFERS;
}

fill :: (voice: *Voice, data: *void, frames: s64) {
    buffers := *voice.buffers;
    size := buffers.memory.count / BUFFERS;
    target := buffers.memory.data + free_buffer(voice) * size;
    count := frames * voice.channels;
    to_floats(data, voice.sample_size, target, count);
    memset(target + count, 0, (size - count) * size_of(float32));

    changing(voice.mixer);
    buffers.filled += 1;
}

#scope_module

allocate_buffers :: (mixer: *Mixer, frames: s64, channels: s64) -> Buffers, ok: bool {
    count := frames * channels * BUFFERS;
    memory := alloc(count * size_of(float32),, allocator = mixer.voices.allocator);
    return .{memory = .{count, memory}, frames = frames}, memory != null;
}

empty :: (buffers: *Buffers) {
    buffers.first = 0;
    buffers.filled = 0;
    buffers.position = 0;
}

read_buffers :: (voice: *Voice, target: *float32, wanted: s64) -> frames: s64 {
    buffers := *voice.buffers;
    done := 0;
    while done < wanted && buffers.filled {
        count := min(wanted - done, buffers.frames - buffers.position);
        source := buffers.memory.data + (buffers.first * buffers.frames + buffers.position) * voice.channels;
        memcpy(target + done * voice.channels, source, count * voice.channels * size_of(float32));
        done += count;
        buffers.position += count;
        if buffers.position < buffers.frames continue;
        buffers.position = 0;
        buffers.first = 1 - buffers.first;
        buffers.filled -= 1;
    }
    memset(target + done * voice.channels, 0, (wanted - done) * voice.channels * size_of(float32));
    return done;
}

to_floats :: (source: *void, sample_size: s64, target: *float32, count: s64) {
    if sample_size == {
        case 8;  for 0..count - 1 target[it] = ((cast(float32) (cast(*u8) source)[it]) - 128) / 128;
        case 16; for 0..count - 1 target[it] = (cast(float32) (cast(*s16) source)[it]) / 32768;
        case 32; memcpy(target, source, count * size_of(float32));
    }
}

#scope_file

free_buffer :: (voice: *Voice) -> index: s64 {
    changing(voice.mixer);
    return (voice.buffers.first + voice.buffers.filled) % BUFFERS;
}
