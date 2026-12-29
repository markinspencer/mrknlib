#add_context inside_callback: bool;

mix :: (mixer: *Mixer, output: [] float32, channels: s64, rate: s64) {
    mixer.rate = rate;
    mixer.period = output.count / channels;
    during_mix := context;
    during_mix.inside_callback = true;
    push_context during_mix {
        done := 0;
        while done < mixer.period {
            frames := min(CHUNK, mixer.period - done);
            memset(mixer.sum.data, 0, frames * SPEAKERS * size_of(float32));
            mix_voices(mixer, frames);
            process_mix(mixer, frames);
            send(mixer.sum.data, output.data + done * channels, frames, channels, mixer.volume);
            done += frames;
        }
    }
}

#scope_file

mix_voices :: (mixer: *Mixer, frames: s64) {
    voice := enter_next_voice(mixer, 0);
    while voice {
        id := voice.id;
        mix_voice(mixer, voice, frames);
        leave_voice(voice);
        voice = enter_next_voice(mixer, id);
    }
}

enter_next_voice :: (mixer: *Mixer, id: u64) -> *Voice {
    changing(mixer);
    if mixer.halted return null;
    for first_after(mixer, id)..mixer.voices.count - 1 {
        voice := mixer.voices[it];
        if !is_audible(voice) continue;
        follow(*voice.run, voice);
        enter(mixer, voice);
        return voice;
    }
    return null;
}

leave_voice :: (voice: *Voice) {
    changing(voice.mixer);
    run := *voice.run;
    if voice.starts == run.start {
        ahead := frames_ahead(run, voice.channels);
        voice.played = max(voice.played, run.fetched - ahead);
        if run.ended && !ahead voice.playing = false;
    }
    leave(voice.mixer);
}

process_mix :: (mixer: *Mixer, frames: s64) {
    first: *Processor;
    {
        changing(mixer);
        if mixer.halted return;
        first = mixer.processors;
        enter(mixer, mixer);
    }
    run_processors(first, mixer.sum.data, frames);
    changing(mixer);
    leave(mixer);
}

enter :: (mixer: *Mixer, place: *void) {
    mixer.busy_with = place;
    mixer.visits += 1;
}

leave :: (mixer: *Mixer) {
    mixer.busy_with = null;
    wake_all(*mixer.left);
}

mix_voice :: (mixer: *Mixer, voice: *Voice, chunk: s64) {
    run := *voice.run;
    samples := mixer.scratch.data;
    wanted := ifx run.paused then min(chunk, run.loudness) else chunk;
    frames := read(run, voice, samples, wanted);
    if voice.channels == 1 copy_to_both_sides(samples, frames);
    run_processors(run.first_processor, samples, frames);
    fade(run, samples, frames);
    left, right := level(1 - run.pan) * run.volume, level(1 + run.pan) * run.volume;
    add(mixer.sum.data, samples, frames, left, right);
}

copy_to_both_sides :: (samples: *float32, frames: s64) {
    for < 0..frames - 1 {
        sample := samples[it];
        samples[it * 2] = sample;
        samples[it * 2 + 1] = sample;
    }
}

level :: (twice_the_share: float32) -> float32 {
    share := twice_the_share / 2;
    return min(share * (3 - share * share) / 1.375, 1);
}

add :: (sum: *float32, samples: *float32, frames: s64, left: float32, right: float32) {
    for 0..frames - 1 {
        sum[it * 2] += samples[it * 2] * left;
        sum[it * 2 + 1] += samples[it * 2 + 1] * right;
    }
}

send :: (sum: *float32, output: *float32, frames: s64, channels: s64, volume: float32) {
    for 0..frames - 1 {
        left := clamp(sum[it * 2] * volume, -1, 1);
        right := clamp(sum[it * 2 + 1] * volume, -1, 1);
        frame := output + it * channels;
        if channels == 1 {
            frame[0] = (left + right) / 2;
            continue;
        }
        frame[0] = left;
        frame[1] = right;
        for channel: 2..channels - 1 frame[channel] = 0;
    }
}
