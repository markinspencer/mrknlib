#import "Basic"()(MEMORY_DEBUGGER = true);
#import "File";
#import "Math";
#import "String";
#import "Thread";
#load "vorbis_bytes.jai";
mp3 :: #import "mrknlib/mp3";
vorbis :: #import "mrknlib/vorbis";

Tone :: struct {
    frequency, height: float64;
}

Tone_File :: struct {
    bytes: [] u8;
    sample_rate: s64;
    silent_frames, tone_frames, frame_count: s64;
    tones: [] Tone;
}

Calls :: struct (Reader: Type) {
    open: (bytes: [] u8) -> (Reader, string);
    read: (reader: *Reader, samples: [] Reader.Sample) -> s64;
    seek: (reader: *Reader, frame: s64) -> bool;
    close: (reader: *Reader);
    tolerance: float64;
}

MP3 :: Calls(mp3.Reader).{mp3.open, mp3.read, mp3.seek, mp3.close, 0.0005};
VORBIS :: Calls(vorbis.Reader).{vorbis.open, vorbis.read, vorbis.seek, vorbis.close, 0.01};

FULL_VOLUME :: 32768.0;
OPUS_PAGE :: "OggS\0\x02\0\0\0\0\0\0\0\0\x8b\xf6\x12I\0\0\0\0\xca\x8bh\xb7\x01\x13OpusHead\x01\x018\x01\x80\xbb\0\0\0\0\0";

check :: (ok: bool, format: string, args: ..Any) {
    if ok return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

tone_file :: (name: string, file: Tone_File) -> Tone_File {
    path := tprint("verification/fixtures/tones/%", name);
    bytes, ok := read_entire_file(path);
    check(ok, "the fixture could not read %", path);
    result := file;
    result.bytes = cast([] u8) bytes;
    return result;
}

level :: (sample: float32) -> float64 { return sample; }
level :: (sample: s16) -> float64 { return sample / FULL_VOLUME; }

expected_level :: (file: Tone_File, frame: s64, channel: s64) -> float64 {
    since_start := cast(float64) (frame - file.silent_frames);
    if since_start < 0 || since_start >= cast(float64) file.tone_frames return 0;
    tone := file.tones[channel];
    swell := sin(PI64 * since_start / cast(float64) file.tone_frames);
    return tone.height * swell * sin(TAU64 * tone.frequency * since_start / cast(float64) file.sample_rate);
}

read_all :: (calls: Calls($Reader), bytes: [] u8) -> samples: [] Reader.Sample, frame_count: s64, error: string {
    reader, error := calls.open(bytes);
    if error {
        check(!reader.frame_count, "an error comes with % frames", reader.frame_count);
        return .[], 0, error;
    }
    defer calls.close(*reader);
    samples := NewArray(reader.frame_count * reader.channels, Reader.Sample);
    frames := calls.read(*reader, samples);
    check(frames <= reader.frame_count, "% of % frames were read", frames, reader.frame_count);
    samples.count = frames * reader.channels;
    return samples, reader.frame_count, "";
}

same_samples :: (samples: [] $Sample, expected: [] Sample) -> bool {
    return samples.count <= expected.count && !memcmp(samples.data, expected.data, samples.count * size_of(Sample));
}

check_tone :: (label: string, calls: Calls($Reader), file: Tone_File) {
    reader, error := calls.open(file.bytes);
    check(!error, "% gives \"%\"", label, error);
    channels := file.tones.count;
    same_shape := reader.frame_count == file.frame_count && reader.channels == channels;
    check(same_shape && reader.sample_rate == file.sample_rate, "% has % frames, % channels and % Hz",
          label, reader.frame_count, reader.channels, reader.sample_rate);
    calls.close(*reader);

    samples := read_all(calls, file.bytes);
    defer array_free(samples);
    check(samples.count == file.frame_count * channels, "% ends after % samples", label, samples.count);
    largest: float64;
    for samples {
        expected := expected_level(file, it_index / channels, it_index % channels);
        distance := abs(level(it) - expected);
        check(distance <= calls.tolerance, "% has % instead of % at sample %", label, level(it), expected, it_index);
        largest = max(largest, distance);
    }
    print("%: % frames, off by at most %\n", label, file.frame_count, largest);
}

check_seeks :: (label: string, calls: Calls($Reader), bytes: [] u8) {
    all, frame_count := read_all(calls, bytes);
    defer array_free(all);
    reader := calls.open(bytes);
    defer calls.close(*reader);
    channels := cast(s64) reader.channels;
    few: [6] Reader.Sample;
    frame := frame_count;
    while frame >= 0 {
        check(calls.seek(*reader, frame), "% has no frame %", label, frame);
        frames := calls.read(*reader, array_view(few, 0, 3 * channels));
        check(frames == min(3, frame_count - frame), "% gives % frames from frame %", label, frames, frame);
        rest := array_view(all, frame * channels);
        check(same_samples(array_view(few, 0, frames * channels), rest), "% changes after a jump to frame %", label, frame);
        frame -= 7;
    }
    check(!calls.seek(*reader, -1) && !calls.seek(*reader, frame_count + 1), "% has frames outside its samples", label);
    print("%: the same samples after each jump\n", label);
}

check_cuts :: (label: string, calls: Calls($Reader), file: Tone_File) {
    all := read_all(calls, file.bytes);
    defer array_free(all);
    refused, shorter: s64;
    for 0..file.bytes.count - 1 {
        if it % 13 continue;
        samples, frame_count, error := read_all(calls, array_view(file.bytes, 0, it));
        defer array_free(samples);
        if error {
            refused += 1;
            continue;
        }
        check(samples.count && samples.count < all.count && same_samples(samples, all), "% cut to % bytes has other samples", label, it);
        check(samples.count == frame_count * file.tones.count, "% cut to % bytes ends before frame %", label, it, frame_count);
        shorter += 1;
    }
    check(refused && shorter, "% was refused % times and shorter % times", label, refused, shorter);
    print("% cut short: % refused, % with fewer frames\n", label, refused, shorter);
}

joined :: (parts: ..[] u8) -> [] u8 {
    texts := NewArray(parts.count, string,, temp);
    for parts texts[it_index] = cast(string) it;
    return cast([] u8) join(..texts,, temp);
}

check_same :: (label: string, calls: Calls($Reader), bytes: [] u8, expected: [] u8) {
    samples, _, error := read_all(calls, bytes);
    defer array_free(samples);
    all := read_all(calls, expected);
    defer array_free(all);
    check(!error && samples.count == all.count && same_samples(samples, all), "% gives % instead of % samples and \"%\"",
          label, samples.count, all.count, error);
    print("%: the same samples\n", label);
}

id3_end :: () -> [128] u8 {
    tag: [128] u8;
    memcpy(tag.data, "TAG".data, 3);
    return tag;
}

check_tags :: (file: Tone_File) {
    BLOCK_SIZE :: 836;
    block := array_view(file.bytes, 0, BLOCK_SIZE);
    size := u8.[0, 0, BLOCK_SIZE >> 7, BLOCK_SIZE & 0x7f];
    front := joined(cast([] u8) "ID3\x04\0\0", size, block);
    check_same("An MP3 file between two ID3 tags", MP3, joined(front, file.bytes, id3_end()), file.bytes);
}

check_title :: (label: string, file: Tone_File) {
    edge := cast([] u8) "APETAGEX\xd0\x07\0\0\x32\0\0\0\x01\0\0\0";
    title := cast([] u8) "\x04\0\0\0\0\0\0\0Title\0Test";
    unused: [8] u8;
    header := joined(edge, u8.[0, 0, 0, 0xa0], unused);
    footer := joined(edge, u8.[0, 0, 0, 0x80], unused);
    footer_alone := joined(edge, u8.[0, 0, 0, 0], unused);
    with_header := joined(file.bytes, header, title, footer);
    check_same(tprint("% with an APE tag", label), MP3, with_header, file.bytes);
    check_same(tprint("% with an APE tag that has no header", label), MP3, joined(file.bytes, title, footer_alone), file.bytes);
    check_same(tprint("% with an APE tag and an ID3 tag", label), MP3, joined(with_header, id3_end()), file.bytes);
}

check_changed_pages :: (file: Tone_File) {
    all := read_all(VORBIS, file.bytes);
    defer array_free(all);
    changed := array_copy(file.bytes);
    defer array_free(changed);
    refused, shorter: s64;
    for 0..changed.count - 1 {
        if it % 11 continue;
        changed[it] ^= cast(u8) (1 << (it % 8));
        samples, _, error := read_all(VORBIS, changed);
        check(samples.count < all.count && same_samples(samples, all), "the OGG file has other samples after a change at byte %", it);
        if error refused += 1;
        else shorter += 1;
        array_free(samples);
        changed[it] = file.bytes[it];
    }
    check(refused && shorter, "changed OGG files were refused % times and shorter % times", refused, shorter);
    print("One changed bit in the OGG file: % refused, % with fewer frames\n", refused, shorter);
}

end_of_page :: (bytes: [] u8, page: s64) -> s64 {
    HEAD_SIZE :: 27;
    size_count := cast(s64) bytes[page + HEAD_SIZE - 1];
    end := page + HEAD_SIZE + size_count;
    for 0..size_count - 1 end += bytes[page + HEAD_SIZE + it];
    return end;
}

check_wrong_checksum :: (file: Tone_File) {
    PAGES_BEFORE :: 6;
    END_FRAME_PLACE :: 6;
    CHECKSUM_PLACE :: 22;
    all := read_all(VORBIS, file.bytes);
    defer array_free(all);
    damaged := array_copy(file.bytes);
    defer array_free(damaged);
    page, page_before: s64;
    for 1..PAGES_BEFORE page_before, page = page, end_of_page(damaged, page);
    frames_before := (cast(*s64) *damaged[page_before + END_FRAME_PLACE]).*;
    damaged[page + CHECKSUM_PLACE] ^= 1;

    channels := file.tones.count;
    samples, frame_count, error := read_all(VORBIS, damaged);
    defer array_free(samples);
    check(!error && frame_count == file.frame_count, "a damaged page leaves % frames and \"%\"", frame_count, error);
    check(samples.count == frames_before * channels && same_samples(samples, all), "a damaged page ends the samples at frame % instead of %",
          samples.count / channels, frames_before);

    reader := vorbis.open(damaged);
    defer vorbis.close(*reader);
    last: [2] s16;
    vorbis.seek(*reader, frame_count - 1);
    frames := vorbis.read(*reader, last);
    check(frames == 1 && same_samples(last, array_view(all, all.count - channels)), "the last frame behind a damaged page is wrong");
    print("A wrong checksum on page %: % of % frames, and the last one after a jump\n", PAGES_BEFORE + 1, frames_before, frame_count);
}

reject :: (label: string, calls: Calls($Reader), bytes: [] u8, reason: string) {
    _, _, error := read_all(calls, bytes);
    check(contains(error, reason), "% gives \"%\"", label, error);
    print("Rejected %: %\n", label, error);
}

Attempt :: struct {
    bytes: [] u8;
    frames: s64;
    error: string;
}

try_to_read :: (thread: *Thread) -> s64 {
    attempt := cast(*Attempt) thread.data;
    samples: [] s16;
    samples, _, attempt.error = read_all(VORBIS, attempt.bytes);
    attempt.frames = samples.count;
    array_free(samples);
    return 0;
}

read_in_time :: (bytes: [] u8) -> Attempt {
    MOST_WAIT_MS :: 10000;
    attempt := Attempt.{bytes = bytes};
    thread: Thread;
    check(thread_init(*thread, try_to_read), "the fixture could not start a thread");
    thread.data = *attempt;
    thread_start(*thread);
    check(thread_is_done(*thread, MOST_WAIT_MS), "an OGG file with an empty codebook never finishes");
    thread_deinit(*thread);
    return attempt;
}

check_empty_codebooks :: () {
    for Vectors.[.GRID, .LIST] {
        filled := read_in_time(vorbis_file(.{1, 2, it}));
        check(filled.frames == BLOCK_FRAMES && !filled.error, "a codebook with a % gives % frames and \"%\"",
              it, filled.frames, filled.error);
        empty := read_in_time(vorbis_file(.{0, 0, it}));
        check(contains(empty.error, "headers are damaged"), "an empty codebook with a % gives % frames and \"%\"",
              it, empty.frames, empty.error);
        print("Rejected an empty codebook with a %: %\n", it, empty.error);
    }
}

live_allocations :: () -> s64 {
    report := make_leak_report(.{scan_global_memory_to_remove_leaks = false, scan_leaks_to_combine = false});
    defer deinit(*report);
    count: s64;
    for report.sorted_summaries count += it.count;
    return count;
}

main :: () {
    LAME_DELAY :: 576;
    DECODER_DELAY :: 529;
    MONO_BLOCKS :: 11;
    LOW_AND_QUIET :: Tone.[.{441, 0.5}, .{441, 0.4}];
    LOW_AND_HIGH :: Tone.[.{441, 0.5}, .{1000, 0.25}];
    LOW :: Tone.[.{300, 0.5}];
    stereo_mp3 := tone_file("stereo.mp3", .{sample_rate = 44100, tone_frames = 10000, frame_count = 10000, tones = LOW_AND_QUIET});
    mono_mp3 := tone_file("mono.mp3", .{sample_rate = 22050, silent_frames = LAME_DELAY + DECODER_DELAY, tone_frames = 5000,
                                        frame_count = MONO_BLOCKS * 576, tones = LOW});
    stereo_ogg := tone_file("stereo.ogg", .{sample_rate = 44100, tone_frames = 10000, frame_count = 10000, tones = LOW_AND_HIGH});
    mono_ogg := tone_file("mono.ogg", .{sample_rate = 22050, tone_frames = 5000, frame_count = 5000, tones = LOW});
    before := live_allocations();

    check_tone("Stereo MP3", MP3, stereo_mp3);
    check_tone("Mono MP3 without its delay", MP3, mono_mp3);
    check_tone("Stereo OGG", VORBIS, stereo_ogg);
    check_tone("Mono OGG", VORBIS, mono_ogg);
    check_seeks("Stereo MP3", MP3, stereo_mp3.bytes);
    check_seeks("Mono MP3", MP3, mono_mp3.bytes);
    check_seeks("Stereo OGG", VORBIS, stereo_ogg.bytes);
    check_seeks("Mono OGG", VORBIS, mono_ogg.bytes);

    check_tags(stereo_mp3);
    check_title("Stereo MP3", stereo_mp3);
    check_title("Mono MP3", mono_mp3);
    check_cuts("Stereo MP3", MP3, stereo_mp3);
    check_cuts("Stereo OGG", VORBIS, stereo_ogg);
    check_changed_pages(stereo_ogg);
    check_wrong_checksum(stereo_ogg);
    check_same("An OGG file with a second one behind it", VORBIS, joined(stereo_ogg.bytes, mono_ogg.bytes), stereo_ogg.bytes);
    check_same("Vorbis beside Opus", VORBIS, joined(cast([] u8) OPUS_PAGE, stereo_ogg.bytes), stereo_ogg.bytes);

    check_empty_codebooks();
    reject("Opus", VORBIS, cast([] u8) OPUS_PAGE, "Opus");
    reject("text as OGG", VORBIS, cast([] u8) "This is not a sound.", "OGG");
    reject("no bytes as OGG", VORBIS, .[], "OGG");
    reject("text as MP3", MP3, cast([] u8) "This is not a sound.", "MP3");
    reject("no bytes as MP3", MP3, .[], "MP3");
    reject("an MP3 file that ends in its tag", MP3, cast([] u8) "ID3\x04\0\0\0\0\x02\0title", "ID3");

    reset_temporary_storage();
    after := live_allocations();
    check(after == before, "the checks leave % allocations", after - before);
    print("PASS tones\n");
}
