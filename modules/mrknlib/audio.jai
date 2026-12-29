AudioStream :: struct {
    id: u64;
    sample_rate: u32;
    sample_size: u32;
    channels: u32;
}

Sound :: struct {
    stream: AudioStream;
    frame_count: u32;
}

init_audio_device :: () -> bool, string {
    error := open_device();
    if error logging.report_error("%", error);
    return !error, error;
}

close_audio_device :: () {
    if !audio.device return;
    while audio.sounds.count release(audio.sounds.count - 1);
    array_free(audio.sounds);
    SDL_CloseAudioDevice(audio.device);
    audio = .{};
    quit_audio();
}

is_audio_device_ready :: () -> bool {
    return audio.device != 0;
}

set_master_volume :: (volume: float32) -> bool, string {
    if !audio.device return false, NO_DEVICE;
    if !valid_volume(volume) return false, INVALID_VOLUME;
    if !SDL_SetAudioDeviceGain(audio.device, volume) return false, "The audio device did not accept the volume.";
    return true, "";
}

get_master_volume :: () -> float32 {
    if !audio.device return 0;
    return max(SDL_GetAudioDeviceGain(audio.device), 0.0);
}

load_sound :: (file_name: string) -> Sound, string {
    sound, error := load_samples(file_name);
    if error logging.report_error("%", error);
    return sound, error;
}

load_sound_alias :: (source: Sound) -> Sound, string {
    index, missing := live_index(source);
    if missing {
        logging.report_error("%", missing);
        return .{}, missing;
    }
    alias, error := add_sound(audio.sounds[index].samples);
    if error logging.report_error("%", error);
    return alias, error;
}

is_sound_valid :: (sound: Sound) -> bool {
    return live_index(sound) >= 0;
}

unload_sound :: (sound: Sound) -> bool, string {
    index, error := live_index(sound);
    if error return false, error;
    release(index);
    return true, "";
}

unload_sound_alias :: (alias: Sound) -> bool, string {
    ok, error := unload_sound(alias);
    return ok, error;
}

play_sound :: (sound: Sound) -> bool, string {
    index, error := live_index(sound);
    if error return false, error;
    using audio.sounds[index];
    bytes := cast(s32) (samples.values.count * size_of(float32));
    if !SDL_ClearAudioStream(stream) || !SDL_PutAudioStreamData(stream, samples.values.data, bytes) ||
       !SDL_FlushAudioStream(stream) {
        return false, "The audio device did not accept the sound.";
    }
    return true, "";
}

stop_sound :: (sound: Sound) -> bool, string {
    index, error := live_index(sound);
    if error return false, error;
    if !SDL_ClearAudioStream(audio.sounds[index].stream) return false, "The audio device could not stop the sound.";
    return true, "";
}

is_sound_playing :: (sound: Sound) -> bool {
    index := live_index(sound);
    return index >= 0 && SDL_GetAudioStreamAvailable(audio.sounds[index].stream) > 0;
}

set_sound_volume :: (sound: Sound, volume: float32) -> bool, string {
    index, error := live_index(sound);
    if error return false, error;
    if !valid_volume(volume) return false, INVALID_VOLUME;
    if !SDL_SetAudioStreamGain(audio.sounds[index].stream, volume) return false, "The audio device did not accept the volume.";
    return true, "";
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
wave :: #import "mrknlib/wave";

NO_DEVICE :: "Call init_audio_device() first.";
INVALID_VOLUME :: "The volume must be a number from 0 to 1.";

Shared_Samples :: struct {
    values: [] float32;
    frame_count: s64;
    sample_rate, channels: s32;
    users: s64;
}

Loaded_Sound :: struct {
    id: u64;
    stream: *SDL_AudioStream;
    samples: *Shared_Samples;
}

Audio_State :: struct {
    device: SDL_AudioDeviceID;
    sounds: [..] Loaded_Sound;
}

audio: Audio_State;
last_sound_id: u64;

open_device :: () -> string {
    if audio.device return "Call close_audio_device() before opening the audio device again.";

    SDL_SetMainReady();
    if !SDL_InitSubSystem(.AUDIO) {
        error := tprint("Could not initialize SDL audio (%).", to_string(SDL_GetError()));
        if !SDL_WasInit(0) SDL_Quit();
        return error;
    }
    audio.device = SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, null);
    if !audio.device {
        error := tprint("Could not open the default audio device (%).", to_string(SDL_GetError()));
        quit_audio();
        return error;
    }
    audio.sounds.allocator = context.default_allocator;
    return "";
}

load_samples :: (file_name: string) -> Sound, string {
    if !audio.device return .{}, NO_DEVICE;
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    push_allocator(audio.sounds.allocator);
    decoded, error := decode_samples(bytes);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    samples := New(Shared_Samples);
    samples.* = decoded;
    sound, reason := add_sound(samples);
    if reason {
        free_unused(samples);
        return .{}, tprint("Could not load %. %", file_name, reason);
    }
    return sound, "";
}

decode_samples :: (bytes: [] u8) -> Shared_Samples, error: string {
    reader, invalid := wave.open(bytes);
    if invalid return .{}, invalid;
    defer wave.close(*reader);

    samples := Shared_Samples.{
        values = NewArray(reader.frame_count * reader.channels, float32),
        frame_count = reader.frame_count,
        sample_rate = reader.sample_rate,
        channels = reader.channels
    };
    part: [4096] s16;
    done := 0;
    while done < samples.values.count {
        frames := wave.read(*reader, part);
        if !frames {
            array_free(samples.values);
            return .{}, "The WAV data is damaged.";
        }
        count := frames * reader.channels;
        for 0..count - 1 samples.values[done + it] = part[it] / 32768.0;
        done += count;
    }
    return samples, "";
}

add_sound :: (samples: *Shared_Samples) -> Sound, string {
    if last_sound_id == 0xffffffffffffffff return .{}, "No more sound IDs are available.";
    source := SDL_AudioSpec.{.F32, samples.channels, samples.sample_rate};
    stream := SDL_CreateAudioStream(*source, *source);
    if !stream || !SDL_BindAudioStream(audio.device, stream) {
        error := tprint("Could not prepare the sound (%).", to_string(SDL_GetError()));
        if stream SDL_DestroyAudioStream(stream);
        return .{}, error;
    }
    last_sound_id += 1;
    samples.users += 1;
    array_add(*audio.sounds, Loaded_Sound.{last_sound_id, stream, samples});
    return .{
        stream = .{
            id = last_sound_id,
            sample_rate = cast(u32) samples.sample_rate,
            sample_size = size_of(float32) * 8,
            channels = cast(u32) samples.channels,
        },
        frame_count = cast(u32) samples.frame_count,
    }, "";
}

release :: (index: s64) {
    sound := audio.sounds[index];
    SDL_DestroyAudioStream(sound.stream);
    sound.samples.users -= 1;
    free_unused(sound.samples);
    array_unordered_remove_by_index(*audio.sounds, index);
}

free_unused :: (samples: *Shared_Samples) {
    if samples.users return;
    free(samples.values.data, audio.sounds.allocator);
    free(samples, audio.sounds.allocator);
}

live_index :: (sound: Sound) -> s64, string {
    if !audio.device return -1, NO_DEVICE;
    for loaded, index: audio.sounds if loaded.id == sound.stream.id return index, "";
    return -1, "Provide a live sound. This one is empty or already unloaded.";
}

valid_volume :: (volume: float32) -> bool {
    return volume >= 0 && volume <= 1;
}

quit_audio :: () {
    SDL_QuitSubSystem(.AUDIO);
    if !SDL_WasInit(0) SDL_Quit();
}
