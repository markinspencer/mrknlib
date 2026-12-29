#import "Basic";
#import "Math";
#import "mrknlib";
Raylib :: #import "Extensions/Raylib";
SDL :: #import "Extensions/SDL3";

MOST_RECORDED :: 96000;
LONGEST_WAIT :: 5.0;
EXACT :: 0.000002;
STEP_OF_8_BITS :: 1.0 / 128;
FILTERED :: 0.01;
SOUND_FRAMES :: 12000;
TONE_RATE :: 22050;
FILTER_REACH :: 60;
TONE_FREQUENCY :: 441.0;
RAYLIB_CENTER : float32 : 0.6875;

Frame :: [2] float32;

Recording :: struct {
    frames: [MOST_RECORDED] Frame;
    count: s64;
}

ours, theirs: Recording;
callback_frames: [2] s64;
our_rate, their_rate: s64;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

accept :: (call: Code, place := #caller_location) #expand {
    ok, error := #insert call;
    require(ok, "line %: %", place.line_number, error);
}

record :: (recording: *Recording, buffer_data: *void, frames: u32) #no_context {
    room := cast(s64) MOST_RECORDED - recording.count;
    count := ifx cast(s64) frames < room then cast(s64) frames else room;
    memcpy(recording.frames.data + recording.count, buffer_data, count * size_of(Frame));
    recording.count += count;
}

record_ours :: (buffer_data: *void, frames: u32, user_data: *void) {
    record(*ours, buffer_data, frames);
}

record_theirs :: (buffer_data: *void, frames: u32) #c_call {
    record(*theirs, buffer_data, frames);
}

halve_left :: (buffer_data: *void, frames: u32) #no_context {
    samples := cast(*Frame) buffer_data;
    for 0..cast(s64) frames - 1 samples[it][0] /= 2;
}

halve_ours :: (buffer_data: *void, frames: u32, user_data: *void) {
    halve_left(buffer_data, frames);
}

halve_theirs :: (buffer_data: *void, frames: u32) #c_call {
    halve_left(buffer_data, frames);
}

count_up :: (buffer_data: *void, frames: u32, next: *s64) #no_context {
    samples := cast(*s16) buffer_data;
    for 0..cast(s64) frames - 1 {
        samples[it] = cast(s16) (next.* % 20000 + 1);
        next.* += 1;
    }
}

count_ours :: (buffer_data: *void, frames: u32, user_data: *void) {
    count_up(buffer_data, frames, xx user_data);
}

count_theirs :: (buffer_data: *void, frames: u32) #c_call {
    count_up(buffer_data, frames, *callback_frames[1]);
}

start_recording :: () {
    ours.count = 0;
    theirs.count = 0;
    accept(#code attach_audio_mixed_processor(record_ours));
    Raylib.AttachAudioMixedProcessor(record_theirs);
}

stop_recording :: () {
    accept(#code detach_audio_mixed_processor(record_ours));
    Raylib.DetachAudioMixedProcessor(record_theirs);
}

audible_part :: (recording: *Recording) -> [] Frame {
    first, last := 0, recording.count;
    while first < last && is_silent(recording.frames[first]) first += 1;
    while first < last && is_silent(recording.frames[last - 1]) last -= 1;
    return .{last - first, recording.frames.data + first};
}

is_silent :: (frame: Frame) -> bool {
    return frame[0] == 0 && frame[1] == 0;
}

wait_for_frames :: (label: string, count: s64) {
    began := get_time();
    while audible_part(*ours).count < count || audible_part(*theirs).count < count {
        require(get_time() - began < LONGEST_WAIT, "% gives % and % frames instead of %", label, ours.count, theirs.count, count);
        sleep_milliseconds(5);
    }
}

level_in_raylib :: (pan: float32, side: s64) -> float32 {
    share := ifx side then (1 + pan) / 2 else (1 - pan) / 2;
    return share * (3 - share * share) / 2;
}

ratio_to_raylib :: (pan: float32, side: s64) -> float32 {
    level := level_in_raylib(pan, side);
    if !level return 0;
    return min(level / RAYLIB_CENTER, 1) / level;
}

compare_samples :: (label: string, count: s64, pan: float32 = 0, tolerance := EXACT) {
    mine, reference := audible_part(*ours), audible_part(*theirs);
    require(mine.count >= count && reference.count >= count, "% has % and % frames instead of %", label, mine.count, reference.count, count);
    most := 0.0;
    for 0..count - 1 for side: 0..1 {
        most = max(most, abs(mine[it][side] - reference[it][side] * ratio_to_raylib(pan, side)));
    }
    print("%: % frames, most difference %\n", label, count, most);
    require(most <= tolerance, "% differs from raylib", label);
}

Tone :: struct {
    sine, cosine: float64;
    height: float64;
    rest: float64;
}

measure :: (frames: [] Frame, side: s64, frequency: float64, rate: s64) -> Tone {
    tone: Tone;
    for frames {
        angle := TAU * frequency * it_index / rate;
        tone.sine += it[side] * sin(angle) * 2 / frames.count;
        tone.cosine += it[side] * cos(angle) * 2 / frames.count;
    }
    tone.height = sqrt(tone.sine * tone.sine + tone.cosine * tone.cosine);
    for frames {
        angle := TAU * frequency * it_index / rate;
        tone.rest = max(tone.rest, abs(it[side] - tone.sine * sin(angle) - tone.cosine * cos(angle)));
    }
    return tone;
}

middle_of_periods :: (frames: [] Frame, frequency: float64, rate: s64) -> [] Frame {
    period := rate / frequency;
    count := cast(s64) (floor(frames.count / 2 / period) * period + 0.5);
    return .{count, frames.data + frames.count / 4};
}

measure_middle :: (label: string, recording: *Recording, frequency: float64, seconds: float64, rate: s64) -> Tone {
    frames := audible_part(recording);
    expected := cast(s64) (seconds * rate);
    require(abs(frames.count - expected) <= FILTER_REACH, "% has % frames instead of %", label, frames.count, expected);
    return measure(middle_of_periods(frames, frequency, rate), 0, frequency, rate);
}

compare_tones :: (label: string, frequency: float64, seconds: float64) {
    a := measure_middle(label, *ours, frequency, seconds, our_rate);
    b := measure_middle(tprint("% in raylib", label), *theirs, frequency, seconds, their_rate);
    ratio := a.height * RAYLIB_CENTER / b.height;
    print("%: height % of raylib's, rest % and % in raylib\n", label, ratio, a.rest / a.height, b.rest / b.height);
    require(abs(ratio - 1) <= FILTERED && a.rest <= a.height * FILTERED && b.rest <= b.height * FILTERED, "% differs from raylib", label);
}

Pair :: struct {
    ours: Sound;
    theirs: Raylib.Sound;
}

load :: (samples: [] s16, channels: s64, rate := 0) -> Pair {
    frames := samples.count / channels;
    wave := Wave.{
        frame_count = cast(u32) frames,
        sample_rate = cast(u32) (ifx rate then rate else our_rate),
        sample_size = 16,
        channels = cast(u32) channels,
        data = .{samples.count * size_of(s16), xx samples.data}
    };
    sound, error := load_sound_from_wave(wave);
    require(!error, "%", error);
    reference := Raylib.LoadSoundFromWave(.{cast(u32) frames, cast(u32) (ifx rate then rate else their_rate), 16, cast(u32) channels, samples.data});
    return .{sound, reference};
}

unload :: (pair: Pair) {
    accept(#code unload_sound(pair.ours));
    Raylib.UnloadSound(pair.theirs);
}

play_both :: (label: string, pair: Pair) {
    start_recording();
    accept(#code play_sound(pair.ours));
    Raylib.PlaySound(pair.theirs);
    began := get_time();
    while is_sound_playing(pair.ours) || Raylib.IsSoundPlaying(pair.theirs) {
        require(get_time() - began < LONGEST_WAIT, "% does not end", label);
        sleep_milliseconds(5);
    }
    sleep_milliseconds(60);
    stop_recording();
}

ramp :: (index: s64) -> s16 {
    return cast(s16) (index * 37 % 20000 + 1);
}

compare_sounds :: () {
    samples: [SOUND_FRAMES * 2] s16;
    for * samples it.* = ramp(it_index);
    for pan: float32.[0, -1, -0.6, 0.25, 1] {
        volume: float32 = ifx it_index then 0.3 else 1;
        pair := load(samples, 2);
        defer unload(pair);
        accept(#code set_sound_volume(pair.ours, volume));
        Raylib.SetSoundVolume(pair.theirs, volume);
        accept(#code set_sound_pan(pair.ours, pan));
        Raylib.SetSoundPan(pair.theirs, pan);
        label := tprint("a sound with volume % and pan %", volume, pan);
        play_both(label, pair);
        compare_samples(label, SOUND_FRAMES - 1, pan);
    }
}

compare_processors :: () {
    samples: [SOUND_FRAMES] s16;
    for * samples it.* = ramp(it_index);
    pair := load(samples, 1);
    defer unload(pair);
    accept(#code attach_audio_stream_processor(pair.ours.stream, halve_ours));
    Raylib.AttachAudioStreamProcessor(pair.theirs.stream, halve_theirs);
    play_both("a processor on one sound", pair);
    compare_samples("a processor on one sound", SOUND_FRAMES - 1);
}

compare_pitches :: () {
    samples: [SOUND_FRAMES * 2] s16;
    for * samples it.* = cast(s16) (16000 * sin(TAU * TONE_FREQUENCY * (it_index / 2) / TONE_RATE));
    for pitch: float32.[0.5, 1, 1.5, 2] {
        pair := load(samples, 2, TONE_RATE);
        defer unload(pair);
        accept(#code set_sound_pitch(pair.ours, pitch));
        Raylib.SetSoundPitch(pair.theirs, pitch);
        label := tprint("a tone of % Hz with pitch %", TONE_FREQUENCY, pitch);
        play_both(label, pair);
        compare_tones(label, TONE_FREQUENCY * pitch, SOUND_FRAMES / cast(float64) TONE_RATE / pitch);
    }
}

fill :: (samples: *$T, count: s64) {
    for 0..count - 1 {
        #if T == u8 samples[it] = cast(u8) (it * 7 % 100 + 129);
        else #if T == s16 samples[it] = ramp(it);
        else samples[it] = (it * 37 % 20000 + 1) / 32768.0;
    }
}

compare_stream :: ($T: Type, channels: s64) {
    BUFFER_FRAMES :: 9600;
    set_audio_stream_buffer_size_default(BUFFER_FRAMES);
    Raylib.SetAudioStreamBufferSizeDefault(BUFFER_FRAMES);
    size := size_of(T) * 8;
    stream, error := load_audio_stream(our_rate, size, channels);
    require(!error, "%", error);
    reference := Raylib.LoadAudioStream(xx their_rate, xx size, xx channels);

    values := BUFFER_FRAMES * channels;
    samples := NewArray(values * 2, T);
    defer array_free(samples);
    fill(samples.data, samples.count);

    start_recording();
    accept(#code play_audio_stream(stream));
    Raylib.PlayAudioStream(reference);
    for 0..1 {
        part := samples.data + it * values;
        accept(#code update_audio_stream(stream, .{values * size_of(T), xx part}, BUFFER_FRAMES));
        Raylib.UpdateAudioStream(reference, part, BUFFER_FRAMES);
    }
    label := tprint("a stream with % bits and % channels", size, channels);
    wait_for_frames(label, BUFFER_FRAMES * 2 - 1);
    stop_recording();
    compare_samples(label, BUFFER_FRAMES * 2 - 1, tolerance = ifx T == u8 then STEP_OF_8_BITS else EXACT);
    accept(#code unload_audio_stream(stream));
    Raylib.UnloadAudioStream(reference);
}

compare_callbacks :: () {
    FRAMES :: 20000;
    stream, error := load_audio_stream(our_rate, 16, 1);
    require(!error, "%", error);
    reference := Raylib.LoadAudioStream(xx their_rate, 16, 1);
    accept(#code set_audio_stream_callback(stream, count_ours, *callback_frames[0]));
    Raylib.SetAudioStreamCallback(reference, count_theirs);
    start_recording();
    accept(#code play_audio_stream(stream));
    Raylib.PlayAudioStream(reference);
    wait_for_frames("a callback", FRAMES);
    stop_recording();
    compare_samples("a callback", FRAMES);
    accept(#code unload_audio_stream(stream));
    Raylib.UnloadAudioStream(reference);
}

rate_of_ours :: () -> s64 {
    spec: SDL.SDL_AudioSpec;
    period: s32;
    require(SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, *period), "the silent output has no format");
    return spec.freq;
}

rate_of_raylib :: () -> s64 {
    second: [48000] s16;
    sound := Raylib.LoadSoundFromWave(.{second.count, second.count, 16, 1, second.data});
    defer Raylib.UnloadSound(sound);
    return sound.stream.sampleRate;
}

main :: () {
    Raylib.SetTraceLogLevel(Raylib.LOG_WARNING);
    Raylib.InitAudioDevice();
    require(Raylib.IsAudioDeviceReady(), "raylib finds no output for sound");
    defer Raylib.CloseAudioDevice();
    Raylib.SetMasterVolume(0);
    their_rate = rate_of_raylib();

    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "dummy", .OVERRIDE);
    accept(#code init_audio_device());
    defer close_audio_device();
    our_rate = rate_of_ours();
    print("% frames per second here and % in raylib\n", our_rate, their_rate);

    compare_sounds();
    compare_processors();
    compare_pitches();
    compare_stream(u8, 1);
    compare_stream(s16, 2);
    compare_stream(float32, 2);
    compare_callbacks();
    print("PASS audio like raylib\n");
}
