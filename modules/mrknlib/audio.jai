Sound :: struct {
    id: u64;
    frames: s64;
    channels, sample_rate: s32;
}

Voice :: struct {
    id: u64;
}

open_audio :: () -> bool, string {
    if audio.device return false, "Close the current audio output before opening another.";

    SDL_SetMainReady();
    if !SDL_InitSubSystem(.AUDIO) {
        error := tprint("Could not initialize SDL audio (%).", to_string(SDL_GetError()));
        if !SDL_WasInit(0) SDL_Quit();
        return false, error;
    }

    audio.device = SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, null);
    if !audio.device {
        error := tprint("Could not open the default audio output (%).", to_string(SDL_GetError()));
        quit_audio();
        return false, error;
    }
    audio.clips.allocator = context.default_allocator;
    audio.voices.allocator = context.default_allocator;
    return true, "";
}

load_sound :: (path: string) -> Sound, string {
    if !audio.device return .{}, "Open audio before loading a sound.";
    if last_sound_id == 0xffffffffffffffff return .{}, "No more sound IDs are available.";

    push_allocator(audio.clips.allocator);
    clip, error := wave.load(path);
    if error return .{}, error;

    last_sound_id += 1;
    array_add(*audio.clips, Loaded_Sound.{last_sound_id, clip});
    return .{last_sound_id, clip.frames, clip.channels, clip.sample_rate}, "";
}

release_sound :: (sound: Sound) -> bool {
    index := clip_index(sound);
    if index < 0 return false;
    free(audio.clips[index].clip.samples.data, audio.clips.allocator);
    array_unordered_remove_by_index(*audio.clips, index);
    return true;
}

play_sound :: (sound: Sound, volume: float = 1.0) -> Voice, string {
    if !audio.device return .{}, "Open audio before playing a sound.";
    index := clip_index(sound);
    if index < 0 return .{}, "Provide a loaded sound to play.";
    if !valid_volume(volume) return .{}, "Sound volume must be finite and between 0 and 1 inclusive.";
    if last_voice_id == 0xffffffffffffffff return .{}, "No more voice IDs are available.";

    for < i: 0..audio.voices.count-1 retire_if_finished(i);
    clip := audio.clips[index].clip;
    source := SDL_AudioSpec.{.F32, clip.channels, clip.sample_rate};
    stream := SDL_CreateAudioStream(*source, *source);
    bytes := cast(s32) (clip.samples.count * size_of(float32));
    if !stream || !SDL_SetAudioStreamGain(stream, volume) ||
       !SDL_PutAudioStreamData(stream, clip.samples.data, bytes) ||
       !SDL_FlushAudioStream(stream) || !SDL_BindAudioStream(audio.device, stream) {
        error := tprint("Could not play sound (%).", to_string(SDL_GetError()));
        if stream SDL_DestroyAudioStream(stream);
        return .{}, error;
    }

    last_voice_id += 1;
    array_add(*audio.voices, Playing_Sound.{last_voice_id, stream});
    return .{last_voice_id}, "";
}

is_sound_playing :: (voice: Voice) -> bool {
    return playing_index(voice) >= 0;
}

set_sound_volume :: (voice: Voice, volume: float) -> bool {
    if !valid_volume(volume) return false;
    index := playing_index(voice);
    return index >= 0 && SDL_SetAudioStreamGain(audio.voices[index].stream, volume);
}

stop_sound :: (voice: Voice) -> bool {
    index := playing_index(voice);
    if index < 0 return false;
    retire_voice(index);
    return true;
}

close_audio :: () {
    if !audio.device return;
    for voice: audio.voices SDL_DestroyAudioStream(voice.stream);
    array_free(audio.voices);
    SDL_CloseAudioDevice(audio.device);
    for loaded: audio.clips free(loaded.clip.samples.data, audio.clips.allocator);
    array_free(audio.clips);
    audio = .{};
    quit_audio();
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
wave :: #import "mrknlib/wave";

Loaded_Sound :: struct {
    id: u64;
    clip: wave.Clip;
}

Playing_Sound :: struct {
    id: u64;
    stream: *SDL_AudioStream;
}

Audio_State :: struct {
    device: SDL_AudioDeviceID;
    clips: [..] Loaded_Sound;
    voices: [..] Playing_Sound;
}

audio: Audio_State;
last_sound_id: u64;
last_voice_id: u64;

valid_volume :: (volume: float) -> bool {
    return volume >= 0 && volume <= 1;
}

clip_index :: (sound: Sound) -> s64 {
    for loaded, index: audio.clips if loaded.id == sound.id return index;
    return -1;
}

playing_index :: (voice: Voice) -> s64 {
    for active, index: audio.voices {
        if active.id != voice.id continue;
        if retire_if_finished(index) break;
        return index;
    }
    return -1;
}

retire_if_finished :: (index: s64) -> bool {
    if SDL_GetAudioStreamAvailable(audio.voices[index].stream) > 0 return false;
    retire_voice(index);
    return true;
}

retire_voice :: (index: s64) {
    SDL_DestroyAudioStream(audio.voices[index].stream);
    array_unordered_remove_by_index(*audio.voices, index);
}

quit_audio :: () {
    SDL_QuitSubSystem(.AUDIO);
    if !SDL_WasInit(0) SDL_Quit();
}
