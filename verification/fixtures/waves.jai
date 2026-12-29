#import "Basic"()(MEMORY_DEBUGGER = true);
#import "File";
#import "Math";
#import "String";
Library :: #import "mrknlib";
flac :: #import "mrknlib/flac";
qoa :: #import "mrknlib/qoa";
using Library;
#load "sound_tags.jai";
#load "wave_bytes.jai";

require :: (condition: bool, format: string, args: ..Any) {
    if condition return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

wave_of :: (samples: [] $Sample, sample_rate: u32, channels: u32) -> Wave {
    bytes := [] u8.{samples.count * size_of(Sample), xx samples.data};
    return .{cast(u32) samples.count / channels, sample_rate, size_of(Sample) * 8, channels, bytes, .{}};
}

copy_of :: (wave: Wave) -> Wave {
    copy, error := wave_copy(wave);
    require(!error, "a wave could not be copied: %", error);
    return copy;
}

samples_of :: (wave: Wave, $Sample: Type) -> [] Sample {
    return .{wave.data.count / size_of(Sample), xx wave.data.data};
}

require_samples :: (label: string, wave: Wave, sample_rate: s64, channels: s64, expected: [] $Sample) {
    require(is_wave_valid(wave) && wave.sample_size == size_of(Sample) * 8 && wave.sample_rate == sample_rate && wave.channels == channels,
        "% gives % bits, % Hz and % channels", label, wave.sample_size, wave.sample_rate, wave.channels);
    samples := samples_of(wave, Sample);
    require(samples.count == expected.count && wave.frame_count * channels == expected.count,
        "% gives % frames and % samples", label, wave.frame_count, samples.count);
    for expected require(samples[it_index] == it, "% has % instead of % at sample %", label, samples[it_index], it, it_index);
}

load :: (label: string, file_type: string, bytes: [] u8) -> Wave {
    wave, error := load_wave_from_memory(file_type, bytes);
    require(!error, "% gives \"%\"", label, error);
    return wave;
}

require_refused :: (label: string, file_type: string, bytes: [] u8, reason := "") {
    before := live_allocations();
    wave, error := load_wave_from_memory(file_type, bytes);
    require(error && (!reason || contains(error, reason)), "% gives \"%\" without \"%\"", label, error, reason);
    require(!is_wave_valid(wave) && !wave.data, "% gives a wave with % bytes", label, wave.data.count);
    after := live_allocations();
    require(after == before, "% leaves % allocations", label, after - before);
}

check_files :: () {
    wav := load("a WAV file", "wav", cast([] u8) WAV_FILE);
    require_samples("a WAV file", wav, 8000, 1, WAV_SAMPLES);
    unload_wave(wav);

    qoa := load("a QOA file", ".QOA", QOA_FILE);
    require_samples("a QOA file", qoa, 8000, 1, QOA_SAMPLES);
    unload_wave(qoa);

    curves: [200] s16;
    for frame: 0..99 {
        curves[frame * 2] = xx (frame * frame - 3000);
        curves[frame * 2 + 1] = xx (500 - 7 * frame);
    }
    flac := load("a FLAC file with a wrong name", "wav", FLAC_FILE);
    require_samples("a FLAC file", flac, 22050, 2, curves);
    unload_wave(flac);

    require_refused("no bytes", "wav", .[], "no bytes");
    require_refused("text", "txt", cast([] u8) "This text is no sound.", "known sound file");
    require_refused("text with the name of a WAV file", "wav", cast([] u8) "This text is no sound.", "WAV");
    print("Files\n");
}

check_tones :: () {
    FRAMES :: 10000;
    LAST_BYTES :: 300;
    FRAMES_IN_WHOLE_PAGES :: 8768;
    MIDDLE_PAGE :: 4900;
    mp3_file, mp3_found := read_entire_file("verification/fixtures/tones/stereo.mp3");
    ogg_file, ogg_found := read_entire_file("verification/fixtures/tones/stereo.ogg");
    require(mp3_found && ogg_found, "the tones could not be read");
    mp3, ogg := cast([] u8) mp3_file, cast([] u8) ogg_file;
    defer { array_free(mp3); array_free(ogg); }

    require_tones("an MP3 file", load("an MP3 file", ".mp3", mp3), float32, FRAMES, 441, 0.4, 0.0005);
    require_tones("an OGG file with a wrong name", load("an OGG file", "wav", ogg), s16, FRAMES, 1000, 0.25, 0.01);

    cut := load("a cut OGG file", "ogg", array_view(ogg, 0, ogg.count - LAST_BYTES));
    require(cut.frame_count == FRAMES_IN_WHOLE_PAGES, "a cut OGG file gives % frames", cut.frame_count);
    unload_wave(cut);
    ogg[MIDDLE_PAGE] ^= 1;
    require_refused("an OGG file with a changed page", "ogg", ogg, "damaged after");
    require_refused("four bytes of an MP3 file", "mp3", cast([] u8) "\xff\xfb\x90\x64");
    print("Tones\n");
}

require_tones :: (label: string, wave: Wave, $Sample: Type, frames: s64, right_frequency: float64, right_height: float64, tolerance: float64) {
    RATE :: 44100;
    require(wave.frame_count == frames && wave.sample_rate == RATE && wave.channels == 2 && wave.sample_size == size_of(Sample) * 8,
        "% gives % frames with % bits, % Hz and % channels", label, wave.frame_count, wave.sample_size, wave.sample_rate, wave.channels);
    levels, error := load_wave_samples(wave);
    require(!error, "% gives no samples: %", label, error);
    for 0..frames - 1 {
        swell := sin(PI64 * it / cast(float64) frames);
        left := 0.5 * swell * sin(TAU64 * 441 * it / RATE);
        right := right_height * swell * sin(TAU64 * right_frequency * it / RATE);
        require(abs(levels[it * 2] - left) < tolerance && abs(levels[it * 2 + 1] - right) < tolerance,
            "% has % and % at frame % instead of % and %", label, levels[it * 2], levels[it * 2 + 1], it, left, right);
    }
    array_free(levels);
    unload_wave(wave);
}

check_damage :: () {
    names :: string.["wav", "qoa", "flac"];
    files := [] u8.[cast([] u8) WAV_FILE, QOA_FILE, FLAC_FILE];
    for file, index: files for 0..file.count - 1 {
        require_refused(tprint("a % file cut to % bytes", names[index], it), names[index], array_view(file, 0, it));
        reset_temporary_storage();
    }
    FIRST_FRAME :: 42;
    damaged := array_copy(cast([] u8) FLAC_FILE);
    defer array_free(damaged);
    for FIRST_FRAME..damaged.count - 1 for bit: 0..7 {
        damaged[it] ^= cast(u8) (1 << bit);
        require_refused(tprint("a FLAC file with bit % of byte % changed", bit, it), "flac", damaged);
        damaged[it] ^= cast(u8) (1 << bit);
        reset_temporary_storage();
    }
    print("Damaged files\n");
}

with_total :: (file: [] u8, last_byte: s64, total: u32) -> [] u8 {
    changed := array_copy(file,, temp);
    for 0..3 changed[last_byte - it] = cast(u8) ((total >> cast(u32) (8 * it)) & 0xff);
    return changed;
}

require_total_in_open :: (file: [] u8, last_byte: s64, total: s64, open: (bytes: [] u8) -> ($Reader, string), close: (reader: *Reader)) {
    reader, error := open(file);
    require(!error && reader.frame_count == total, "a file with % frames opens with %: %", total, reader.frame_count, error);
    close(*reader);
    reader, error = open(with_total(file, last_byte, cast(u32) (total - 1)));
    require(error && !reader.frame_count, "a file with % frames that names one less opens with %", total, reader.frame_count);
}

check_ends :: () {
    FLAC_TOTAL_END :: 25;
    FLAC_FIRST_BLOCK :: 42;
    FLAC_FRAMES :: 100;
    BLOCK_FRAMES :: 32;
    QOA_TOTAL_END :: 7;
    names :: string.["flac", "qoa"];
    files := [] u8.[FLAC_FILE, QOA_FILE];
    totals := s64.[FLAC_FRAMES, QOA_SAMPLES.count];
    places := s64.[FLAC_TOTAL_END, QOA_TOTAL_END];
    id3, ape, headless_ape := id3_tag(,, temp), ape_tag(,, temp), ape_tag(has_header = false,, temp);
    SIZE_IN_EDGE :: 12;
    footer := ape.count - 32;
    changed :: (tag: string, place: s64) -> string {
        copy := tprint("%", tag);
        copy[place] += 1;
        return copy;
    }
    for file, index: files {
        for total: s64.[1, totals[index] - 4, totals[index] - 1, totals[index] + 1, totals[index] * 2] {
            require_refused(tprint("a % file that names % of % frames", names[index], total, totals[index]), names[index],
                with_total(file, places[index], xx total));
        }
        for string.["\0\0\0", id3, ape, headless_ape, tprint("%1%2", ape, id3), tprint("%1%2", headless_ape, id3), tprint("\0%", id3), tprint("\0%", headless_ape)] {
            wave := load(tprint("a % file with % bytes behind it", names[index], it.count), names[index], cast([] u8) tprint("%1%2", cast(string) file, it));
            require(wave.frame_count == totals[index], "a % file with % bytes behind it has % frames", names[index], it.count, wave.frame_count);
            unload_wave(wave);
        }
        for string.["more", "\0\0x", "TAG", slice(id3, 0, id3.count - 1), tprint("%x", id3), tprint("%1%2", id3, ape),
                    "APETAGEX", slice(ape, 0, ape.count - 1), tprint("%x", ape), changed(ape, SIZE_IN_EDGE), changed(ape, footer), changed(ape, footer + SIZE_IN_EDGE),
                    slice(headless_ape, 1, headless_ape.count - 1), slice(headless_ape, 0, headless_ape.count - 1), tprint("x%", headless_ape)] {
            require_refused(tprint("a % file with the % bytes \"%\" behind it", names[index], it.count, it), names[index], cast([] u8) tprint("%1%2", cast(string) file, it));
        }
    }
    reset_temporary_storage();

    require_total_in_open(FLAC_FILE, FLAC_TOTAL_END, FLAC_FRAMES, flac.open, flac.close);
    require_total_in_open(QOA_FILE, QOA_TOTAL_END, QOA_SAMPLES.count, qoa.open, qoa.close);

    without_total := array_copy(with_total(FLAC_FILE, FLAC_TOTAL_END, 0));
    defer array_free(without_total);
    whole := load("a FLAC file without a total", "flac", without_total);
    require(whole.frame_count == FLAC_FRAMES, "a FLAC file without a total has % frames", whole.frame_count);
    unload_wave(whole);
    shorter := 0;
    for FLAC_FIRST_BLOCK..without_total.count - 1 {
        before := live_allocations();
        wave, error := load_wave_from_memory("flac", array_view(without_total, 0, it));
        if !error {
            shorter += 1;
            require(wave.frame_count == shorter * BLOCK_FRAMES, "cut % gives % frames", shorter, wave.frame_count);
            unload_wave(wave);
        }
        after := live_allocations();
        require(after == before, "a FLAC file cut to % bytes leaves % allocations", it, after - before);
        reset_temporary_storage();
    }
    require(shorter == FLAC_FRAMES / BLOCK_FRAMES, "% cuts load", shorter);
    for 0..7 {
        last := *without_total[without_total.count - 1];
        last.* ^= cast(u8) (1 << it);
        require_refused(tprint("a FLAC file without a total and with bit % of its last checksum changed", it), "flac", without_total);
        last.* ^= cast(u8) (1 << it);
    }
    print("Ends of files\n");
}

check_seeks :: (label: string, bytes: [] u8, open: (bytes: [] u8) -> ($Reader, string),
                read: (reader: *Reader, samples: [] Reader.Sample) -> s64, seek: (reader: *Reader, frame: s64) -> bool,
                close: (reader: *Reader)) {
    PART_FRAMES :: 10;
    STEP :: 7;
    reader, error := open(bytes);
    require(!error, "% gives \"%\"", label, error);
    defer close(*reader);
    whole := NewArray(reader.frame_count * reader.channels, Reader.Sample);
    part := NewArray(PART_FRAMES * cast(s64) reader.channels, Reader.Sample);
    defer { array_free(whole); array_free(part); }
    require(read(*reader, whole) == reader.frame_count, "% ends too early", label);

    first := reader.frame_count;
    while first >= 0 {
        require(seek(*reader, first), "% has no frame %", label, first);
        frames := read(*reader, part);
        require(frames == min(PART_FRAMES, reader.frame_count - first), "% gives % frames from frame %", label, frames, first);
        for 0..frames * reader.channels - 1 {
            wanted := whole[first * reader.channels + it];
            require(part[it] == wanted, "% has % instead of % after a seek to frame %", label, part[it], wanted, first);
        }
        first -= STEP;
    }
    require(!seek(*reader, -1) && !seek(*reader, reader.frame_count + 1), "% has frames outside its samples", label);
}

check_seeking :: () {
    TWO_BLOCKS :: 6000;
    curve := NewArray(TWO_BLOCKS, s16);
    defer array_free(curve);
    for * curve it.* = cast(s16) (16384 * sin(TAU * 440 * it_index / 44100));
    file, error := qoa.encode(curve, 1, 44100);
    require(!error, error);
    defer array_free(file);
    check_seeks("a QOA file with two blocks", file, qoa.open, qoa.read, qoa.seek, qoa.close);
    check_seeks("a FLAC file with four blocks", FLAC_FILE, flac.open, flac.read, flac.seek, flac.close);
    print("Seeking\n");
}

check_editing :: () {
    frames := s16.[1, -1, 2, -2, 3, -3, 4, -4];
    source := wave_of(frames, 44100, 2);
    wave := copy_of(source);
    defer unload_wave(wave);
    samples_of(wave, s16)[0] = 9;
    require(frames[0] == 1, "a copy shares its samples");
    samples_of(wave, s16)[0] = 1;

    ok, error := wave_crop(*source, 0, 1);
    require(!ok && contains(error, "wave_copy") && source.frame_count == 4, "a borrowed wave was cropped: %", error);
    for part: [2] s64.[.[-1, 2], .[2, 2], .[3, 1], .[0, 5]] {
        ok, error = wave_crop(*wave, part[0], part[1]);
        require(!ok && error && wave.frame_count == 4, "frames % to % were cropped", part[0], part[1]);
    }
    ok, error = wave_crop(*wave, 1, 3);
    require(ok, error);
    require_samples("a cropped wave", wave, 44100, 2, s16.[2, -2, 3, -3]);

    invalid := source;
    require(is_wave_valid(source), "a wave with four frames is not valid");
    invalid.data.count -= 1;
    require(!is_wave_valid(invalid), "a wave with a missing byte is valid");
    invalid = source;
    invalid.sample_size = 24;
    require(!is_wave_valid(invalid) && !is_wave_valid(.{}), "a wave with 24 bits or an empty wave is valid");
    print("Editing\n");
}

check_samples :: () {
    EXPECTED :: float32.[-1, 0, 0.5];
    bytes, shorts, floats := u8.[0, 128, 192], s16.[-32768, 0, 16384], EXPECTED;
    for Wave.[wave_of(bytes, 8000, 1), wave_of(shorts, 8000, 1), wave_of(floats, 8000, 1)] {
        samples, error := load_wave_samples(it);
        require(!error && samples.count == EXPECTED.count, "% bits give % samples: %", it.sample_size, samples.count, error);
        for samples require(it == EXPECTED[it_index], "sample % is % instead of %", it_index, it, EXPECTED[it_index]);
        array_free(samples);
    }
    print("Samples\n");
}

check_formats :: () {
    shorts := s16.[-32768, -256, 0, 32512];
    wave := copy_of(wave_of(shorts, 8000, 1));
    defer unload_wave(wave);
    change :: (wave: *Wave, sample_rate: s64, sample_size: s64, channels: s64) {
        ok, error := wave_format(wave, sample_rate, sample_size, channels);
        require(ok, "% Hz, % bits and % channels give \"%\"", sample_rate, sample_size, channels, error);
    }
    change(*wave, 8000, 8, 1);
    require_samples("16 to 8 bits", wave, 8000, 1, u8.[0, 127, 128, 255]);
    change(*wave, 8000, 16, 1);
    require_samples("8 to 16 bits", wave, 8000, 1, shorts);
    change(*wave, 8000, 32, 1);
    require_samples("16 to 32 bits", wave, 8000, 1, float32.[-1, -0.0078125, 0, 0.9921875]);
    change(*wave, 8000, 32, 2);
    require_samples("one to two channels", wave, 8000, 2, float32.[-1, -1, -0.0078125, -0.0078125, 0, 0, 0.9921875, 0.9921875]);

    pairs := s16.[100, 300, -100, -300, 32767, 32767, -32768, 32767];
    stereo := copy_of(wave_of(pairs, 8000, 2));
    defer unload_wave(stereo);
    change(*stereo, 8000, 16, 1);
    require_samples("two channels to one", stereo, 8000, 1, s16.[200, -200, 32767, -1]);

    borrowed := wave_of(shorts, 8000, 1);
    ok, error := wave_format(*borrowed, 8000, 8, 1);
    require(!ok && contains(error, "wave_copy") && borrowed.sample_size == 16, "a borrowed wave was changed: %", error);
    for refused: [3] s64.[.[0, 16, 1], .[8000, 24, 1], .[8000, 16, 0]] {
        ok, error = wave_format(*stereo, refused[0], refused[1], refused[2]);
        require(!ok && error && stereo.frame_count == 4, "% gives a wave", refused);
    }
    print("Formats\n");
}

tone :: (frequency: float64, sample_rate: s64, frames: s64) -> [] float32 {
    samples := NewArray(frames, float32);
    for * samples it.* = cast(float32) (0.5 * sin(TAU * frequency * it_index / sample_rate));
    return samples;
}

check_rate :: (frequency: float64, from: s64, to: s64, remains: bool) {
    TENTH :: 10;
    source := tone(frequency, from, from / TENTH);
    expected := tone(frequency, to, to / TENTH);
    defer { array_free(source); array_free(expected); }
    wave := copy_of(wave_of(source, xx from, 1));
    defer unload_wave(wave);
    ok, error := wave_format(*wave, to, 32, 1);
    require(ok && wave.sample_rate == to && wave.frame_count == expected.count, "% to % Hz give % frames: %", from, to, wave.frame_count, error);

    edge := expected.count / 4;
    samples := samples_of(wave, float32);
    for edge..expected.count - edge {
        wanted := ifx remains then expected[it] else 0;
        require(abs(samples[it] - wanted) < 0.001, "a tone of % Hz from % to % Hz has % instead of % at frame %",
            frequency, from, to, samples[it], wanted, it);
    }
}

check_rates :: () {
    check_rate(1000, 48000, 8000, true);
    check_rate(5000, 48000, 8000, false);
    check_rate(3000, 8000, 48000, true);
    check_rate(10000, 44100, 48000, true);
    check_rate(10000, 48000, 44100, true);
    print("Sample rates\n");
}

check_rate_memory :: () {
    MOST_BYTES :: 1024;
    limited :: (mode: Allocator_Mode, size: s64, old_size: s64, old_memory: *void, data: *void) -> *void {
        if size > MOST_BYTES return null;
        default := cast(*Allocator) data;
        return default.proc(mode, size, old_size, old_memory, default.data);
    }
    default := context.allocator;
    push_allocator(.{limited, *default});
    one_sample := s16.[1000];
    wave := copy_of(wave_of(one_sample, 16777215, 1));
    defer unload_wave(wave);
    ok, error := wave_format(*wave, 1, 16, 1);
    require(ok && wave.frame_count == 1 && wave.sample_rate == 1, "one sample at 16777215 Hz gives % frames at 1 Hz: %", wave.frame_count, error);
    print("Memory of a sample rate\n");
}

Saved :: struct {
    path: string;
    bytes: string;
    accepts := true;
}

check_exports :: () {
    save :: (path: string, bytes: [] u8, user_data: *void) -> bool {
        saved := cast(*Saved) user_data;
        saved.path = tprint("%", path);
        saved.bytes = tprint("%", cast(string) bytes);
        return saved.accepts;
    }
    saved: Saved;
    set_save_file_data_callback(save, *saved);
    defer set_save_file_data_callback(null);

    wave := wave_of(WAV_SAMPLES, 8000, 1);
    ok, error := export_wave(wave, "four.wav");
    require(ok && saved.path == "four.wav" && saved.bytes == WAV_FILE, "four.wav has % bytes: %", saved.bytes.count, error);
    ok, error = export_wave(wave, "four.raw");
    require(ok && saved.bytes == cast(string) wave.data, "four.raw has % bytes: %", saved.bytes.count, error);

    floats := float32.[0.25, -1, 1];
    ok, error = export_wave(wave_of(floats, 48000, 3), "floats.wav");
    float_wave := load("the exported floats", "wav", cast([] u8) saved.bytes);
    require_samples("the exported floats", float_wave, 48000, 3, s16.[8191, -32768, 32767]);
    unload_wave(float_wave);

    ONE_PERCENT :: 328;
    curve: [6000] s16;
    for * curve it.* = cast(s16) (16384 * sin(TAU * 440 * it_index / 44100));
    ok, error = export_wave(wave_of(curve, 44100, 1), "tone.qoa");
    qoa_wave := load("the exported QOA file", "qoa", cast([] u8) saved.bytes);
    require(ok && qoa_wave.frame_count == curve.count && qoa_wave.sample_rate == 44100, "tone.qoa gives % frames", qoa_wave.frame_count);
    for samples_of(qoa_wave, s16) {
        require(abs(cast(s64) it - curve[it_index]) < ONE_PERCENT, "tone.qoa has % instead of % at frame %", it, curve[it_index], it_index);
    }
    unload_wave(qoa_wave);

    ok, error = export_wave(wave_of(floats, 48000, 1), "floats.qoa");
    require(!ok && contains(error, "wave_format"), "samples with 32 bits became a QOA file: %", error);
    ok, error = export_wave(wave, "four.mp3");
    require(!ok && contains(error, ".wav"), "four.mp3 was written: %", error);
    ok, error = export_wave(.{}, "empty.wav");
    require(!ok && error, "an empty wave was written");
    saved.accepts = false;
    ok, error = export_wave(wave, "four.wav");
    require(!ok && error, "a declined write reported success");
    print("Exports\n");
}

exported_source :: () -> string {
    save :: (path: string, text: string, user_data: *void) -> bool {
        (cast(*string) user_data).* = copy_string(text);
        return true;
    }
    source: string;
    set_save_file_text_callback(save, *source);
    defer set_save_file_text_callback(null);
    export_wave_as_code(wave_of(WAV_SAMPLES, 8000, 1), "art/four steps.jai");
    return source;
}

check_compiled_wave :: () {
    require_samples("the compiled wave", FOUR_STEPS_WAVE, 8000, 1, WAV_SAMPLES);
    print("Compiled wave\n");
}

main :: () {
    set_trace_log_level(.NONE);
    reset_temporary_storage();
    before := live_allocations();
    check_files();
    check_tones();
    check_damage();
    check_ends();
    check_seeking();
    check_editing();
    check_samples();
    check_formats();
    check_rates();
    check_rate_memory();
    check_exports();
    check_compiled_wave();
    reset_temporary_storage();
    after := live_allocations();
    require(after == before, "the checks leave % allocations", after - before);
    print("PASS waves\n");
}

#insert #run exported_source();
