#import "Basic";
#import "String";
files :: #import "File_Utilities";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
#import,dir "audio_input";

reject :: (path: string) {
    sound, error := mrknlib.load_sound(path);
    check(!sound.id && !sound.frames && !sound.channels && !sound.sample_rate && error.count > 0,
          tprint("expected a load error and zero Sound for %, got % %", path, sound, error));
    print("rejected %\n", error);
}

open_default :: () {
    ok, error := mrknlib.open_audio();
    check(ok && !error, tprint("open_audio %", error));
    driver := to_string(SDL.SDL_GetCurrentAudioDriver());
    check(driver.count > 0 && driver != "dummy" && driver != "disk", "real Windows playback driver required");
    spec: SDL.SDL_AudioSpec;
    frames: s32;
    check(SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, *frames),
          tprint("default output format %", to_string(SDL.SDL_GetError())));
    print("default output % % % Hz % channels % frames\n", driver, spec.format, spec.freq, spec.channels, frames);
}

load :: (path: string, frames: s64, channels: s32, sample_rate: s32) -> mrknlib.Sound {
    sound, error := mrknlib.load_sound(path);
    check(!error && sound.id != 0 && sound.frames == frames && sound.channels == channels &&
          sound.sample_rate == sample_rate, tprint("load % got % %", path, sound, error));
    print("% %\n", path, sound);
    return sound;
}

check_sounds :: (directory: string) {
    open_default();
    mono := load(tprint("%/pcm-mono.wav", directory), 4, 1, 8000);
    reset_temporary_storage();

    ok, reason := mrknlib.open_audio();
    check(!ok && reason.count > 0, "duplicate open");
    for name: string.["invalid.wav", "unsupported.wav", "truncated.wav", "missing.wav"] {
        path := tprint("%/%", directory, name);
        check(files.file_exists(path) == (name != "missing.wav"), tprint("unexpected fixture state for %", path));
        reject(path);
    }

    stereo := load(tprint("%/pcm-stereo.wav", directory), 3, 2, 44100);
    check(mrknlib.release_sound(mono), "mono survived rejected loads");
    check(!mrknlib.release_sound(mono), "released mono handle");
    mrknlib.close_audio();
    mrknlib.close_audio();
    check(!SDL.SDL_WasInit(.AUDIO), "audio still active after close");
    check(SDL.SDL_WasInit(.VIDEO) != 0, "closing audio stopped video");
    reject(tprint("%/pcm-mono.wav", directory));

    open_default();
    replacement := load(tprint("%/pcm-stereo.wav", directory), 3, 2, 44100);
    check(!mrknlib.release_sound(stereo), "stale handle after reopen");
    mrknlib.close_window();
    check(SDL.SDL_WasInit(.AUDIO) != 0, "closing the window stopped audio");
    check(mrknlib.release_sound(replacement), "release after closing window");
    mrknlib.close_audio();
    check(!SDL.SDL_WasInit(.AUDIO | .VIDEO), "audio or video still active after shutdown");
}

missing_output :: () {
    ok, error := mrknlib.open_audio();
    check(!ok && contains(error, "mrknlib-missing") && !SDL.SDL_WasInit(.AUDIO),
          tprint("expected unavailable driver, got %", error));
    print("unavailable %\n", error);
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    check(args.count == 2, "usage: audio.exe FIXTURE_DIRECTORY");
    directory := args[1];
    check(!SDL.SDL_WasInit(.AUDIO), "unexpected audio at startup");
    check(!SDL.SDL_GetHint("SDL_AUDIO_DRIVER"), "start without SDL_AUDIO_DRIVER");
    check(SDL.SDL_SetHint("SDL_AUDIO_DRIVER", "mrknlib-missing"), "select missing driver");
    missing_output();
    reject(tprint("%/pcm-mono.wav", directory));

    check(SDL.SDL_SetHint("SDL_AUDIO_DRIVER", "mrknlib-missing"), "keep output unavailable while drawing");
    check(SDL.SDL_SetHintWithPriority("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0", .OVERRIDE), "disable activation");
    title := sprint("mrknlib audio %", Win.GetCurrentProcessId());
    defer free(title);
    ok, error := mrknlib.open_window(title, 400, 240);
    check(ok && !error, tprint("open_window %", error));
    present(title, tprint("%/before.bmp", directory), before_space);
    missing_output();
    queue_space();
    present(title, tprint("%/after.bmp", directory), after_space);
    info := mrknlib.renderer_info();
    check(begins_with(info, "Vulkan "), tprint("renderer %", info));
    print("%\n", info);

    check(SDL.SDL_ResetHint("SDL_AUDIO_DRIVER"), "restore default driver");
    check_sounds(directory);
    print("PASS optional audio\n");
}
