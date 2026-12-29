Sound :: struct {
    stream: AudioStream;
    frame_count: u32;
}

load_sound :: (file_name: string) -> Sound, string {
    sound, error := load_from_file(file_name);
    return sound, reported(error);
}

load_sound_from_wave :: (wave: Wave) -> Sound, string {
    sound, error := copy_from_wave(wave);
    return sound, reported(error);
}

load_sound_alias :: (source: Sound) -> Sound, string {
    samples, voice, missing := samples_of(source);
    if missing return .{}, reported(missing);
    alias := mixing.add_sound(audio.mixer, samples, voice.sample_rate);
    if !alias return .{}, reported(NO_MEMORY_FOR_SOUND);
    result := source;
    result.stream.id = alias.id;
    return result, "";
}

update_sound :: (sound: Sound, data: [] u8, frame_count: int) -> bool, string {
    samples, voice, error := samples_of(sound);
    if error return false, error;
    room := samples.values.count / samples.channels;
    if frame_count < 0 || frame_count > room return false, tprint("The sound has room for % frames, not %.", room, frame_count);
    size := frame_count * samples.source_channels * size_of(float32);
    if data.count < size return false, tprint("% frames need % bytes. The data has %.", frame_count, size, data.count);

    values := [] float32.{size / size_of(float32), xx data.data};
    values, error = for_speakers(values, samples.source_channels);
    if error return false, error;
    defer if samples.source_channels > SPEAKERS array_free(values);
    if !mixing.replace_start(voice, values) return false, NO_MEMORY_FOR_SOUND;
    return true, "";
}

is_sound_valid :: (sound: Sound) -> bool {
    return live_sound(sound) != null;
}

unload_sound :: (sound: Sound) -> bool, string {
    if context.inside_callback return false, INSIDE_CALLBACK;
    voice, error := live_sound(sound);
    if error return false, error;
    mixing.remove_voice(voice);
    return true, "";
}

unload_sound_alias :: (alias: Sound) -> bool, string {
    ok, error := unload_sound(alias);
    return ok, error;
}

play_sound :: (sound: Sound) -> bool, string {
    voice, error := live_sound(sound);
    if error return false, error;
    mixing.start(voice);
    return true, "";
}

stop_sound :: (sound: Sound) -> bool, string {
    voice, error := live_sound(sound);
    if error return false, error;
    mixing.stop(voice);
    return true, "";
}

pause_sound :: (sound: Sound) -> bool, string {
    voice, error := live_sound(sound);
    if error return false, error;
    mixing.pause(voice);
    return true, "";
}

resume_sound :: (sound: Sound) -> bool, string {
    voice, error := live_sound(sound);
    if error return false, error;
    mixing.resume(voice);
    return true, "";
}

is_sound_playing :: (sound: Sound) -> bool {
    voice := live_sound(sound);
    return voice && mixing.is_playing(voice);
}

set_sound_volume :: (sound: Sound, volume: float32) -> bool, string {
    voice, error := live_sound(sound);
    if !error error = change_volume(voice, volume);
    return !error, error;
}

set_sound_pitch :: (sound: Sound, pitch: float32) -> bool, string {
    voice, error := live_sound(sound);
    if !error error = change_pitch(voice, pitch);
    return !error, error;
}

set_sound_pan :: (sound: Sound, pan: float32) -> bool, string {
    voice, error := live_sound(sound);
    if !error error = change_pan(voice, pan);
    return !error, error;
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

MOST_VALUES :: 0x7fff_ffff / size_of(float32);
MOST_CHANNELS :: 8;
SPEAKERS :: 2;
NO_MEMORY_FOR_SOUND :: "There is not enough memory for the sound.";

live_sound :: (sound: Sound) -> *mixing.Voice, error: string {
    voice, error := live_voice(sound.stream, "sound");
    return voice, error;
}

samples_of :: (sound: Sound) -> *mixing.Samples, *mixing.Voice, error: string {
    voice, error := live_sound(sound);
    if error return null, null, error;
    if !voice.next_samples return null, null, "This is an audio stream, not a sound.";
    return voice.next_samples, voice, "";
}

load_from_file :: (file_name: string) -> Sound, string {
    if !audio.device return .{}, NO_DEVICE;
    loaded, unreadable := read_wave(file_name);
    if unreadable return .{}, unreadable;
    defer unload_wave(loaded);
    sound, error := copy_from_wave(loaded);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    return sound, "";
}

copy_from_wave :: (wave: Wave) -> Sound, string {
    if !audio.device return .{}, NO_DEVICE;
    if wave.channels > MOST_CHANNELS return .{}, tprint("A sound can have up to % channels, not %.", MOST_CHANNELS, wave.channels);
    if cast(s64) wave.frame_count * wave.channels > MOST_VALUES return .{}, "A sound can have up to 2 GiB of samples with 32 bits.";

    push_allocator(context.default_allocator);
    all_channels, invalid := load_wave_samples(wave);
    if invalid return .{}, invalid;
    values, error := for_speakers(all_channels, wave.channels);
    if wave.channels > SPEAKERS array_free(all_channels);
    if error return .{}, error;

    samples := New(mixing.Samples);
    samples.values = values;
    samples.channels = min(wave.channels, SPEAKERS);
    samples.source_channels = wave.channels;
    voice := mixing.add_sound(audio.mixer, samples, wave.sample_rate);
    if !voice {
        array_free(values);
        free(samples);
        return .{}, NO_MEMORY_FOR_SOUND;
    }
    return .{
        stream = .{id = voice.id, sample_rate = wave.sample_rate, sample_size = size_of(float32) * 8, channels = wave.channels},
        frame_count = wave.frame_count
    }, "";
}

for_speakers :: (values: [] float32, channels: s64) -> [] float32, error: string {
    if channels <= SPEAKERS || !values return values, "";
    ANY_RATE :: 48000;
    from := SDL_AudioSpec.{.F32, cast(s32) channels, ANY_RATE};
    to := SDL_AudioSpec.{.F32, SPEAKERS, ANY_RATE};
    converted: *u8;
    size: s32;
    if !SDL_ConvertAudioSamples(*from, xx values.data, cast(s32) (values.count * size_of(float32)), *to, *converted, *size) {
        return .[], tprint("Could not make stereo of % channels (%).", channels, to_string(SDL_GetError()));
    }
    defer SDL_free(converted);
    stereo := NewArray(size / size_of(float32), float32, initialize = false);
    if !stereo.data return .[], NO_MEMORY_FOR_SOUND;
    memcpy(stereo.data, converted, size);
    return stereo, "";
}
