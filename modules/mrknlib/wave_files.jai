load_wave :: (file_name: string) -> Wave, string {
    wave, error := read_wave(file_name);
    return wave, reported(error);
}

load_wave_from_memory :: (file_type: string, file_data: [] u8) -> Wave, string {
    if !file_data return .{}, "It has no bytes.";
    if detect_sound_type(file_type, file_data) == {
        case .WAV;  return decode(file_data, wav.open, wav.read, wav.close);
        case .QOA;  return decode(file_data, qoa.open, qoa.read, qoa.close);
        case .FLAC; return decode(file_data, flac.open, flac.read, flac.close);
        case .MP3;  return decode(file_data, mp3.open, mp3.read, mp3.close);
        case .OGG;  return decode(file_data, vorbis.open, vorbis.read, vorbis.close);
        case .XM;   #through;
        case .MOD;  return .{}, "XM and MOD files hold music. Use load_music_stream().";
    }
    return .{}, "The bytes do not start like a known sound file.";
}

export_wave :: (wave: Wave, file_name: string) -> bool, string {
    bytes, error := encode(wave, type_named(extension_of(file_name)));
    if error return false, reported(tprint("Could not export %. %", file_name, error));
    defer if bytes.data != wave.data.data array_free(bytes);
    written, unwritable := save_file_data(file_name, bytes);
    return written, unwritable;
}

#scope_module

Sound_Type :: enum {
    UNKNOWN;
    WAV;
    QOA;
    FLAC;
    MP3;
    OGG;
    RAW;
    XM;
    MOD;
}

read_wave :: (file_name: string) -> Wave, error: string {
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);
    wave, error := load_wave_from_memory(extension_of(file_name), bytes);
    if error return .{}, tprint("Could not load %. %", file_name, error);
    return wave, "";
}

detect_sound_type :: (file_type: string, file_data: [] u8) -> Sound_Type {
    for SIGNATURES if String.begins_with(cast(string) file_data, it.text) return it.type;
    return type_named(file_type);
}

#scope_file

#import "Basic";
String :: #import "String";
blocks :: #import "mrknlib/sound_blocks";
flac :: #import "mrknlib/flac";
mp3 :: #import "mrknlib/mp3";
qoa :: #import "mrknlib/qoa";
vorbis :: #import "mrknlib/vorbis";
wav :: #import "mrknlib/wave";

Name :: struct {
    text: string;
    type: Sound_Type;
}

SIGNATURES :: Name.[.{"RIFF", .WAV}, .{"qoaf", .QOA}, .{"fLaC", .FLAC}, .{"OggS", .OGG}, .{"Extended Module: ", .XM}];
EXTENSIONS :: Name.[.{"wav", .WAV}, .{"qoa", .QOA}, .{"flac", .FLAC}, .{"mp3", .MP3}, .{"ogg", .OGG}, .{"raw", .RAW}, .{"xm", .XM}, .{"mod", .MOD}];

LEAST_CAPACITY :: 1 << 20;
LIKELY_EXPANSION :: 16;
WAV_HEADER_SIZE :: 44;

type_named :: (file_type: string) -> Sound_Type {
    name := file_type;
    if String.begins_with(name, ".") name = String.slice(name, 1, name.count - 1);
    for EXTENSIONS if String.equal_nocase(it.text, name) return it.type;
    return .UNKNOWN;
}

decode :: (file_data: [] u8, open: (bytes: [] u8) -> ($Reader, string),
           read: (reader: *Reader, samples: [] Reader.Sample) -> s64, close: (reader: *Reader)) -> Wave, error: string {
    reader, invalid := open(file_data);
    if invalid return .{}, invalid;
    defer close(*reader);

    frame_size := cast(s64) reader.channels * size_of(Reader.Sample);
    if reader.frame_count > MOST_SAMPLE_BYTES / frame_size return .{}, "It has more than 2 GiB of samples.";
    capacity := min(reader.frame_count, max(file_data.count * LIKELY_EXPANSION, LEAST_CAPACITY) / frame_size);
    wave, error := allocate_wave(capacity, reader.sample_rate, size_of(Reader.Sample) * 8, reader.channels);
    if error return .{}, error;

    done := 0;
    while true {
        rest := array_view(wave.data, done * frame_size);
        frames := read(*reader, .{rest.count / size_of(Reader.Sample), xx rest.data});
        done += frames;
        if blocks.stopped_at_damage(*reader, rest.count / frame_size, frames) {
            unload_wave(wave);
            return .{}, tprint("It is damaged after % of % frames.", done, reader.frame_count);
        }
        if done == reader.frame_count return wave, "";
        larger: Wave;
        larger, error = allocate_wave(min(reader.frame_count, done * 2), wave.sample_rate, wave.sample_size, wave.channels);
        if !error memcpy(larger.data.data, wave.data.data, wave.data.count);
        unload_wave(wave);
        if error return .{}, error;
        wave = larger;
    }
    return .{}, "";
}

encode :: (wave: Wave, type: Sound_Type) -> [] u8, error: string {
    samples, invalid := samples_of(wave);
    if invalid return .[], invalid;
    if type == {
        case .RAW; return samples, "";
        case .WAV; return encode_wav(wave, samples);
        case .QOA;
            if wave.sample_size != 16 return .[], tprint("QOA files need samples with 16 bits, not %. Use wave_format() first.", wave.sample_size);
            return qoa.encode(.{samples.count / 2, xx samples.data}, wave.channels, wave.sample_rate);
    }
    return .[], "Use a name that ends with .wav, .qoa or .raw.";
}

encode_wav :: (wave: Wave, samples: [] u8) -> [] u8, error: string {
    if wave.channels > 0xffff return .[], tprint("WAV files cannot have % channels.", wave.channels);
    PCM :: 1;
    FLOAT :: 3;
    padding := samples.count & 1;
    size := WAV_HEADER_SIZE + samples.count + padding;
    bytes := [] u8.{size, alloc(size)};
    if !bytes.data return .[], NO_MEMORY_FOR_SAMPLES;

    frame_size := wave.channels * wave.sample_size / 8;
    end := bytes.data;
    put_text(*end, "RIFF");
    put(*end, cast(u32) (size - 8));
    put_text(*end, "WAVEfmt ");
    put(*end, cast(u32) 16);
    put(*end, cast(u16) ifx wave.sample_size == 32 then FLOAT else PCM);
    put(*end, cast(u16) wave.channels);
    put(*end, wave.sample_rate);
    put(*end, wave.sample_rate * frame_size);
    put(*end, cast,trunc(u16) frame_size);
    put(*end, cast(u16) wave.sample_size);
    put_text(*end, "data");
    put(*end, cast(u32) samples.count);
    memcpy(end, samples.data, samples.count);
    if padding bytes[size - 1] = 0;
    return bytes, "";
}

put :: (end: **u8, value: $Number) {
    (cast(*Number) end.*).* = value;
    end.* += size_of(Number);
}

put_text :: (end: **u8, text: string) {
    memcpy(end.*, text.data, text.count);
    end.* += text.count;
}
