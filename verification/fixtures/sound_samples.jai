#import "Basic";
#import "File";
#import "mrknlib";
SDL :: #import "Extensions/SDL3";
Temporary :: #import "Extensions/File";
Win :: #import "Windows";

FRAMES :: 44100;
CHANGED_FRAMES :: 22050;
MOST_WAIT_MS :: 5000;

Run :: struct {
    level: [2] s16;
    count: s64;
}

LOUD_LEFT :: s16.[8192, 0];
QUIET_RIGHT :: s16.[0, 4096];
SILENCE :: s16.[0, 0];

folder: Temporary.Temp_Dir;

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    close_audio_device();
    Temporary.remove_temp_dir(*folder);
    exit(1);
}

open_disk :: (path: string) {
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DRIVER", "disk", .OVERRIDE);
    SDL.SDL_SetHintWithPriority("SDL_AUDIO_DISK_OUTPUT_FILE", temp_c_string(path), .OVERRIDE);
    opened, error := init_audio_device();
    require(opened, error);
    driver := to_string(SDL.SDL_GetCurrentAudioDriver());
    require(driver == "disk", "the sound goes to % instead of a file", driver);
    spec: SDL.SDL_AudioSpec;
    known := SDL.SDL_GetAudioDeviceFormat(SDL.SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, *spec, null);
    require(known && spec.format == .S16LE && spec.freq == 44100 && spec.channels == 2, "the file has the format %", spec);
}

wait_until_silent :: (sound: Sound) {
    deadline := Win.GetTickCount64() + MOST_WAIT_MS;
    while is_sound_playing(sound) {
        require(Win.GetTickCount64() < deadline, "the sound did not finish");
        sleep_milliseconds(5);
    }
}

play :: (sound: Sound) {
    ok, error := play_sound(sound);
    require(ok, error);
}

expect_refused :: (label: string, sound: Sound, data: [] u8, frame_count: s64) {
    ok, error := update_sound(sound, data, frame_count);
    require(!ok && error, "% replaced samples", label);
    print("Refused %: %\n", label, error);
}

is_level :: (frame: [2] s16, level: [2] s16) -> bool {
    return frame[0] == level[0] && frame[1] == level[1];
}

audible_runs :: (path: string) -> [..] Run {
    bytes, ok := read_entire_file(path);
    require(ok, "there is no recorded sound");
    FRAME_SIZE :: size_of([2] s16);
    frames := [][2] s16.{bytes.count / FRAME_SIZE, xx bytes.data};
    runs: [..] Run;
    previous := SILENCE;
    for frames {
        if !is_level(it, SILENCE) {
            if !is_level(it, previous) array_add(*runs, .{level = it});
            runs[runs.count - 1].count += 1;
        }
        previous = it;
    }
    return runs;
}

check_output :: (path: string) {
    runs := audible_runs(path);
    for runs print("% % for % frames\n", it.level[0], it.level[1], it.count);
    require(runs.count == 4, "% parts are audible instead of 4", runs.count);
    require(is_level(runs[0].level, LOUD_LEFT) && runs[0].count == FRAMES, "the wave does not play as a sound");
    require(is_level(runs[1].level, LOUD_LEFT) && runs[1].count < FRAMES, "new samples do not stop the sound");
    require(is_level(runs[2].level, QUIET_RIGHT) && runs[2].count == CHANGED_FRAMES, "the alias does not play the new samples");
    require(is_level(runs[3].level, LOUD_LEFT) && runs[3].count == FRAMES - CHANGED_FRAMES, "the other samples changed too");
}

main :: () {
    failure: Temporary.Fs_Failure;
    folder, failure = Temporary.make_temp_dir("mrknlib-sounds-");
    require(!Temporary.failed(failure), "the fixture could not make a folder");
    set_trace_log_level(.NONE);

    frames: [FRAMES][2] s16;
    for * frames it.* = LOUD_LEFT;
    wave := Wave.{frame_count = FRAMES, sample_rate = 44100, sample_size = 16, channels = 2, data = .{size_of(type_of(frames)), xx frames.data}};
    _, closed := load_sound_from_wave(wave);
    require(closed.count > 0, "a wave became a sound without a device");

    path := tprint("%/output.raw", folder.path);
    open_disk(path);
    sound, error := load_sound_from_wave(wave);
    require(!error && sound.frame_count == FRAMES && sound.stream.sample_rate == 44100, "the wave gives % and \"%\"", sound, error);
    require(sound.stream.channels == 2 && sound.stream.sample_size == 32, "the sound has the format %", sound.stream);
    _, empty := load_sound_from_wave(.{});
    require(empty.count > 0, "an empty wave became a sound");
    for * frames it.* = SILENCE;
    play(sound);
    wait_until_silent(sound);
    sleep_milliseconds(100);

    alias, alias_error := load_sound_alias(sound);
    require(!alias_error, alias_error);
    changed: [CHANGED_FRAMES][2] float32;
    for * changed it.*[1] = 0.125;
    bytes := [] u8.{size_of(type_of(changed)), xx changed.data};
    expect_refused("too many frames", sound, bytes, FRAMES + 1);
    expect_refused("a short list", sound, bytes, CHANGED_FRAMES + 1);
    expect_refused("a negative number of frames", sound, bytes, -1);
    expect_refused("an empty sound", .{}, bytes, CHANGED_FRAMES);

    play(sound);
    sleep_milliseconds(200);
    ok, update_error := update_sound(sound, bytes, CHANGED_FRAMES);
    require(ok && !is_sound_playing(sound), "new samples give \"%\" and the sound goes on", update_error);
    sleep_milliseconds(100);
    play(alias);
    wait_until_silent(alias);
    sleep_milliseconds(100);
    close_audio_device();
    check_output(path);
    Temporary.remove_temp_dir(*folder);
    print("PASS sound samples\n");
}
