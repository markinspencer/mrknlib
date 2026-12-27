#import "Basic";
#import "String";
#import,dir "audio_input";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";
#load "renderer_check.jai";

open_disk :: (path: string) {
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "disk", .OVERRIDE), "select disk output");
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_TIMESCALE", "1", .OVERRIDE), "use normal disk rate");
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_OUTPUT_FILE", temp_c_string(path), .OVERRIDE), path);
    ok, error := mrknlib.init_audio_device();
    check(ok && !error, tprint("init_audio_device %", error));
    driver := to_string(SDL.SDL_GetCurrentAudioDriver());
    check(driver == "disk", "refusing to play on a physical device");
    spec: SDL.SDL_AudioSpec;
    frames: s32;
    check(SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, *frames), "device format");
    print("output % % % Hz % channels % frames\n", driver, spec.format, spec.freq, spec.channels, frames);
    check(spec.format == .S16LE && spec.freq == 44100 && spec.channels == 2 && frames == 1024,
          "expected 44100 Hz stereo S16LE with 1024 frames per buffer");
}

written_frames :: (path: string) -> u64 {
    info: SDL.SDL_PathInfo;
    check(SDL.SDL_GetPathInfo(temp_c_string(path), *info), path);
    check(info.size <= 4 * 1024 * 1024, "unexpectedly large audio capture");
    return info.size / 4;
}

capture_phase :: (path: string, label: string) {
    start := written_frames(path);
    print("% frames=%\n", label, start);
    deadline := Win.GetTickCount64() + 5000;
    while written_frames(path) < start + 8192 {
        check(Win.GetTickCount64() < deadline, tprint("no output during %", label));
        sleep_milliseconds(5);
    }
}

load :: (directory: string, name: string) -> mrknlib.Sound {
    sound, error := mrknlib.load_sound(tprint("%/%", directory, name));
    check(sound.stream.id != 0 && !error, tprint("load % %", name, error));
    return sound;
}

play :: (sound: mrknlib.Sound) {
    ok, error := mrknlib.play_sound(sound);
    check(ok && !error && mrknlib.is_sound_playing(sound), tprint("play_sound %", error));
}

check_released :: (sound: mrknlib.Sound) {
    check(!mrknlib.is_sound_valid(sound) && !mrknlib.is_sound_playing(sound) && !mrknlib.set_sound_volume(sound, 0) &&
          !mrknlib.stop_sound(sound) && !mrknlib.play_sound(sound), tprint("released sound %", sound));
}

check_overlap :: (directory: string, title: string, path: string) -> [3] mrknlib.Sound {
    open_disk(path);
    left := load(directory, "left.wav");
    right_file := load(directory, "right.wav");
    right, alias_error := mrknlib.load_sound_alias(right_file);
    check(right.stream.id != 0 && right.stream.id != right_file.stream.id && !alias_error, alias_error);
    capture_phase(path, "initial silence");

    play(left);
    capture_phase(path, "left");
    play(right);
    check(!mrknlib.is_sound_playing(right_file), "an alias plays without its source");
    check(mrknlib.unload_sound(right_file), "release the source of a playing alias");
    accepted, reason := mrknlib.play_sound(right_file);
    check(!accepted && reason.count > 0, "replay released sound");
    capture_phase(path, "both");

    if title {
        check(mrknlib.is_sound_playing(left) && mrknlib.is_sound_playing(right), "both sounds before input");
        print("mix.raw before-input frames=%\n", written_frames(path));
        present(title, tprint("%/before.bmp", directory), before_space);
        capture_phase(path, "between frames");
        queue_space();
        present(title, tprint("%/after.bmp", directory), after_space);
        print("mix.raw after-input frames=%\n", written_frames(path));
        check(mrknlib.is_sound_playing(left) && mrknlib.is_sound_playing(right), "both sounds after input");
        check_renderer(DRAWING_RENDERER, mrknlib.renderer_info());
        capture_phase(path, "both after input");
    }

    check(mrknlib.set_sound_volume(left, 0.5), "halve left");
    capture_phase(path, "half left");
    check(mrknlib.set_sound_volume(right, 0.25), "quarter right");
    capture_phase(path, "half left and quarter right");
    check(mrknlib.stop_sound(left), "stop left");
    check(!mrknlib.is_sound_playing(left), "left still plays after stop");
    capture_phase(path, "quarter right");
    check(mrknlib.set_sound_volume(right, 0), "mute right");
    capture_phase(path, "muted");
    check(mrknlib.set_sound_volume(right, 0.25), "restore right");
    capture_phase(path, "quarter right again");
    check(mrknlib.stop_sound(right), "stop right");
    check(!mrknlib.is_sound_playing(right), "right still plays after stop");
    capture_phase(path, "stopped");

    check(mrknlib.set_sound_volume(left, 1), "restore left");
    play(left);
    check(!mrknlib.is_sound_playing(right), "playing left restarted right");
    capture_phase(path, "left before shutdown");
    check(mrknlib.is_sound_playing(left), "close while left plays");
    mrknlib.close_audio_device();
    check(!SDL.SDL_WasInit(.AUDIO), "shutdown while left plays");
    check_released(left);
    return .[left, right, right_file];
}

check_reopen :: (directory: string, path: string, stale: [3] mrknlib.Sound) {
    open_disk(path);
    capture_phase(path, "reopened silence");
    mono := load(directory, "mono.wav");
    current, alias_error := mrknlib.load_sound_alias(mono);
    check(!alias_error, alias_error);
    play(current);
    for stale check_released(it);
    check(mrknlib.unload_sound(mono), "release the source of the mono alias");
    deadline := Win.GetTickCount64() + 5000;
    while mrknlib.is_sound_playing(current) {
        check(Win.GetTickCount64() < deadline, "mono did not finish");
        sleep_milliseconds(5);
    }
    check(mrknlib.is_sound_valid(current) && mrknlib.unload_sound_alias(current), "release the finished alias");
    check_released(current);
    capture_phase(path, "mono finished");
    mrknlib.close_audio_device();
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    audio_only := args.count == 3 && args[2] == "--audio-only";
    check(args.count == 2 || audio_only, "usage: playback.exe FIXTURE_DIRECTORY [--audio-only]");
    directory := args[1];
    for name: string.["mix.raw", "reopen.raw", "before.bmp", "after.bmp"] {
        path := tprint("%/%", directory, name);
        check(!SDL.SDL_GetPathInfo(temp_c_string(path), null), tprint("capture already exists %", path));
    }

    title: string;
    if !audio_only {
        check(SDL.SDL_SetHintWithPriority("SDL_WINDOW_ACTIVATE_WHEN_SHOWN", "0", .OVERRIDE), "disable activation");
        title = tprint("mrknlib playback %", Win.GetCurrentProcessId());
        mrknlib.set_config_flags(.WINDOW_RESIZABLE);
        ok, error := mrknlib.init_window(400, 240, title);
        check(ok && !error, tprint("init_window %", error));
    }
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "mrknlib-missing", .OVERRIDE), "select missing driver");
    opened, error := mrknlib.init_audio_device();
    check(!opened && contains(error, "mrknlib-missing") && !SDL.SDL_WasInit(.AUDIO), "expected missing driver");
    print("unavailable %\n", error);

    mix := tprint("%/mix.raw", directory);
    stale := check_overlap(directory, title, mix);
    final_frames := written_frames(mix);
    check_reopen(directory, tprint("%/reopen.raw", directory), stale);
    check(written_frames(mix) == final_frames, "old output continued after close");
    if title mrknlib.close_window();
    check(!SDL.SDL_WasInit(.AUDIO | .VIDEO), "audio or video still active");
    print("PASS playback controls\n");
}
