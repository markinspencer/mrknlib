#scope_module

Encoding :: enum u16 {
    PCM        :: 0x1;
    MS_ADPCM   :: 0x2;
    FLOAT      :: 0x3;
    A_LAW      :: 0x6;
    MU_LAW     :: 0x7;
    IMA_ADPCM  :: 0x11;
    EXTENSIBLE :: 0xfffe;
}

Format :: struct {
    encoding: Encoding;
    channels: s64;
    sample_rate: s64;
    block_size: s64;
    sample_bits: s64;
    sample_size: s64;
}

find_samples :: (file: [] u8) -> format: Format, data: [] u8, error: string {
    if file.count < FIRST_CHUNK || !has_tag(file, 0, "RIFF") || !has_tag(file, 8, "WAVE") {
        return .{}, .[], "The data does not start like a WAV file.";
    }
    bytes, wrong_size := chunks_of(file);
    if wrong_size return .{}, .[], wrong_size;
    format: Format;
    samples: [] u8;
    found_samples := false;
    at := FIRST_CHUNK;
    while !ends_at(bytes, at) {
        body, damaged := read_chunk(bytes, at);
        if damaged return .{}, .[], damaged;
        if !found_samples && has_tag(bytes, at, "fmt ") {
            invalid: string;
            format, invalid = read_format(body);
            if invalid return .{}, .[], invalid;
        }
        if !found_samples && has_tag(bytes, at, "data") {
            if !format.channels return .{}, .[], "The WAV data has samples before their format.";
            samples = body;
            found_samples = true;
        }
        at = place_after(bytes, at + CHUNK_HEADER_SIZE, body.count);
    }
    if !found_samples return .{}, .[], ifx at < bytes.count then CUT_SHORT else "The WAV data has no samples.";
    return format, samples, "";
}

check_format :: (format: Format) -> error: string {
    if format.sample_rate < 1 || format.sample_rate > MOST_SAMPLE_RATE {
        return tprint("The WAV data has % samples per second. It can have 1 to %.", format.sample_rate, MOST_SAMPLE_RATE);
    }
    if format.channels > MOST_CHANNELS return tprint("The WAV data has % channels. It can have 1 to %.", format.channels, MOST_CHANNELS);

    size := format.sample_size;
    frame_size := format.channels * size;
    if format.encoding == {
        case .PCM;
            if size <= 8 return check_frame_size(format, frame_size);
        case .FLOAT;
            if size == 4 || size == 8 return check_frame_size(format, frame_size);
        case .A_LAW;  #through;
        case .MU_LAW;
            if size == 1 return check_frame_size(format, frame_size);
        case .MS_ADPCM; #through;
        case .IMA_ADPCM;
            if format.channels > 2 return "ADPCM in a WAV file can have one or two channels.";
            if format.sample_bits == 4 && frames_in(format.encoding, format.block_size, format.channels) return "";
        case;
            encoding := formatInt(cast(u16) format.encoding, base = 16);
            return tprint("The WAV data uses the encoding 0x%. Use PCM, float, A-law, mu-law or ADPCM.", encoding);
    }
    return tprint("The WAV data has % samples with % bits.", format.encoding, format.sample_bits);
}

#scope_file

FIRST_CHUNK :: 12;
CHUNK_HEADER_SIZE :: 8;
FORMAT_SIZE :: 16;
EXTENSIBLE_FORMAT_SIZE :: 40;
EXTENDED_ENCODING :: 24;
LEAST_STREAMED_SIZE :: 0x7fff_0000;
MOST_EXCESS :: CHUNK_HEADER_SIZE;
MOST_SAMPLE_RATE :: 384000;
MOST_CHANNELS :: 256;
CUT_SHORT :: "The WAV data is cut short.";

chunks_of :: (file: [] u8) -> [] u8, error: string {
    size := little32(file, 4);
    if !size || is_unknown(size) return file, "";
    end := CHUNK_HEADER_SIZE + size;
    if end > file.count + MOST_EXCESS return .[], CUT_SHORT;
    if end > file.count return file, "";
    if !blocks.is_tag_or_padding(array_view(file, end)) return .[], "The WAV data goes on after the end that it names.";
    return array_view(file, 0, end), "";
}

ends_at :: (bytes: [] u8, at: s64) -> bool {
    return bytes.count - at < CHUNK_HEADER_SIZE || blocks.is_tag_or_padding(array_view(bytes, at));
}

read_chunk :: (bytes: [] u8, at: s64) -> body: [] u8, error: string {
    FIRST_LETTER :: #char " ";
    LAST_LETTER :: #char "~";
    for at..at + 3 if bytes[it] < FIRST_LETTER || bytes[it] > LAST_LETTER return .[], "The WAV data has bytes that belong to no chunk.";
    first := at + CHUNK_HEADER_SIZE;
    size := little32(bytes, at + 4);
    available := bytes.count - first;
    if is_unknown(size) && has_tag(bytes, at, "data") size = available;
    if size > available return .[], CUT_SHORT;
    return array_view(bytes, first, size), "";
}

place_after :: (bytes: [] u8, first: s64, size: s64) -> s64 {
    end := first + size;
    size_is_odd := size & 1;
    if !size_is_odd || end == bytes.count return end;
    padded := end + 1;
    if ends_at(bytes, padded) return padded;
    _, damaged := read_chunk(bytes, padded);
    return ifx damaged then end else padded;
}

is_unknown :: (size: s64) -> bool {
    return size >= LEAST_STREAMED_SIZE;
}

check_frame_size :: (format: Format, frame_size: s64) -> error: string {
    if format.block_size == frame_size return "";
    return tprint("The WAV data has % bytes for a frame that needs %.", format.block_size, frame_size);
}

read_format :: (chunk: [] u8) -> Format, error: string {
    if chunk.count < FORMAT_SIZE return .{}, "The WAV data has an incomplete format.";
    format := Format.{
        encoding = xx little16(chunk, 0),
        channels = little16(chunk, 2),
        sample_rate = little32(chunk, 4),
        block_size = little16(chunk, 12),
        sample_bits = little16(chunk, 14),
        sample_size = (little16(chunk, 14) + 7) / 8
    };
    if !format.channels || !format.block_size || !format.sample_bits return .{}, "The WAV data has an incomplete format.";
    if format.encoding == .EXTENSIBLE {
        if chunk.count < EXTENSIBLE_FORMAT_SIZE return .{}, "The WAV data has an incomplete format.";
        format.encoding = xx little16(chunk, EXTENDED_ENCODING);
    }
    return format, "";
}

has_tag :: (bytes: [] u8, at: s64, tag: string) -> bool {
    return string.{tag.count, bytes.data + at} == tag;
}

little16 :: (bytes: [] u8, at: s64) -> s64 {
    return cast(s64) bytes[at] | ((cast(s64) bytes[at + 1]) << 8);
}

little32 :: (bytes: [] u8, at: s64) -> s64 {
    return little16(bytes, at) | (little16(bytes, at + 2) << 16);
}
