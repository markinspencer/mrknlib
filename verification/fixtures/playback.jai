#import "Basic";
#import "String";
#import,dir "audio_input";
Win :: #import "Windows";
SDL :: #import "Extensions/SDL3";
mrknlib :: #import "mrknlib";

open_disk :: (path: string) {
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "disk", .OVERRIDE), "select disk output");
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_TIMESCALE", "1", .OVERRIDE), "use normal disk rate");
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_OUTPUT_FILE", temp_c_string(path), .OVERRIDE), path);
    ok, error := mrknlib.open_audio();
    check(ok && !error, tprint("open_audio %", error));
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
    check(sound.id != 0 && !error, tprint("load % %", name, error));
    return sound;
}

play :: (clip: mrknlib.Sound) -> mrknlib.Voice {
    voice, error := mrknlib.play_sound(clip);
    check(voice.id != 0 && !error && mrknlib.is_sound_playing(voice), tprint("play_sound %", error));
    return voice;
}

check_inactive :: (voice: mrknlib.Voice) {
    check(!mrknlib.is_sound_playing(voice) && !mrknlib.set_sound_volume(voice, 0) &&
          !mrknlib.stop_sound(voice), tprint("inactive voice %", voice));
}

check_overlap :: (directory: string, title: string, path: string) -> [3] mrknlib.Voice {
    open_disk(path);
    left := load(directory, "left.wav");
    right := load(directory, "right.wav");
    capture_phase(path, "initial silence");

    a := play(left);
    capture_phase(path, "left");
    b := play(right);
    check(mrknlib.release_sound(right), "release right during playback");
    rejected, reason := mrknlib.play_sound(right);
    check(!rejected.id && reason.count > 0, "replay released sound");
    capture_phase(path, "both");

    if title {
        check(mrknlib.is_sound_playing(a) && mrknlib.is_sound_playing(b), "both voices before input");
        print("mix.raw before-input frames=%\n", written_frames(path));
        present(title, tprint("%/before.bmp", directory), before_space);
        capture_phase(path, "between frames");
        queue_space();
        present(title, tprint("%/after.bmp", directory), after_space);
        print("mix.raw after-input frames=%\n", written_frames(path));
        check(mrknlib.is_sound_playing(a) && mrknlib.is_sound_playing(b), "both voices after input");
        info := mrknlib.renderer_info();
        check(begins_with(info, "Vulkan "), tprint("renderer %", info));
        print("%\n", info);
        capture_phase(path, "both after input");
    }

    check(mrknlib.set_sound_volume(a, 0.5), "halve left");
    capture_phase(path, "half left");
    check(mrknlib.set_sound_volume(b, 0.25), "quarter right");
    capture_phase(path, "half left and quarter right");
    check(mrknlib.stop_sound(a), "stop left");
    check_inactive(a);
    capture_phase(path, "quarter right");
    check(mrknlib.set_sound_volume(b, 0), "mute right");
    capture_phase(path, "muted");
    check(mrknlib.set_sound_volume(b, 0.25), "restore right");
    capture_phase(path, "quarter right again");
    check(mrknlib.stop_sound(b), "stop right");
    check_inactive(b);
    capture_phase(path, "stopped");

    active := play(left);
    check_inactive(a);
    check_inactive(b);
    capture_phase(path, "left before shutdown");
    check(mrknlib.is_sound_playing(active), "close with active voice");
    mrknlib.close_audio();
    check(!SDL.SDL_WasInit(.AUDIO), "shutdown with active voice");
    check_inactive(active);
    return .[a, b, active];
}

check_reopen :: (directory: string, path: string, stale: [3] mrknlib.Voice) {
    open_disk(path);
    capture_phase(path, "reopened silence");
    mono := load(directory, "mono.wav");
    current := play(mono);
    for stale check_inactive(it);
    check(mrknlib.release_sound(mono), "release mono during playback");
    deadline := Win.GetTickCount64() + 5000;
    while mrknlib.is_sound_playing(current) {
        check(Win.GetTickCount64() < deadline, "mono did not finish");
        sleep_milliseconds(5);
    }
    check_inactive(current);
    capture_phase(path, "mono finished");
    mrknlib.close_audio();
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
        ok, error := mrknlib.open_window(title, 400, 240);
        check(ok && !error, tprint("open_window %", error));
    }
    check(SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "mrknlib-missing", .OVERRIDE), "select missing driver");
    opened, error := mrknlib.open_audio();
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
