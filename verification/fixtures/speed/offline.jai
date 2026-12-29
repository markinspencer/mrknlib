#load "common.jai";
#import "Math";

#if RAY {
    #import "ReleaseRaylib";
    bridge :: #library,system "speed62";
    start_voice :: (sound: Sound) #c_call #foreign bridge;
    read_model :: (file: *u8) -> Model #c_call #foreign bridge;
    open_output :: (rate: u32) -> s32 #c_call #foreign bridge;
    mix_output :: (samples: *float32, frames: u32) #c_call #foreign bridge;
    close_output :: () #c_call #foreign bridge;
} else {
    #import "mrknlib";
    M :: #import "mrknlib";
    mixing :: #import "mrknlib/mixer";
    #load "files.jai";
}

RATE :: 44100;
BLOCK :: 512;
TRIALS :: 12;
FONT :: "assets/fonts/noto-sans/NotoSans-Regular.ttf";
FileKind :: enum { png; jpg; wav; ogg; obj; gltf; font; }

measure_load :: (kind: FileKind, path: string) -> s64 {
    #if RAY file := temp_c_string(path);
    letters: [95] s32;
    for * letters it.* = xx (it_index + 32);
    start := ticks();
    if kind == .png || kind == .jpg {
        #if RAY {
            image := LoadImage(file);
            elapsed := ticks() - start;
            defer UnloadImage(image);
            require(IsImageValid(image) && image.width == 512 && image.height == 512, path);
        } else {
            image, error := load_image(path);
            elapsed := ticks() - start;
            defer unload_image(image);
            require(!error && image.width == 512 && image.height == 512, path);
        }
        return elapsed;
    }
    if kind == .wav || kind == .ogg {
        #if RAY {
            wave := LoadWave(file);
            elapsed := ticks() - start;
            defer UnloadWave(wave);
            require(IsWaveValid(wave) && wave.frameCount == RATE * 2 && wave.channels == 2, path);
        } else {
            wave, error := load_wave(path);
            elapsed := ticks() - start;
            defer unload_wave(wave);
            require(!error && wave.frame_count == RATE * 2 && wave.channels == 2, path);
        }
        return elapsed;
    }
    if kind == .font {
        #if RAY {
            size, count: s32;
            bytes := LoadFileData(file, *size);
            require(bytes != null, path);
            defer UnloadFileData(bytes);
            glyphs := LoadFontData(bytes, size, 32, letters.data, 95, FONT_DEFAULT, *count);
            elapsed := ticks() - start;
            defer UnloadFontData(glyphs, count);
            require(glyphs != null && count == 95 && glyphs[33].image.data != null, path);
        } else {
            bytes, error := load_file_data(path);
            require(!error, error);
            defer array_free(bytes);
            glyphs:, error = load_font_data(bytes, 32, letters, .DEFAULT);
            elapsed := ticks() - start;
            defer unload_font_data(glyphs);
            require(!error && glyphs.count == 95 && glyphs[33].image.data.count > 0, tprint("% glyphs % %", path, glyphs.count, error));
        }
        return elapsed;
    }
    #if RAY {
        model := read_model(file);
        elapsed := ticks() - start;
        defer UnloadModel(model);
        require(model.meshCount == 1 && model.meshes[0].triangleCount == 2048, path);
    } else {
        bytes, error := load_file_data(path);
        require(!error, error);
        defer array_free(bytes);
        model: Model;
        if kind == .obj {
            obj: M.Obj_File;
            defer M.close_obj(*obj);
            error = M.open_obj(*obj, bytes, path);
            if !error model, error = M.obj_model(*obj);
        } else {
            gltf: M.Gltf_File;
            defer M.close_gltf(*gltf);
            error = M.open_gltf(*gltf, bytes, path);
            if !error model, error = M.gltf_model(*gltf);
        }
        elapsed := ticks() - start;
        require(!error, error);
        require(model.meshes.count == 1 && model.meshes[0].triangle_count == 2048, path);
        for model.materials unload_material(it);
        array_free(model.materials);
        M.free_parts(*model);
    }
    return elapsed;
}

output :: (rate: int) {
    #if RAY require(open_output(xx rate) != 0, "raylib mixer");
    else {
        M.audio.mixer = mixing.open(rate, BLOCK);
        require(M.audio.mixer != null, "mixer");
        M.audio.device = 1;
    }
}

close_mixer :: () {
    #if RAY close_output();
    else {
        mixing.close(M.audio.mixer);
        M.free_tracks();
        M.audio = .{};
    }
}

mix :: (samples: [] float32, rate: int) {
    #if RAY mix_output(samples.data, xx (samples.count / 2));
    else mixing.mix(M.audio.mixer, samples, 2, rate);
}

mix_sounds :: (count, rate: int, pitch: float32, mode: string) {
    output(RATE);
    defer close_mixer();
    sound_frames :: 48000;
    data := NewArray(sound_frames * 2, float32,, temp);
    for i: 0..sound_frames-1 {
        data[i*2] = xx (0.4 * sin(TAU64 * 441 * i / rate) / count);
        data[i*2+1] = -data[i*2] * 0.5;
    }
    sounds := NewArray(count, Sound,, temp);
    #if RAY {
        wave := Wave.{sound_frames, xx rate, 32, 2, data.data};
        sounds[0] = LoadSoundFromWave(wave);
        for *sound, i: sounds {
            if i sound.* = LoadSoundAlias(sounds[0]);
            require(IsSoundValid(sound.*), "sound");
            SetSoundPitch(sound.*, pitch);
            start_voice(sound.*);
        }
    } else {
        wave := Wave.{sound_frames, xx rate, 32, 2, .{data.count * 4, xx data.data}, .{}};
        error: string;
        sounds[0], error = load_sound_from_wave(wave);
        require(!error, error);
        for *sound, i: sounds {
            if i sound.*, error = load_sound_alias(sounds[0]);
            require(!error, error);
            ok:, error = set_sound_pitch(sound.*, pitch);
            require(ok, error);
            ok, error = play_sound(sound.*);
            require(ok, error);
        }
    }
    buffer: [BLOCK * 2] float32;
    previous: float32;
    crossings := 0;
    for i: 0..35 {
        start := ticks();
        mix(buffer, RATE);
        elapsed := ticks() - start;
        if i < 4 continue;
        peak: float32;
        for j: 0..BLOCK-1 {
            left := buffer[j*2];
            if previous <= 0 && left > 0 crossings += 1;
            previous = left;
            peak = max(peak, left);
            require(abs(buffer[j*2+1] + left * 0.5) < 0.001, "stereo mix");
        }
        #if RAY expected :: 0.275;
        else expected :: 0.4;
        require(abs(peak - expected) < 0.01, tprint("mixed level % for % voices at %", peak, count, mode));
        print("mix,%,%,%,%\n", mode, count, i-4, elapsed);
    }
    require(abs(crossings - 441.0 * pitch * 32 * BLOCK / RATE) < 2, tprint("mixed pitch % crossings at %", crossings, mode));
    #if RAY {
        for 1..count-1 UnloadSoundAlias(sounds[it]);
        UnloadSound(sounds[0]);
    } else for sounds unload_sound(it);
}

read_music :: (path: string, rate: int) -> s64 {
    output(rate);
    defer close_mixer();
    #if RAY {
        SetAudioStreamBufferSizeDefault(xx (rate / 20));
        music := LoadMusicStream(temp_c_string(path));
        require(IsMusicValid(music) && music.stream.sampleRate == rate, path);
        defer UnloadMusicStream(music);
        PlayMusicStream(music);
    } else {
        set_audio_stream_buffer_size_default(rate / 20);
        music, error := load_music_stream(path);
        require(!error && music.stream.sample_rate == rate, path);
        defer unload_music_stream(music);
        ok:, error = play_music_stream(music);
        require(ok, error);
    }
    buffer := NewArray(rate / 10 * 2, float32,, temp);
    elapsed: s64;
    for block: 1..100 {
        start := ticks();
        #if RAY UpdateMusicStream(music);
        else ok, error = update_music_stream(music);
        elapsed += ticks() - start;
        #if !RAY require(ok, error);
        mix(buffer, rate);
        peak: float32;
        for buffer peak = max(peak, abs(it));
        if !(peak > 0.001 && peak < 2) require(false, tprint("% block % peak %", path, block, peak));
    }
    return elapsed;
}

main :: () {
    args := get_command_line_arguments();
    defer free(args.data);
    require(args.count == 3, "offline INPUT_FOLDER make|time|extra");
    folder := args[1];
    #if RAY SetTraceLogLevel(xx LOG_WARNING);
    else if args[2] == "make" {
        make_files(folder);
        return;
    }
    extra := args[2] == "extra";
    require(Win.QueryPerformanceFrequency(*frequency) != 0, "performance counter");
    print("frequency,%\n", frequency);
    names := string.["pattern.png", "pattern.jpg", "seconds.wav", "seconds.ogg", "grid.obj", "grid.gltf", FONT];
    for name, i: names {
        kind := cast(FileKind) i;
        #if RAY if extra != (kind == .jpg) continue;
        reset_temporary_storage();
        path := ifx kind == .font then FONT else tprint("%/%", folder, name);
        for sample: 0..TRIALS {
            elapsed := measure_load(kind, path);
            if sample print("load,%,1,%,%\n", kind, sample-1, elapsed);
        }
    }
    if !extra for count: int.[1, 8, 64, 400] {
        reset_temporary_storage();
        mix_sounds(count, RATE, 1, "native");
        mix_sounds(count, 22050, 1, "resample");
        mix_sounds(count, RATE, 1.5, "pitch");
    }
    for ext: string.["wav", "ogg", "mp3", "flac", "qoa", "xm", "mod"] {
        #if RAY if extra != (ext == "flac") continue;
        for sample: 0..3 {
            reset_temporary_storage();
            song := ext == "xm" || ext == "mod";
            path := tprint("%/%.%", folder, ifx song then "song" else "seconds", ext);
            elapsed := read_music(path, ifx song then 48000 else RATE);
            if sample print("music,%,10,%,%\n", ext, sample-1, elapsed);
        }
    }
    print("PASS\n");
}
