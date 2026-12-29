#scope_module

Run :: struct {
    start: s64;
    using settings: Settings;
    has_processors: bool;

    resampler: resampler.Resampler;
    pending: [] float32;
    pending_memory: [CHUNK * SPEAKERS] float32;
    fetched: s64;
    silence: s64;
    ended: bool;
    loudness: s64;
}

is_audible :: (voice: *Voice) -> bool {
    if !voice.playing return false;
    fades_out := voice.run.start == voice.starts && voice.run.loudness > 0;
    return !voice.paused || fades_out;
}

still_plays :: (voice: *Voice) -> bool {
    return voice.playing && voice.starts == voice.run.start && !voice.mixer.halted;
}

follow :: (run: *Run, voice: *Voice) {
    if run.start != voice.starts {
        run.start = voice.starts;
        run.pending.count = 0;
        run.fetched = 0;
        run.ended = false;
        run.loudness = FULL;
        resampler.restart(*run.resampler);
    }
    run.settings = voice.settings;
    run.has_processors = voice.processors != null;
    resampler.set_rates(*run.resampler, cast(float64) voice.sample_rate * run.pitch, xx voice.mixer.rate);
}

read :: (run: *Run, voice: *Voice, target: *float32, wanted: s64) -> frames: s64 {
    channels := voice.channels;
    done := 0;
    while done < wanted {
        if !run.pending && !run.ended && !fetch(run, voice, wanted - done) break;
        taken, given := resampler.convert(*run.resampler, run.pending, .{(wanted - done) * channels, target + done * channels}, run.ended);
        run.pending.data += taken * channels;
        run.pending.count -= taken * channels;
        done += given;
        if run.ended && !given break;
    }
    return done;
}

frames_ahead :: (run: *Run, channels: s64) -> s64 {
    using run.resampler;
    return max(run.pending.count / channels + kept.count - frame - run.silence, 0);
}

fade :: (run: *Run, samples: *float32, frames: s64) {
    if !run.paused && run.loudness == FULL return;
    change := ifx run.paused then -1 else 1;
    for frame: 0..frames - 1 {
        next := min(run.loudness + change, FULL);
        gain := cast(float32) (run.loudness + next) / (2 * FULL);
        for 0..SPEAKERS - 1 samples[frame * SPEAKERS + it] *= gain;
        run.loudness = next;
    }
}

#scope_file

FULL :: 256;

fetch :: (run: *Run, voice: *Voice, wanted: s64) -> goes_on: bool {
    needed := ceil(wanted * run.resampler.input_rate / run.resampler.output_rate);
    frames := cast(s64) clamp(needed, 1, CHUNK);
    callback: Callback;
    {
        changing(voice.mixer);
        if !still_plays(voice) return false;
        callback = voice.callback;
        silent := 0;
        if callback.procedure begin_call(voice.mixer, voice);
        else if voice.samples frames, run.ended = read_samples(voice, run.pending_memory.data, frames);
        else silent = frames - read_buffers(voice, run.pending_memory.data, frames);
        run.fetched += frames - silent;
        run.silence = ifx silent == frames then run.silence + frames else silent;
    }
    if callback.procedure {
        call_back(callback, voice, frames);
        changing(voice.mixer);
        end_call(voice.mixer);
    }
    run.pending = .{frames * voice.channels, run.pending_memory.data};
    return true;
}

call_back :: (callback: Callback, voice: *Voice, frames: s64) {
    count := frames * voice.channels;
    raw: [CHUNK * SPEAKERS] float32 = ---;
    memset(raw.data, ifx voice.sample_size == 8 then 128 else 0, count * voice.sample_size / 8);
    callback.procedure(raw.data, cast(u32) frames, callback.user_data);
    to_floats(raw.data, voice.sample_size, voice.run.pending_memory.data, count);
}
