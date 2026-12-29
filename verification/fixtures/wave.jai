#import "Basic";
#import "File";
#import "String";
wave :: #import "mrknlib/wave";
#load "sound_tags.jai";

check :: (ok: bool, format: string, args: ..Any) {
    if ok return;
    print("FAIL %\n", tprint(format, ..args));
    exit(1);
}

check_samples :: (label: string, bytes: [] u8, sample_rate: s32, channels: s32, expected: ..s16) {
    reader, error := wave.open(bytes);
    check(!error, "% gives \"%\"", label, error);
    defer wave.close(*reader);
    frames := expected.count / channels;
    check(reader.frame_count == frames && reader.channels == channels && reader.sample_rate == sample_rate,
          "% has % frames, % channels and % Hz", label, reader.frame_count, reader.channels, reader.sample_rate);

    samples := NewArray(expected.count + channels, s16,, temp);
    for first: 0..frames {
        check(wave.seek(*reader, first), "% has no frame %", label, first);
        read := wave.read(*reader, samples);
        check(read == frames - first, "% gives % frames from frame %", label, read, first);
        for 0..read * channels - 1 {
            value := expected[first * channels + it];
            check(samples[it] == value, "% has % instead of % after frame %", label, samples[it], value, first);
        }
    }
    check(!wave.seek(*reader, -1) && !wave.seek(*reader, frames + 1), "% has frames outside its samples", label);
    print("%: % Hz, % channels, %\n", label, sample_rate, channels, expected);
}

reject :: (label: string, bytes: [] u8, reason: string) {
    reader, error := wave.open(bytes);
    defer wave.close(*reader);
    check(contains(error, reason) && !reader.frame_count, "% gives \"%\" and % frames", label, error, reader.frame_count);
    print("Rejected %: %\n", label, error);
}

file :: (path: string) -> [] u8 {
    bytes, ok := read_entire_file(path);
    check(ok, "the fixture could not read %", path);
    return cast([] u8) bytes;
}

little :: (value: s64, size: s64) -> string {
    bytes := alloc_string(size);
    for 0..size - 1 bytes[it] = cast,trunc(u8) (value >> (8 * it));
    return bytes;
}

chunk :: (tag: string, body: string) -> string {
    return join(tag, little(body.count, 4), body);
}

format :: (encoding: s64, channels: s64, sample_rate: s64, block_size: s64, sample_bits: s64, more := "") -> string {
    byte_rate := sample_rate * block_size;
    return chunk("fmt ", join(little(encoding, 2), little(channels, 2), little(sample_rate, 4), little(byte_rate, 4),
        little(block_size, 2), little(sample_bits, 2), more));
}

riff :: (chunks: ..string) -> [] u8 {
    return cast([] u8) chunk("RIFF", join("WAVE", join(..chunks)));
}

PCM        :: 0x1;
MS_ADPCM   :: 0x2;
FLOAT      :: 0x3;
A_LAW      :: 0x6;
MU_LAW     :: 0x7;
IMA_ADPCM  :: 0x11;
EXTENSIBLE :: 0xfffe;

check_encodings :: () {
    bits8 := riff(format(PCM, 1, 11025, 1, 8), chunk("data", "\x00\x7f\x80\xff"));
    check_samples("8 bits", bits8, 11025, 1, -32768, -256, 0, 32512);
    bits24 := riff(format(PCM, 2, 48000, 6, 24), chunk("data", "\xff\x00\x80\xff\xff\x7f\x00\x01\x00\xff\xff\xff"));
    check_samples("24 bits", bits24, 48000, 2, -32768, 32767, 1, -1);
    bits32 := riff(format(PCM, 1, 96000, 4, 32), chunk("data", "\xff\xff\x00\x80\x00\x00\x00\x40"));
    check_samples("32 bits", bits32, 96000, 1, -32768, 16384);

    floats := float32.[-1, 1, 0.5, -2, 2];
    float_bytes := string.{floats.count * size_of(float32), cast(*u8) floats.data};
    check_samples("float", riff(format(FLOAT, 1, 384000, 4, 32), chunk("data", float_bytes)), 384000, 1, -32768, 32767, 16383, -32768, 32767);
    doubles := float64.[-1, 1, 0.5];
    double_bytes := string.{doubles.count * size_of(float64), cast(*u8) doubles.data};
    check_samples("double", riff(format(FLOAT, 1, 8000, 8, 64), chunk("data", double_bytes)), 8000, 1, -32768, 32767, 16383);

    a_law := riff(format(A_LAW, 1, 8000, 1, 8), chunk("data", "\xd5\x55\xaa\x2a"));
    check_samples("A-law", a_law, 8000, 1, 8, -8, 32256, -32256);
    mu_law := riff(format(MU_LAW, 1, 8000, 1, 8), chunk("data", "\xff\x7f\x80\x00\xfe"));
    check_samples("mu-law", mu_law, 8000, 1, 0, 0, 32124, -32124, 8);

    PCM_FORMAT :: "\x01\x00\x00\x00\x00\x00\x10\x00\x80\x00\x00\xaa\x00\x38\x9b\x71";
    more := join(little(22, 2), little(16, 2), little(0, 4), PCM_FORMAT);
    extensible := riff(format(EXTENSIBLE, 1, 44100, 2, 16, more), chunk("data", "\x01\x00\xfe\xff"));
    check_samples("extensible", extensible, 44100, 1, 1, -2);
}

check_adpcm :: () {
    ima := "\x64\x00\x00\x00\x70\x0f\x00\x00";
    check_samples("IMA ADPCM", riff(format(IMA_ADPCM, 1, 8000, 8, 4), chunk("data", ima)), 8000, 1,
        100, 100, 111, 81, 85, 88, 91, 94, 96);
    ima_stereo := join("\x64\x00\x00\x00", "\x9c\xff\x00\x00", "\x70\x0f\x00\x00", "\x00\x00\x00\x00");
    check_samples("stereo IMA ADPCM", riff(format(IMA_ADPCM, 2, 8000, 16, 4), chunk("data", ima_stereo)), 8000, 2,
        100, -100, 100, -100, 111, -100, 81, -100, 85, -100, 88, -100, 91, -100, 94, -100, 96, -100);

    ms := "\x00\x10\x00\x0a\x00\x14\x00\x1f";
    check_samples("MS ADPCM", riff(format(MS_ADPCM, 1, 8000, 8, 4), chunk("data", join(ms, ms))), 8000, 1,
        20, 10, 26, 10, 20, 10, 26, 10);

    one_sample := "\x65\x00\x00\x00";
    check_samples("a shorter last block", riff(format(IMA_ADPCM, 1, 8000, 8, 4), chunk("data", join(ima, one_sample))), 8000, 1,
        100, 100, 111, 81, 85, 88, 91, 94, 96, 101);

    late_step := "\x00\x00\x59\x00\x00\x00\x00\x00";
    samples: [16] s16;
    reader, error := wave.open(riff(format(IMA_ADPCM, 1, 8000, 8, 4), chunk("data", join(ima, late_step))));
    check(!error && reader.frame_count == 18, "a damaged second block gives % frames and \"%\"", reader.frame_count, error);
    check(wave.read(*reader, samples) == 9, "a damaged second block does not end the samples at frame 9");
    wave.close(*reader);
    reject("ADPCM with three channels", riff(format(IMA_ADPCM, 3, 8000, 24, 4), chunk("data", ima)), "one or two channels");
}

check_chunks :: () {
    stereo := format(PCM, 2, 192000, 4, 16);
    data := chunk("data", "\x00\x80\x00\x40");
    odd := join(chunk("JUNK", "abc"), "\0");
    expected :: s16.[-32768, 16384];
    check_samples("odd chunk before the format", riff(odd, stereo, data), 192000, 2, ..expected);
    check_samples("chunks after the samples", riff(stereo, data, odd, chunk("cue ", "abcd")), 192000, 2, ..expected);
    check_samples("an incomplete last frame", riff(stereo, chunk("data", "\x00\x80\x00\x40\x01\x02")), 192000, 2, ..expected);
    check_samples("two formats", riff(format(PCM, 1, 8000, 1, 8), stereo, data), 192000, 2, ..expected);
    check_samples("two sample chunks", riff(stereo, data, chunk("data", "\x01\x01\x01\x01")), 192000, 2, ..expected);
    check_samples("three bytes behind the samples", riff(stereo, data, "\x01\x02\x03"), 192000, 2, ..expected);
    check_samples("zeros behind the samples", riff(stereo, data, "\0\0\0\0\0\0\0\0\0"), 192000, 2, ..expected);
    check_samples("a tag behind the samples", riff(stereo, data, id3_tag()), 192000, 2, ..expected);
    list := chunk("LIST", "INFO");
    three_bytes := join(format(PCM, 1, 8000, 1, 8), chunk("data", "\x00\x80\xff"));
    for padding: string.["", "\0", "\x01"] {
        check_samples("three samples and a chunk", riff(three_bytes, padding, list, odd, list), 8000, 1, -32768, 0, 32512);
    }
    check_samples("three samples, their padding and seven bytes", riff(three_bytes, "\0\x01\x02\x03\x04\x05\x06\x07"), 8000, 1, -32768, 0, 32512);
    check_samples("a streamed file", riff(stereo, "data\xff\xff\xff\xff\x00\x80\x00\x40"), 192000, 2, ..expected);

    reject("no bytes", .[], "does not start like a WAV file");
    reject("a partial chunk header", riff(stereo, "data\x04"), "cut short");
    reject("missing samples", riff(stereo, "data\x05\0\0\0\x00\x80\x00\x40"), "cut short");
    more_samples := "\x01\x00\x02\x00\x03\x00\x04\x00";
    reject("a sample chunk that names too few bytes", riff(stereo, data, more_samples), "belong to no chunk");
    reject("a sample chunk that ends in a frame", riff(stereo, "data\x03\0\0\0\x00\x80\x00\x40", more_samples), "belong to no chunk");
    reject("a chunk behind the samples that is too long", riff(stereo, data, "JUNK\x05\0\0\0abcd"), "cut short");
    reject("a chunk of 4 GiB behind the samples", riff(stereo, data, "JUNK\xff\xff\xff\xff"), "cut short");
    reject("a sample chunk that ends inside a tag", riff(stereo, "data\x0e\0\0\0\x00\x80\x00\x40", id3_tag()), "cut short");
    reject("the first bytes of a tag behind the samples", riff(stereo, data, "TAGtitle"), "cut short");
    reject("no sample chunk", riff(stereo), "no samples");
    reject("an empty sample chunk", riff(stereo, chunk("data", "")), "no samples");
    reject("half a frame", riff(stereo, chunk("data", "\0\0")), "no samples");
    reject("samples before the format", riff(data, stereo), "before their format");
    reject("a short format", riff(chunk("fmt ", "\x01\0"), data), "incomplete format");
    reject("no channels", riff(format(PCM, 0, 8000, 2, 16), data), "incomplete format");
    reject("384001 Hz", riff(format(PCM, 2, 384001, 4, 16), data), "384001 samples per second");
    reject("257 channels", riff(format(PCM, 257, 8000, 514, 16), data), "257 channels");
    reject("16 bit float", riff(format(FLOAT, 2, 8000, 4, 16), data), "16 bits");
}

check_missing_fillers :: () {
    mono := format(PCM, 1, 8000, 2, 16);
    one_byte := chunk("JUNK", "x");
    FRAMES :: 50;
    silence: [FRAMES] s16;
    quiet_start: [FRAMES] s16;
    for 1..FRAMES - 1 quiet_start[it] = 0x0201;
    for samples: [] s16.[silence, quiet_start] {
        data := chunk("data", string.{samples.count * size_of(s16), cast(*u8) samples.data});
        check_samples("one byte without its filler", riff(mono, one_byte, data), 8000, 1, ..samples);
        check_samples("one byte with its filler", riff(mono, one_byte, "\0", data), 8000, 1, ..samples);
        check_samples("one byte with and one without a filler", riff(mono, one_byte, "\0", one_byte, data), 8000, 1, ..samples);
        check_samples("one byte without and one with a filler", riff(mono, one_byte, one_byte, "\0", data), 8000, 1, ..samples);
        check_samples("one byte without its filler and zeros at the end", riff(mono, one_byte, data, "\0\0\0\0\0\0\0\0\0"), 8000, 1, ..samples);
    }

    LIKE_ANOTHER_CHUNK :: "\0x\0";
    LIKE_FOUR_CHUNKS :: "DDDD\x01\0\0\0x\0DDDD\x01\0\0\0x\0DDDD\x01\0\0\0x\0DDDD\x01\0\0\0x\0";
    SIZE_LIKE_A_LETTER :: 0x140;
    filled := join(LIKE_ANOTHER_CHUNK, LIKE_FOUR_CHUNKS, LIKE_FOUR_CHUNKS, LIKE_FOUR_CHUNKS, LIKE_FOUR_CHUNKS, LIKE_FOUR_CHUNKS);
    dots := alloc_string(SIZE_LIKE_A_LETTER - filled.count);
    memset(dots.data, #char ".", dots.count);
    check_samples("a missing filler before a chunk that looks like twenty others",
        riff(mono, one_byte, chunk("CCCC", join(filled, dots)), chunk("data", "\x01\x00\x02\x00")), 8000, 1, 1, 2);

    TWO_WAYS :: "AAAA!\0\0\0\0BBBB\x18\0\0\0........................";
    REPEATS :: 1000;
    parts := NewArray(REPEATS, string);
    for * parts it.* = TWO_WAYS;
    many := join(..parts);
    check_samples("a thousand chunks that can be read in two ways", riff(mono, many, chunk("data", "\x01\x00\x02\x00")), 8000, 1, 1, 2);
    reject("a thousand such chunks and no samples", riff(mono, many, "no chunk"), "cut short");
}

check_file_sizes :: () {
    body := join("WAVE", format(PCM, 2, 8000, 4, 16), chunk("data", "\x00\x80\x00\x40"));
    file_with :: (size: s64, body: string) -> [] u8 {
        return cast([] u8) join("RIFF", little(size, 4), body);
    }
    expected :: s16.[-32768, 16384];
    check_samples("a file without its size", file_with(0, body), 8000, 2, ..expected);
    check_samples("a file of unknown size", file_with(0xffff_ffff, body), 8000, 2, ..expected);
    check_samples("a size that is 4 bytes too large", file_with(body.count + 4, body), 8000, 2, ..expected);
    check_samples("a size that is 8 bytes too large", file_with(body.count + 8, body), 8000, 2, ..expected);
    check_samples("a tag behind the file", file_with(body.count, join(body, id3_tag())), 8000, 2, ..expected);
    check_samples("zeros behind the file", file_with(body.count, join(body, "\0\0\0")), 8000, 2, ..expected);

    reject("a size that is 9 bytes too large", file_with(body.count + 9, body), "cut short");
    reject("a missing sample", file_with(body.count, slice(body, 0, body.count - 2)), "cut short");
    reject("a size that ends inside the samples", file_with(body.count - 2, body), "goes on after the end");
    reject("the first bytes of a tag behind the file", file_with(body.count, join(body, "TAGtitle")), "goes on after the end");
    reject("other bytes behind the file", file_with(body.count, join(body, "more")), "goes on after the end");
    reject("a frame of two bytes for two channels", riff(format(PCM, 2, 8000, 2, 16), chunk("data", "\0\0\0\0")), "2 bytes for a frame that needs 4");
    reject("a frame of eight bytes for one float", riff(format(FLOAT, 1, 8000, 8, 32), chunk("data", "\0\0\0\0\0\0\0\0")), "8 bytes for a frame that needs 4");
}

main :: () {
    push_allocator(temp);
    check_samples("pcm-mono.wav", file("pcm-mono.wav"), 8000, 1, -32768, -1, 0, 32767);
    check_samples("pcm-stereo.wav", file("pcm-stereo.wav"), 44100, 2, -32768, 32767, -1, 0, 8192, -16384);
    reject("unsupported.wav", file("unsupported.wav"), "encoding 0x31");
    reject("truncated.wav", file("truncated.wav"), "cut short");
    reject("invalid.wav", file("invalid.wav"), "does not start like a WAV file");
    check_encodings();
    check_adpcm();
    check_chunks();
    check_missing_fillers();
    check_file_sizes();
    print("PASS WAV samples and boundaries\n");
}
