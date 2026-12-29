Voice :: struct {
    id: u64;
    mixer: *Mixer;
    sample_rate: s64;
    sample_size: s64;
    channels: s64;

    using settings: Settings;
    callback: Callback;
    playing: bool;
    starts: s64;
    played: s64;
    processors: *Processor;

    samples: *Samples;
    next_samples: *Samples;
    position: s64;
    buffers: Buffers;

    run: Run;
}

Settings :: struct {
    volume: float32 = 1;
    pitch: float32 = 1;
    pan: float32;
    paused: bool;
}

add_sound :: (mixer: *Mixer, samples: *Samples, sample_rate: s64) -> *Voice {
    voice := add_voice(mixer, sample_rate, size_of(float32) * 8, samples.channels);
    if !voice return null;
    use(*voice.samples, samples);
    use(*voice.next_samples, samples);
    return voice;
}

add_stream :: (mixer: *Mixer, sample_rate: s64, sample_size: s64, channels: s64, buffer_frames: s64) -> *Voice {
    buffers, ok := allocate_buffers(mixer, buffer_frames, channels);
    if !ok return null;
    voice := add_voice(mixer, sample_rate, sample_size, channels);
    if !voice {
        free(buffers.memory.data, mixer.voices.allocator);
        return null;
    }
    voice.buffers = buffers;
    return voice;
}

find :: (mixer: *Mixer, id: u64) -> *Voice {
    if !id return null;
    index := first_after(mixer, id - 1);
    if index == mixer.voices.count || mixer.voices[index].id != id return null;
    return mixer.voices[index];
}

remove_voice :: (voice: *Voice) {
    mixer := voice.mixer;
    {
        changing(mixer);
        array_ordered_remove_by_index(*mixer.voices, first_after(mixer, voice.id - 1));
        voice.playing = false;
        while mixer.visiting == voice wait(*mixer.progress, *mixer.changes);
    }
    free_voice(voice);
}

start :: (voice: *Voice) {
    old := voice.samples;
    {
        changing(voice.mixer);
        go_to_start(voice);
        voice.samples = voice.next_samples;
        voice.playing = true;
        voice.paused = false;
    }
    if voice.samples voice.samples.users += 1;
    release(old, voice.mixer.voices.allocator);
}

stop :: (voice: *Voice) {
    changing(voice.mixer);
    go_to_start(voice);
    voice.playing = false;
    voice.paused = false;
}

pause :: (voice: *Voice) {
    changing(voice.mixer);
    voice.paused = voice.playing;
}

resume :: (voice: *Voice) {
    changing(voice.mixer);
    voice.paused = false;
}

is_playing :: (voice: *Voice) -> bool {
    changing(voice.mixer);
    return voice.playing && !voice.paused;
}

set_volume :: (voice: *Voice, volume: float32) {
    changing(voice.mixer);
    voice.volume = volume;
}

set_pitch :: (voice: *Voice, pitch: float32) {
    changing(voice.mixer);
    voice.pitch = pitch;
}

set_pan :: (voice: *Voice, pan: float32) {
    changing(voice.mixer);
    voice.pan = clamp(pan, -1, 1);
}

frames_played :: (voice: *Voice) -> s64 {
    changing(voice.mixer);
    return voice.played;
}

restart :: (voice: *Voice) {
    changing(voice.mixer);
    go_to_start(voice);
}

#scope_module

first_after :: (mixer: *Mixer, id: u64) -> index: s64 {
    low, high := 0, mixer.voices.count;
    while low < high {
        middle := (low + high) / 2;
        if mixer.voices[middle].id > id high = middle;
        else low = middle + 1;
    }
    return low;
}

free_voice :: (voice: *Voice) {
    allocator := voice.mixer.voices.allocator;
    resampler.close(*voice.run.resampler);
    release(voice.samples, allocator);
    release(voice.next_samples, allocator);
    if voice.buffers.memory free(voice.buffers.memory.data, allocator);
    free_processors(voice.processors, allocator);
    free(voice, allocator);
}

#scope_file

last_id: u64;

go_to_start :: (voice: *Voice) {
    voice.starts += 1;
    voice.played = 0;
    voice.position = 0;
    empty(*voice.buffers);
}

add_voice :: (mixer: *Mixer, sample_rate: s64, sample_size: s64, channels: s64) -> *Voice {
    push_allocator(mixer.voices.allocator);
    converter, error := resampler.open(channels, xx sample_rate, xx output_format(mixer));
    if error return null;
    voice := New(Voice);
    if !voice {
        resampler.close(*converter);
        return null;
    }
    last_id += 1;
    voice.id = last_id;
    voice.mixer = mixer;
    voice.sample_rate = sample_rate;
    voice.sample_size = sample_size;
    voice.channels = channels;
    voice.run.resampler = converter;
    changing(mixer);
    array_add(*mixer.voices, voice);
    return voice;
}
