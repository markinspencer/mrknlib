AudioStream :: struct {
    id: u64;
    sample_rate: u32;
    sample_size: u32;
    channels: u32;
}

init_audio_device :: () -> bool, string {
    error := open_device();
    return !error, reported(error);
}

close_audio_device :: () {
    if inside_callback() {
        reported(INSIDE_CALLBACK);
        return;
    }
    if !audio.device return;
    close_device(audio.device);
}

is_audio_device_ready :: () -> bool {
    return audio.device != 0;
}

set_master_volume :: (volume: float32) -> bool, string {
    if !audio.device return false, NO_DEVICE;
    if !valid_volume(volume) return false, INVALID_VOLUME;
    mixing.set_volume(audio.mixer, volume);
    return true, "";
}

get_master_volume :: () -> float32 {
    return ifx audio.device then mixing.get_volume(audio.mixer) else 0;
}

#scope_module

NO_DEVICE :: "Call init_audio_device() first.";
INVALID_VOLUME :: "The volume must be a number from 0 to 1.";
INSIDE_CALLBACK :: "An audio callback cannot do this. Call it from your program.";

mixing :: #import "mrknlib/mixer";

Audio_State :: struct {
    device: SDL_AudioDeviceID;
    mixer: *mixing.Mixer;
    tracks: [..] *Track;
    callback_context: #Context;
    temporary_storage: Temporary_Storage;
    temporary_memory: *void;
}

audio: Audio_State;

inside_callback :: () -> bool {
    return context.temporary_storage == *audio.temporary_storage;
}

valid_volume :: (volume: float32) -> bool {
    return volume >= 0 && volume <= 1;
}

live_voice :: (stream: AudioStream, kind := "audio stream") -> *mixing.Voice, error: string {
    if !audio.device return null, NO_DEVICE;
    voice := mixing.find(audio.mixer, stream.id);
    if !voice return null, tprint("Provide a live %. This one is empty or already unloaded.", kind);
    return voice, "";
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";

TEMPORARY_BYTES :: 16384;

open_device :: () -> string {
    if audio.device return "Call close_audio_device() before opening the audio device again.";

    SDL_SetMainReady();
    if !SDL_InitSubSystem(.AUDIO) {
        error := tprint("Could not initialize SDL audio (%).", to_string(SDL_GetError()));
        if !SDL_WasInit(0) SDL_Quit();
        return error;
    }
    device := SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, null);
    if !device || !start_mixing(device) {
        error := tprint("Could not open the default audio device (%).", to_string(SDL_GetError()));
        close_device(device);
        return error;
    }
    audio.device = device;
    return "";
}

start_mixing :: (device: SDL_AudioDeviceID) -> bool {
    format: SDL_AudioSpec;
    period: s32;
    if !SDL_GetAudioDeviceFormat(device, *format, *period) return false;

    push_allocator(context.default_allocator);
    audio.temporary_memory = alloc(TEMPORARY_BYTES);
    set_initial_data(*audio.temporary_storage, TEMPORARY_BYTES, audio.temporary_memory);
    (cast(*Temporary_Storage_Paged_Alloc) *audio.temporary_storage).overflow_allocator = context.default_allocator;
    audio.callback_context.temporary_storage = *audio.temporary_storage;
    audio.mixer = mixing.open(format.freq, period);
    if !audio.mixer return false;
    return SDL_SetAudioPostmixCallback(device, mix_for_device, null);
}

close_device :: (device: SDL_AudioDeviceID) {
    if audio.mixer mixing.halt(audio.mixer);
    if device SDL_CloseAudioDevice(device);
    if audio.mixer mixing.close(audio.mixer);
    free_tracks();
    if audio.temporary_memory {
        reset_temporary_storage(*audio.temporary_storage);
        free(audio.temporary_memory, context.default_allocator);
    }
    audio = .{};
    SDL_QuitSubSystem(.AUDIO);
    if !SDL_WasInit(0) SDL_Quit();
}

mix_for_device :: (user_data: *void, format: *SDL_AudioSpec, buffer: *float32, size: s32) #c_call {
    push_context audio.callback_context {
        reset_temporary_storage();
        mixing.mix(audio.mixer, .{size / size_of(float32), buffer}, format.channels, format.freq);
    }
}
