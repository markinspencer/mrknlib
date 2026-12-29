#import "Basic"()(MEMORY_DEBUGGER = true);
#import "File";
#load "audio_steps.jai";
#load "module_songs.jai";

SECONDS_FRAMES :: 2 * RATE;
BUFFER :: 3000;
LOSSY :: 0.01;
ROUNDED :: 1.0 / 32768;

Tone :: struct {
    frequency, height: float64;
}

TONES :: Tone.[.{441, 0.5}, .{700, 0.25}, .{882, 0.4}, .{300, 0.3}];

tone :: (frame: s64, side: s64) -> float64 {
    second := frame / RATE % 2;
    place := cast(float64) (frame % RATE) / RATE;
    chosen := TONES[second * 2 + side];
    return chosen.height * sin(PI64 * place) * sin(TAU64 * chosen.frequency * place);
}

tone_wave :: (channels := 2) -> Wave {
    samples := NewArray(SECONDS_FRAMES * channels, s16,, temp);
    for * samples {
        side := it_index % channels;
        it.* = cast(s16) (ifx side < 2 then floor(tone(it_index / channels, side) * 32768 + 0.5) else 0);
    }
    return wave_of(samples, channels);
}

hear :: (music: Music, blocks: s64) -> [] Frame {
    heard := NewArray(blocks * BLOCK, Frame,, temp);
    for 0..blocks - 1 {
        accept(#code update_music_stream(music));
        memcpy(*heard[it * BLOCK], listen(BLOCK).data, BLOCK * size_of(Frame));
    }
    return heard;
}

expect_tones :: (label: string, heard: [] Frame, first: s64, tolerance: float64) {
    expect_sides(label, heard, tolerance, #code tone(first + index, 0), #code tone(first + index, 1));
}

require_time :: (label: string, music: Music, frame: s64) {
    played := get_music_time_played(music) * cast(float64) music.stream.sample_rate;
    require(abs(played - frame) < 0.1, "%: frame % was played instead of %", label, played, frame);
}

require_state :: (label: string, music: Music, playing: bool, frame: s64) {
    require(is_music_stream_playing(music) == playing, "%: the music plays is %", label, !playing);
    require_time(label, music, frame);
}

check_seconds :: (name: string, music: Music, tolerance: float64) {
    require(music.frame_count == SECONDS_FRAMES && music.stream.sample_rate == RATE && music.stream.channels == 2 && music.looping,
        "% has the shape %", name, music);
    require(is_music_valid(music) && get_music_time_length(music) == 2, "% lasts % seconds", name, get_music_time_length(music));
    require_state("before the start", music, false, 0);
    accept(#code update_music_stream(music));
    expect_silence("music before its start");

    accept(#code play_music_stream(music));
    LOOP_BLOCKS :: 2 * SECONDS_FRAMES / BLOCK + 10;
    expect_tones(tprint("% in three passes", name), hear(music, LOOP_BLOCKS), 0, tolerance);
    heard := LOOP_BLOCKS * BLOCK;
    require_state("in the third pass", music, true, heard % SECONDS_FRAMES);
    accept(#code play_music_stream(music));
    expect_tones("music that is played while it plays", hear(music, 3), heard, tolerance);
    heard += 3 * BLOCK;

    accept(#code pause_music_stream(music));
    hear(music, 1);
    heard += FADE;
    for hear(music, 5) require(it[0] == 0 && it[1] == 0, "paused music gives % %", it[0], it[1]);
    require_state("during a pause", music, false, heard % SECONDS_FRAMES);
    accept(#code resume_music_stream(music));
    hear(music, 1);
    heard += BLOCK;
    expect_tones("music after a pause", hear(music, 20), heard, tolerance);

    FRAMES :: s64.[RATE + RATE / 4, 1, 70001, 0, 5120, SECONDS_FRAMES - 1];
    for frame: FRAMES {
        accept(#code seek_music_stream(music, cast(float32) (cast(float64) frame / RATE)));
        require_state("right after a jump", music, true, frame);
        expect_tones(tprint("% from frame %", name, frame), hear(music, 8), frame, tolerance);
        require_time("after a jump", music, (frame + 8 * BLOCK) % SECONDS_FRAMES);
    }
    accept(#code pause_music_stream(music));
    accept(#code seek_music_stream(music, 0.5));
    expect_silence("a jump during a pause");
    require_state("a jump during a pause", music, false, RATE / 2);
    accept(#code resume_music_stream(music));
    expect_tones("music after a jump during a pause", hear(music, 8), RATE / 2, tolerance);

    accept(#code stop_music_stream(music));
    require_state("after a stop", music, false, 0);
    expect_silence("stopped music");
    accept(#code seek_music_stream(music, 1.5));
    require_state("a jump before the start", music, false, RATE * 3 / 2);
    accept(#code play_music_stream(music));
    expect_tones("music that starts in the middle", hear(music, 8), RATE * 3 / 2, tolerance);
    accept(#code stop_music_stream(music));
    accept(#code play_music_stream(music));
    expect_tones("music after a stop", hear(music, 8), 0, tolerance);

    refuse(#code seek_music_stream(music, 2.001), "2 seconds");
    refuse(#code seek_music_stream(music, -0.001), "from 0");
    refuse(#code seek_music_stream(music, FLOAT32_NAN));
    expect_tones("music after a wrong jump", hear(music, 2), 8 * BLOCK, tolerance);
    accept(#code seek_music_stream(music, 2));
    require_state("at the end", music, true, SECONDS_FRAMES);
    expect_tones("music from its end", hear(music, 8), 0, tolerance);
}

check_formats :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);

    Case :: struct { type: string; bytes: [] u8; tolerance: float64; }
    wave := tone_wave();
    QOA_STEP :: 0.003;
    cases := Case.[
        .{".wav", encoded(wave, "seconds.wav"), ROUNDED},
        .{".qoa", encoded(wave, "seconds.qoa"), QOA_STEP},
        .{".flac", tone_file("seconds.flac"), ROUNDED},
        .{".mp3", tone_file("seconds.mp3"), LOSSY},
        .{".ogg", tone_file("seconds.ogg"), LOSSY}
    ];
    for cases {
        mark := get_temporary_storage_mark();
        music := music_of(it.type, it.bytes);
        check_seconds(it.type, music, it.tolerance);
        accept(#code unload_music_stream(music));
        expect_silence("released music");
        check_released(music);
        set_temporary_storage_mark(mark);
        print("Two seconds as %\n", it.type);
    }
}

music_of :: (type: string, bytes: [] u8) -> Music {
    music, error := load_music_stream_from_memory(type, bytes);
    require(!error, "%: %", type, error);
    return music;
}

music_of :: (wave: Wave) -> Music {
    return music_of("wav", encoded(wave, "music.wav"));
}

check_ends :: () {
    open_in_steps();
    defer close_in_steps();
    Case :: struct { frames, buffer: s64; }
    for test: Case.[.{4410, 3000}, .{6000, 3000}, .{6000, 2000}, .{3000, 9000}, .{1, 3000}] {
        set_audio_stream_buffer_size_default(test.buffer);
        label := tprint("% frames without a loop", test.frames);
        wave := tone_wave();
        wave.frame_count = cast(u32) test.frames;
        wave.data = array_view(wave.data, (SECONDS_FRAMES / 4) * size_of([2] s16), test.frames * size_of([2] s16));
        music := music_of(wave);
        music.looping = false;
        for 1..2 {
            accept(#code play_music_stream(music));
            heard := 0;
            while heard < test.frames + 4 * BLOCK {
                expect_sides(label, hear(music, 1), ROUNDED,
                    #code ifx heard + index < test.frames then tone(SECONDS_FRAMES / 4 + heard + index, 0) else 0,
                    #code ifx heard + index < test.frames then tone(SECONDS_FRAMES / 4 + heard + index, 1) else 0);
                heard += BLOCK;
                plays := heard < test.frames;
                require_state(label, music, plays, ifx plays then heard else 0);
            }
        }
        accept(#code play_music_stream(music));
        accept(#code seek_music_stream(music, get_music_time_length(music)));
        hear(music, 1);
        require_state("a jump to the end without a loop", music, false, 0);
        accept(#code unload_music_stream(music));
    }

    set_audio_stream_buffer_size_default(BUFFER);
    music := music_of(tone_wave());
    accept(#code play_music_stream(music));
    accept(#code seek_music_stream(music, 1.5));
    hear(music, 10);
    once := music;
    once.looping = false;
    hear(once, RATE / 2 / BLOCK - 11);
    require(is_music_stream_playing(music), "the last pass ends early");
    hear(once, 3);
    require_state("the last pass", music, false, 0);
    accept(#code unload_music_stream(once));
    check_released(music);
    print("Ends\n");
}

Song_File :: struct {
    type: string;
    bytes: [] u8;
}

files_of_all_formats :: () -> [] Song_File {
    song := song_in_two_parts();
    files := Song_File.[
        .{"wav", encoded(tone_wave(), "seconds.wav")},
        .{"qoa", encoded(tone_wave(), "seconds.qoa")},
        .{"flac", tone_file("seconds.flac")},
        .{"mp3", tone_file("seconds.mp3")},
        .{"ogg", tone_file("seconds.ogg")},
        .{"xm", xm_file(song)},
        .{"mod", mod_file(song, "M.K.")}
    ];
    return array_copy(files,, temp);
}

is_silent :: (heard: [] Frame) -> bool {
    for heard if abs(it[0]) > LOSSY || abs(it[1]) > LOSSY return false;
    return true;
}

check_ends_without_updates :: () {
    open_in_steps();
    defer close_in_steps();
    for file: files_of_all_formats() for pitch: float32.[1, 1.5] {
        set_audio_stream_buffer_size_default(BUFFER);
        measured := music_of(file.type, file.bytes);
        accept(#code unload_music_stream(measured));
        require(measured.frame_count % 2 == 0, "% has an odd number of frames", file.type);
        set_audio_stream_buffer_size_default(measured.frame_count / 2);
        music := music_of(file.type, file.bytes);
        accept(#code set_music_pitch(music, pitch));
        once := music;
        once.looping = false;
        label := tprint("% at pitch % that ends with its buffer", file.type, pitch);
        frames := cast(s64) (measured.frame_count * cast(float64) RATE / (pitch * music.stream.sample_rate));
        blocks := frames / BLOCK + 3;

        first_pass: [] Frame;
        for 1..2 {
            accept(#code play_music_stream(once));
            heard := hear(once, 1);
            require(!is_silent(heard), "%: pass % starts with silence", label, it);
            if it == 1 first_pass = heard;
            else for heard require_frame(label, it, it_index, first_pass[it_index][0], first_pass[it_index][1], EXACT);
            listen((blocks - 1) * BLOCK);
            for copy: Music.[music, once] require_state(label, copy, false, 0);
        }

        for next: Music.[music, once] {
            accept(#code play_music_stream(music));
            accept(#code update_music_stream(music));
            listen(blocks * BLOCK);
            for copy: Music.[once, music] require_state(tprint("%, with a loop", label), copy, true, measured.frame_count);
            is_heard := !is_silent(hear(next, 4));
            require(is_heard == next.looping && is_music_stream_playing(next) == next.looping, "%: looping is % and a second pass %", label, next.looping, is_heard);
            accept(#code stop_music_stream(music));
        }
        accept(#code unload_music_stream(music));
    }
    print("Ends without updates\n");
}

check_jump_to_the_length :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    ABOVE_256_SECONDS :: 256 * RATE;
    for extra: 0..12 {
        mark := get_temporary_storage_mark();
        frames := ABOVE_256_SECONDS + extra;
        samples := NewArray(frames, u8,, temp);
        memset(samples.data, 192, frames);
        samples[0] = 64;
        bytes := encoded(.{frame_count = cast(u32) frames, sample_rate = RATE, sample_size = 8, channels = 1, data = samples}, "long.wav");
        music := music_of("wav", bytes);
        label := tprint("a jump to the length of % frames", frames);
        for looping: bool.[true, false] {
            music.looping = looping;
            accept(#code play_music_stream(music));
            accept(#code seek_music_stream(music, get_music_time_length(music)));
            require(get_music_time_played(music) == get_music_time_length(music), "%: the time is %", label, get_music_time_played(music));
            heard := hear(music, 1);
            if looping expect(label, heard, EXACT, #code ifx index then 0.5 else -0.5);
            else expect(label, heard, EXACT, #code 0.0);
        }
        require_state(label, music, false, 0);
        accept(#code unload_music_stream(music));
        set_temporary_storage_mark(mark);
    }
    print("Jumps to the length\n");
}

check_late_updates :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    music := music_of(tone_wave());
    accept(#code play_music_stream(music));
    expect_silence("music before its first update");
    expect_tones("music before a missed update", hear(music, 1), 0, ROUNDED);
    ready := 2 * BUFFER;
    heard := BLOCK;
    while heard + BLOCK <= ready {
        expect_tones("music in its buffers", listen(BLOCK), heard, ROUNDED);
        heard += BLOCK;
    }
    expect_sides("music whose buffers run out", listen(BLOCK), ROUNDED,
        #code ifx heard + index < ready then tone(heard + index, 0) else 0,
        #code ifx heard + index < ready then tone(heard + index, 1) else 0);
    expect_silence("music without updates", BLOCK * 20);
    require_state("music without updates", music, true, ready);
    expect_tones("music after missed updates", hear(music, 30), ready, ROUNDED);
    accept(#code unload_music_stream(music));
    print("Late updates\n");
}

halve_left :: (buffer_data: *void, frames: u32, user_data: *void) {
    samples := cast(*Frame) buffer_data;
    for 0..cast(s64) frames - 1 samples[it][0] /= 2;
}

check_settings :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    music := music_of(tone_wave());
    accept(#code set_music_volume(music, 0.5));
    accept(#code set_music_pan(music, -1));
    accept(#code play_music_stream(music));
    expect_sides("quiet music on the left", hear(music, 10), ROUNDED, #code tone(index, 0) / 2, #code 0.0);
    accept(#code set_music_volume(music, 1));
    accept(#code set_music_pan(music, 0));

    accept(#code stop_music_stream(music));
    accept(#code attach_audio_stream_processor(music.stream, halve_left));
    accept(#code play_music_stream(music));
    expect_sides("music with a processor", hear(music, 10), ROUNDED, #code tone(index, 0) / 2, #code tone(index, 1));
    accept(#code detach_audio_stream_processor(music.stream, halve_left));

    accept(#code set_music_pitch(music, 2));
    accept(#code seek_music_stream(music, 1.75));
    hear(music, 1);
    first := RATE * 7 / 4 + BLOCK * 2;
    BLOCKS :: 40;
    expect_sides("music with pitch 2 across a loop", hear(music, BLOCKS), FILTERED,
        #code tone(first + index * 2, 0), #code tone(first + index * 2, 1));
    require_time("music with pitch 2", music, (first + BLOCKS * BLOCK * 2) % SECONDS_FRAMES);
    refuse(#code set_music_volume(music, 2));
    refuse(#code set_music_pitch(music, 0));
    refuse(#code set_music_pan(music, FLOAT32_NAN));

    accept(#code set_music_pitch(music, 1.5));
    accept(#code seek_music_stream(music, 1.75));
    music.looping = false;
    blocks := cast(s64) (RATE / 4 / 1.5 / BLOCK);
    hear(music, blocks);
    require(is_music_stream_playing(music), "music with pitch 1.5 ends early");
    hear(music, 3);
    require_state("music with pitch 1.5 after its end", music, false, 0);
    accept(#code unload_music_stream(music));
    print("Volume, side and pitch\n");
}

check_short_loops :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    for frames: s64.[1, 7, BUFFER, BUFFER + 1] {
        samples := NewArray(frames, s16,, temp);
        for * samples it.* = cast(s16) (100 + it_index);
        music := music_of(wave_of(samples));
        accept(#code play_music_stream(music));
        heard := 0;
        for 1..15 {
            expect(tprint("a loop of % frames", frames), hear(music, 1), EXACT, #code (100 + (heard + index) % frames) / 32768.0);
            heard += BLOCK;
            require_time("a short loop", music, heard % frames);
        }
        bytes := live_bytes();
        for 1..100 {
            mark := get_temporary_storage_mark();
            hear(music, 1);
            set_temporary_storage_mark(mark);
        }
        require(live_bytes() == bytes, "a loop of % frames takes % more bytes", frames, live_bytes() - bytes);
        accept(#code unload_music_stream(music));
    }
    print("Short loops\n");
}

check_channels :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    for channels: s64.[1, 6] {
        wave := tone_wave(channels);
        music := music_of(wave);
        require(music.stream.channels == channels, "% channels become %", channels, music.stream.channels);
        sound, error := load_sound_from_wave(wave);
        require(!error, error);
        accept(#code play_sound(sound));
        expected := listen(BLOCK * 10);
        accept(#code unload_sound(sound));
        accept(#code play_music_stream(music));
        STEP :: 2.0 / 32768;
        expect_sides(tprint("music with % channels", channels), hear(music, 10), STEP, #code expected[index][0], #code expected[index][1]);
        accept(#code unload_music_stream(music));
    }
    _, error := load_music_stream_from_memory(".wav", encoded(tone_wave(9), "nine.wav"));
    refuse_result(error);
    print("Channels\n");
}

song_in_two_parts :: () -> Song #expand {
    LOUD :: "C-3 1 .. ...\n... . .. ...|G-3 1 .. ...\n... . .. ...|... . .. D00";
    REPEATED :: "E-3 1 .. ...\n... . .. ...|A-3 1 .. ...|... . .. ...|C-4 1 .. B01";
    return .{
        channels = 4,
        orders = .[0, 1],
        patterns = .[LOUD, REPEATED],
        instruments = .[.{samples = .[.{data = sine_wave(640, 20, 60), loop = .FORWARD, loop_end = 640}]}]
    };
}

frame_of_song :: (heard: s64, length: s64, start: s64) -> s64 {
    return ifx heard < length then heard else start + (heard - length) % (length - start);
}

check_song :: (type: string, bytes: [] u8, reader: *$Reader, tolerance: float64) {
    length := reader.frame_count;
    start := length * 3 / 5;
    rate := cast(s64) reader.sample_rate;
    written_out := hear(reader, length * 3);
    close(reader);
    BLOCKS := 2 * length * RATE / rate / BLOCK;
    recording := music_of(Wave.{
        frame_count = cast(u32) (length * 3),
        sample_rate = cast(u32) rate,
        sample_size = size_of(Reader.Sample) * 8,
        channels = 2,
        data = .{written_out.count * size_of(Reader.Sample), xx written_out.data}
    });
    accept(#code play_music_stream(recording));
    expected := hear(recording, BLOCKS);
    accept(#code unload_music_stream(recording));

    music := music_of(type, bytes);
    require(music.frame_count == length && music.stream.sample_rate == rate && music.stream.channels == 2 && music.looping,
        "% has the shape %", type, music);
    require(abs(get_music_time_length(music) - cast(float32) length / rate) < 0.00001, "% lasts % seconds", type, get_music_time_length(music));
    for 1..2 {
        accept(#code play_music_stream(music));
        for number: 0..BLOCKS - 1 {
            block := array_view(expected, number * BLOCK, BLOCK);
            expect_sides(tprint("% in pass %", type, it), hear(music, 1), tolerance, #code block[index][0], #code block[index][1]);
            if number % 8 == 3 refuse(#code seek_music_stream(music, 0), "stop_music_stream");
            place := cast(float64) frame_of_song((number + 1) * BLOCK * rate / RATE, length, start) / rate;
            require(abs(get_music_time_played(music) - place) < 1.5 / rate, "% is at second % instead of %", type, get_music_time_played(music), place);
        }
        accept(#code stop_music_stream(music));
        require_state("a song after a stop", music, false, 0);
    }

    music.looping = false;
    accept(#code play_music_stream(music));
    heard := hear(music, length * RATE / rate / BLOCK + 2);
    ending := length * RATE / rate;
    FILTER_REACH :: 40;
    for frame: 0..ending - FILTER_REACH require(abs(heard[frame][0] - expected[frame][0]) <= tolerance, "% without a loop differs at frame %", type, frame);
    for ending + FILTER_REACH..heard.count - 1 require(heard[it][0] == 0, "% goes on behind its end", type);
    require_state("a song after its end", music, false, 0);
    accept(#code unload_music_stream(music));
    check_released(music);

    _, wrong_call := load_wave_from_memory(type, bytes);
    require(contains(wrong_call, "load_music_stream"), "a song as a wave gives \"%\"", wrong_call);
    print("A song as %\n", type);
}

check_songs :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    song := song_in_two_parts();
    xm_bytes, mod_bytes := xm_file(song), mod_file(song, "M.K.");
    xm_reader := xm.open(xm_bytes, RATE);
    mod_reader := mod.open(mod_bytes);
    check_song(".xm", xm_bytes, *xm_reader, 2 * ROUNDED);
    check_song(".mod", mod_bytes, *mod_reader, EXACT);
}

wrong_page :: (bytes: [] u8, page: s64) -> [] u8, end_frame_before: s64 {
    CHECKSUM_PLACE :: 22;
    END_FRAME_PLACE :: 6;
    damaged := array_copy(bytes,, temp);
    before, place := 0, 0;
    for 1..page {
        before = place;
        place = find_index_from_left(cast(string) bytes, "OggS", place + 1);
    }
    require(place > 0, "the file has fewer than % pages", page);
    damaged[place + CHECKSUM_PLACE] ^= 1;
    return damaged, (cast(*s64) *bytes[before + END_FRAME_PLACE]).*;
}

check_damage :: () {
    open_in_steps();
    defer close_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    bytes, end := wrong_page(tone_file("stereo.ogg"), 7);
    for looping: bool.[true, false] {
        music := music_of("ogg", bytes);
        music.looping = looping;
        require(music.frame_count == 10000 && end > BLOCK && end < 10000, "the damage lies at frame % of %", end, music.frame_count);
        accept(#code play_music_stream(music));
        reasons := 0;
        heard := 0;
        while heard < 10000 {
            ok, error := update_music_stream(music);
            require(ok == !error, "an update gives % and \"%\"", ok, error);
            if error {
                reasons += 1;
                require(contains(error, "damaged"), "the reason is \"%\"", error);
            }
            for listen(BLOCK) require(heard + it_index < end || (it[0] == 0 && it[1] == 0), "music goes on behind its damage");
            heard += BLOCK;
            require_state("damaged music", music, heard < end, ifx heard < end then heard else 0);
        }
        require(reasons == 1, "% updates name the damage", reasons);
        accept(#code play_music_stream(music));
        update_music_stream(music);
        listen(BLOCK);
        require_state("damaged music that plays again", music, true, BLOCK);
        accept(#code unload_music_stream(music));
    }
    _, text := load_music_stream_from_memory(".ogg", cast([] u8) "This is not music.");
    _, unknown := load_music_stream_from_memory(".txt", cast([] u8) "This is not music.");
    _, empty := load_music_stream_from_memory(".wav", .[]);
    _, missing := load_music_stream("no such file.ogg");
    for string.[text, unknown, empty, missing] refuse_result(it);
    print("Damage\n");
}

give_file :: (file_name: string, user_data: *void) -> [] u8, bool {
    if file_name == "music/text.mp3" return array_copy(cast([] u8) "This is not music."), true;
    if file_name != "music/first.mp3" return .[], false;
    return array_copy((cast(*[] u8) user_data).*), true;
}

check_owners :: () {
    open_in_steps();
    set_audio_stream_buffer_size_default(BUFFER);
    bytes := tone_file("seconds.mp3");
    set_load_file_data_callback(give_file, *bytes);
    from_file, error := load_music_stream("music/first.mp3");
    _, reason := load_music_stream("music/text.mp3");
    refuse_result(reason);
    set_load_file_data_callback(null);
    require(!error, error);
    accept(#code play_music_stream(from_file));
    expect_tones("music from a file", hear(from_file, 10), 0, LOSSY);

    many: [20] Music;
    for * many {
        it.* = music_of("mp3", bytes);
        accept(#code seek_music_stream(it.*, it_index / 20.0));
        accept(#code set_music_volume(it.*, 1 / 20.0));
        accept(#code play_music_stream(it.*));
    }
    accept(#code unload_music_stream(from_file));
    refuse(#code unload_music_stream(from_file));
    for 0..9 {
        for many accept(#code update_music_stream(it));
        left: float64;
        listened := listen(BLOCK);
        for 0..19 left += tone(it * RATE / 20 + 10 * BLOCK - 1, 0) / 20;
        if it == 9 require(abs(listened[BLOCK - 1][0] - left) < LOSSY, "20 musics give % instead of %", listened[BLOCK - 1][0], left);
    }
    for many if it_index % 2 accept(#code unload_music_stream(it));
    for many require(is_music_stream_playing(it) == (it_index % 2 == 0), "music % is mixed up with another", it_index);
    close_in_steps();
    for many check_released(it);
    check_released(from_file);

    open_in_steps();
    check_released(many[0]);
    close_in_steps();
    print("Owners\n");
}

live_memory :: () -> blocks: s64, bytes: s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    blocks, bytes: s64;
    for report.sorted_summaries {
        blocks += it.count;
        bytes += it.bytes;
    }
    return blocks, bytes;
}

live_bytes :: () -> s64 {
    _, bytes := live_memory();
    return bytes;
}

saved_bytes: [] u8;

keep_bytes :: (file_name: string, data: [] u8, user_data: *void) -> bool {
    saved_bytes = array_copy(data,, temp);
    return true;
}

encoded :: (wave: Wave, file_name: string) -> [] u8 {
    set_save_file_data_callback(keep_bytes);
    defer set_save_file_data_callback(null);
    accept(#code export_wave(wave, file_name));
    return saved_bytes;
}

tone_file :: (name: string) -> [] u8 {
    path := tprint("verification/fixtures/tones/%", name);
    bytes, ok := read_entire_file(path,, temp);
    require(ok, "the fixture could not read %", path);
    return cast([] u8) bytes;
}

check_released :: (music: Music) {
    require(!is_music_valid(music) && !is_music_stream_playing(music), "released music lives");
    require(get_music_time_length(music) == 0 && get_music_time_played(music) == 0, "released music has a time");
    refuse(#code unload_music_stream(music));
    refuse(#code play_music_stream(music));
    refuse(#code update_music_stream(music));
    refuse(#code stop_music_stream(music));
    refuse(#code pause_music_stream(music));
    refuse(#code resume_music_stream(music));
    refuse(#code seek_music_stream(music, 0));
    refuse(#code set_music_volume(music, 1));
    refuse(#code set_music_pitch(music, 1));
    refuse(#code set_music_pan(music, 0));
}

main :: () {
    set_trace_log_level(.NONE);
    check_released(.{});
    _, error := load_music_stream_from_memory(".wav", encoded(tone_wave(), "seconds.wav"));
    refuse_result(error);
    reset_temporary_storage();
    before := live_memory();
    check_formats();
    check_ends();
    check_ends_without_updates();
    check_jump_to_the_length();
    check_late_updates();
    check_settings();
    check_short_loops();
    check_channels();
    check_songs();
    check_damage();
    check_owners();
    reset_temporary_storage();
    after := live_memory();
    require(after == before, "the checks leave % allocations", after - before);
    print("PASS music\n");
}
