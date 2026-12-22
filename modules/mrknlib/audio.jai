Sound :: struct {
    id: u64;
    frames: s64;
    channels, sample_rate: s32;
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
    for loaded, index: audio.clips {
        if loaded.id != sound.id continue;
        free(loaded.clip.samples.data, audio.clips.allocator);
        array_unordered_remove_by_index(*audio.clips, index);
        return true;
    }
    return false;
}

close_audio :: () {
    if !audio.device return;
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

Audio_State :: struct {
    device: SDL_AudioDeviceID;
    clips: [..] Loaded_Sound;
}

audio: Audio_State;
last_sound_id: u64;

quit_audio :: () {
    SDL_QuitSubSystem(.AUDIO);
    if !SDL_WasInit(0) SDL_Quit();
}
