#import "Basic";
#import "File";
#import "String";
files :: #import "File_Utilities";
Win :: #import "Windows";
Wav :: #import "Wav_File";
wave :: #import "mrknlib/wave";

check :: (ok: bool, action: string) {
    if ok return;
    print("FAIL %\n", action);
    exit(1);
}

decode :: (path: string) -> wave.Clip, string {
    bytes, read := read_entire_file(path);
    check(read, tprint("the fixture could not read %", path));
    defer free(bytes);
    clip, error := wave.decode(cast([] u8) bytes);
    return clip, error;
}

check_clip :: (path: string, frames: s64, channels, rate: s32, expected: [] float32) {
    clip, error := decode(path);
    check(!error && clip.samples.data != null, tprint("load % (%)", path, error));
    defer array_free(clip.samples);
    check(clip.frames == frames && clip.channels == channels && clip.sample_rate == rate &&
          clip.samples.count == expected.count, tprint("wrong metadata for % (%)", path, clip));
    for sample, i: expected {
        check(clip.samples[i] == sample, tprint("% sample % expected %, got %", path, i, sample, clip.samples[i]));
    }
    print("% frames=%, channels=%, % Hz, samples %\n", path, frames, channels, rate, clip.samples);
}

reject :: (path: string, label: string) {
    clip, error := decode(path);
    check(error.count > 0 && !clip.samples.data && !clip.samples.count && !clip.frames &&
          !clip.channels && !clip.sample_rate, tprint("% returned % %", label, clip, error));
    print("Rejected % (%)\n", label, error);
}

chunk :: (tag: string, parts: ..string) -> string {
    push_allocator(temp);
    bytes := join(..parts);
    size := cast(u32) bytes.count;
    return join(tag, string.{4, cast(*u8) *size}, bytes);
}

write_wave :: (path: string, chunks: ..string) {
    push_allocator(temp);
    check(write_entire_file(path, chunk("RIFF", "WAVE", join(..chunks))), "write WAV variant");
}

check_chunks :: () {
    path := tprint("variant-%.wav", Win.GetCurrentProcessId());
    check(!files.file_exists(path), "use a fresh path for WAV variants");

    header := Wav.Waveformatex.{1, 2, 192000, 768000, 4, 16, 0};
    fields := string.{size_of(Wav.Waveformatex), cast(*u8) *header};
    format := chunk("fmt ", fields);
    data := chunk("data", "\x00\x80\x00\x40");
    odd := chunk("JUNK", "abc");
    write_wave(path, odd, "\0", format, data);
    check_clip(path, 1, 2, 192000, float32.[-1.0, 0.5]);

    write_wave(path, format, data, odd);
    reject(path, "missing final pad");
    write_wave(path, format, data, "JUNK\xff\xff\xff\xff");
    reject(path, "oversized trailing chunk");
    write_wave(path, format, data, "JUNK");
    reject(path, "partial chunk header");
    write_wave(path, format, chunk("data", "\0\0"));
    reject(path, "partial stereo frame");
    write_wave(path, format, chunk("data", ""));
    reject(path, "empty sample data");
    write_wave(path, data, format);
    reject(path, "samples before format");
    write_wave(path, format, format, data);
    reject(path, "duplicate format");
    write_wave(path, format, data, data);
    reject(path, "duplicate sample data");

    header.nAvgBytesPerSec = 384000;
    write_wave(path, chunk("fmt ", fields), data);
    reject(path, "incorrect byte rate");
    header.nSamplesPerSec = 192001;
    header.nAvgBytesPerSec = 768004;
    write_wave(path, chunk("fmt ", fields), data);
    reject(path, "sample rate above 192000 Hz");
    check(file_delete(path), "delete WAV variant");
}

main :: () {
    NEGATIVE_STEP :: cast(float32) -0.000030517578125;
    PEAK :: cast(float32) 0.999969482421875;
    check_clip("pcm-mono.wav", 4, 1, 8000, float32.[-1.0, NEGATIVE_STEP, 0.0, PEAK]);
    check_clip("pcm-stereo.wav", 3, 2, 44100, float32.[-1.0, PEAK, NEGATIVE_STEP, 0.0, 0.25, -0.5]);
    for path: string.["unsupported.wav", "truncated.wav", "invalid.wav"] {
        check(files.file_exists(path), tprint("missing fixture %", path));
    }
    reject("unsupported.wav", "unsigned 8-bit PCM");
    reject("truncated.wav", "truncated stereo");
    reject("invalid.wav", "non-WAV input");
    check_chunks();
    print("PASS WAV samples and boundaries\n");
}
