#scope_module

mix_voices :: (reader: *Reader, samples: [] float32) {
    for * reader.voices {
        if !it.instrument || !it.sample || it.place < 0 continue;
        if it.sample.left mix_sample(it, samples);
        else mix_held_level(it, samples);
    }
    volume := reader.song.volume;
    for * samples it.* = clamp(it.* * volume, -1, 1);
}

#scope_file

#import "Basic";
#import "Math";

VOLUME_STEP :: 1.0 / 128;

mix_sample :: (voice: *Voice, samples: [] float32) {
    sample := voice.sample;
    is_stereo := sample.right.data != sample.left.data;
    frames := sample.left.count;
    loop_end := sample.loop_end;
    even_end := cast(float32) ((ifx sample.loop == .NONE then frames else loop_end) - 2);
    if sample.loop == .PING_PONG {
        loop_end += sample.loop_end - sample.loop_start;
        frames = loop_end;
    }

    done := 0;
    while done < samples.count {
        is_steady := voice.heard_volume == voice.target_volume && voice.heard_panning == voice.target_panning;
        if is_steady && !is_stereo && voice.place < even_end {
            done += mix_even_part(voice, array_view(samples, done), even_end);
        } else {
            current := cast(s64) voice.place;
            next := cast(s64) (voice.place + 1);
            share := voice.place - cast(float32) current;
            if sample.loop != .NONE && (next == loop_end || next >= frames) next = sample.loop_start;
            if sample.loop == .PING_PONG {
                current = mirrored(current, sample.loop_end);
                next = mirrored(next, sample.loop_end);
            }
            voice.left = value_at(sample.left, current, next, share);
            voice.right = ifx is_stereo then value_at(sample.right, current, next, share) else voice.left;
            add_levels(voice, *samples[done]);
            voice.place += voice.step;
            done += 2;
        }

        if sample.loop != .NONE && voice.place >= cast(float32) loop_end voice.place -= cast(float32) (loop_end - sample.loop_start);
        if voice.place < cast(float32) frames continue;
        if sample.loop == .NONE {
            voice.place = -1;
            return;
        }
        voice.place = cast(float32) sample.loop_start;
    }
}

mix_held_level :: (voice: *Voice, samples: [] float32) {
    for 0..samples.count / 2 - 1 add_levels(voice, *samples[it * 2]);
}

mix_even_part :: (voice: *Voice, samples: [] float32, end: float32) -> count: s64 {
    values := voice.sample.left.data;
    volume := voice.heard_volume;
    left_share := 1 - voice.heard_panning;
    right_share := voice.heard_panning;
    step := voice.step;
    place := voice.place;
    value: float32;
    target := samples.data;
    last := target + samples.count;
    while target < last && place < end {
        current := cast(s64) place;
        before := values[current];
        value = before + (place - cast(float32) current) * (values[cast(s64) (place + 1)] - before);
        level := value * volume;
        target[0] += level * left_share;
        target[1] += level * right_share;
        target += 2;
        place += step;
    }
    voice.left = value;
    voice.right = value;
    voice.place = place;
    return target - samples.data;
}

add_levels :: (voice: *Voice, frame: *float32) {
    frame[0] += voice.left * voice.heard_volume * (1 - voice.heard_panning);
    frame[1] += voice.right * voice.heard_volume * voice.heard_panning;
    voice.heard_volume = towards(voice.heard_volume, voice.target_volume, VOLUME_STEP);
    voice.heard_panning = towards(voice.heard_panning, voice.target_panning, VOLUME_STEP);
}

mirrored :: inline (index: s64, end: s64) -> s64 {
    return ifx index < end then index else end * 2 - 1 - index;
}

value_at :: inline (values: [] float32, current: s64, next: s64, share: float32) -> float32 {
    return blend(values[current], ifx next < values.count then values[next] else 0.0, share);
}
