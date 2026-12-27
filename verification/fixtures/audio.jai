#import "Basic";
#import "String";
files :: #import "File_Utilities";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
#import,dir "audio_input";
#load "renderer_check.jai";

reject :: (path: string) {
    sound, error := mrknlib.load_sound(path);
    check(!sound.stream.id && !sound.frame_count && !sound.stream.channels && !sound.stream.sample_rate && error.count > 0,
          tprint("expected a load error and zero Sound for %, got % %", path, sound, error));
    print("rejected %\n", error);
}

open_default :: () {
    ok, error := mrknlib.init_audio_device();
    check(ok && !error, tprint("init_audio_device %", error));
    driver := to_string(SDL.SDL_GetCurrentAudioDriver());
    check(driver.count > 0 && driver != "dummy" && driver != "disk", "real Windows playback driver required");
    spec: SDL.SDL_AudioSpec;
    frames: s32;
    check(SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, *frames),
          tprint("default output format %", to_string(SDL.SDL_GetError())));
    print("default output % % % Hz % channels % frames\n", driver, spec.format, spec.freq, spec.channels, frames);
}

load :: (path: string, frames: u32, channels: u32, sample_rate: u32) -> mrknlib.Sound {
    sound, error := mrknlib.load_sound(path);
    check(!error && sound.stream.id != 0 && sound.frame_count == frames && sound.stream.channels == channels &&
          sound.stream.sample_rate == sample_rate, tprint("load % got % %", path, sound, error));
    print("% %\n", path, sound);
    return sound;
}

check_sounds :: (directory: string) {
    open_default();
    mono := load(tprint("%/pcm-mono.wav", directory), 4, 1, 8000);
    reset_temporary_storage();

    ok, reason := mrknlib.init_audio_device();
    check(!ok && reason.count > 0, "duplicate open");
    for name: string.["invalid.wav", "unsupported.wav", "truncated.wav", "missing.wav"] {
        path := tprint("%/%", directory, name);
        check(files.file_exists(path) == (name != "missing.wav"), tprint("unexpected fixture state for %", path));
        reject(path);
    }

    stereo := load(tprint("%/pcm-stereo.wav", directory), 3, 2, 44100);
    check(mrknlib.unload_sound(mono), "mono survived rejected loads");
    check(!mrknlib.unload_sound(mono), "released mono handle");
    mrknlib.close_audio_device();
    mrknlib.close_audio_device();
    check(!SDL.SDL_WasInit(.AUDIO), "audio still active after close");
    check(SDL.SDL_WasInit(.VIDEO) != 0, "closing audio stopped video");
    reject(tprint("%/pcm-mono.wav", directory));

    open_default();
    replacement := load(tprint("%/pcm-stereo.wav", directory), 3, 2, 44100);
    check(!mrknlib.unload_sound(stereo), "stale handle after reopen");
    mrknlib.close_window();
    check(SDL.SDL_WasInit(.AUDIO) != 0, "closing the window stopped audio");
    check(mrknlib.unload_sound(replacement), "release after closing window");
    mrknlib.close_audio_device();
    check(!SDL.SDL_WasInit(.AUDIO | .VIDEO), "audio or video still active after shutdown");
}

missing_output :: () {
    ok, error := mrknlib.init_audio_device();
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
    mrknlib.set_config_flags(.WINDOW_RESIZABLE);
    ok, error := mrknlib.init_window(400, 240, title);
    check(ok && !error, tprint("init_window %", error));
    present(title, tprint("%/before.bmp", directory), before_space);
    missing_output();
    queue_space();
    present(title, tprint("%/after.bmp", directory), after_space);
    check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());

    check(SDL.SDL_ResetHint("SDL_AUDIO_DRIVER"), "restore default driver");
    check_sounds(directory);
    print("PASS optional audio\n");
}
