Clip :: struct {
    samples: [] float32;
    frames: s64;
    channels, sample_rate: s32;
}

load :: (path: string) -> Clip, string {
    if !path return .{}, "Provide a WAV file path.";
    for byte: path if !byte return .{}, "Sound path cannot contain a null byte.";

    file := SDL_IOFromFile(temp_c_string(path), "rb");
    if !file return .{}, tprint("Could not open % (%).", path, to_string(SDL_GetError()));
    defer SDL_CloseIO(file);

    size := SDL_GetIOSize(file);
    if size <= 0 || size > 64*1024*1024 return .{}, "Expected a nonempty WAV file up to 64 MiB.";
    data := cast(*u8) alloc(size);
    if !data return .{}, "Could not allocate memory for the WAV file.";
    defer free(data);
    bytes := cast(u64) size;
    if SDL_ReadIO(file, data, bytes) != bytes return .{}, "Incomplete WAV file.";

    clip, error := decode(.{size, data});
    if error return .{}, tprint("Could not load %. %", path, error);
    return clip, "";
}

#scope_file

#import "Basic";
#import "Extensions/SDL3";
Str :: #import "String";

le16 :: inline (bytes: *u8) -> s64 {
    return (cast(s64) bytes[0]) | ((cast(s64) bytes[1]) << 8);
}

le32 :: inline (bytes: *u8) -> s64 {
    return le16(bytes) | (le16(bytes + 2) << 16);
}

decode :: (file: string) -> Clip, string {
    if file.count < 12 || Str.slice(file, 0, 4) != "RIFF" || Str.slice(file, 8, 4) != "WAVE" {
        return .{}, "Expected a little-endian RIFF/WAVE file.";
    }
    if le32(file.data + 4) != file.count - 8 return .{}, "RIFF size does not match the file length.";

    format, pcm: string;
    offset := 12;
    while offset < file.count {
        if file.count - offset < 8 return .{}, "Incomplete WAV chunk header.";
        tag := Str.slice(file, offset, 4);
        size := le32(file.data + offset + 4);
        offset += 8;
        padded := size + (size & 1);
        if padded > file.count - offset return .{}, "Incomplete WAV chunk or missing padding.";

        if tag == "fmt " {
            if format return .{}, "Duplicate WAV format chunk.";
            if size != 16 && size != 18 return .{}, "Expected a 16 or 18 byte PCM format chunk.";
            format = Str.slice(file, offset, size);
        } else if tag == "data" {
            if !format return .{}, "Expected a WAV format chunk before the samples.";
            if pcm return .{}, "Duplicate WAV data chunk.";
            if !size return .{}, "Expected at least one WAV sample frame.";
            pcm = Str.slice(file, offset, size);
        }
        offset += padded;
    }
    if !pcm return .{}, "Missing WAV data chunk.";

    if le16(format.data) != 1 || le16(format.data + 14) != 16 ||
       (format.count == 18 && le16(format.data + 16) != 0) {
        return .{}, "Expected 16-bit PCM WAV without extensions.";
    }
    channels := le16(format.data + 2);
    if channels != 1 && channels != 2 return .{}, "Expected mono or stereo WAV.";
    rate := le32(format.data + 4);
    if rate < 8000 || rate > 192000 return .{}, "Expected a WAV sample rate of 8000 to 192000 Hz.";
    frame_bytes := channels * 2;
    if le16(format.data + 12) != frame_bytes || le32(format.data + 8) != rate * frame_bytes {
        return .{}, "Incorrect WAV frame size or byte rate.";
    }
    if pcm.count % frame_bytes return .{}, "Incomplete WAV sample frame.";

    count := pcm.count / 2;
    output := cast(*float32) alloc(count * size_of(float32));
    if !output return .{}, "Could not allocate memory for the WAV samples.";
    samples: [] float32 = .{count, output};
    input := cast(*s16) pcm.data;
    for *sample, i: samples sample.* = (cast(float32) input[i]) / 32768.0;
    return .{samples, pcm.count / frame_bytes, cast(s32) channels, cast(s32) rate}, "";
}
