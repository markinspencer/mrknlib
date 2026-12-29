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
    at := FIRST_CHUNK;
    while bytes.count - at >= CHUNK_HEADER_SIZE {
        body := at + CHUNK_HEADER_SIZE;
        size := little32(bytes, at + 4);
        available := bytes.count - body;
        is_data := has_tag(bytes, at, "data");
        if is_data && is_unknown(size) size = available;
        if size > available return .{}, .[], CUT_SHORT;

        chunk := array_view(bytes, body, size);
        if is_data {
            if !format.channels return .{}, .[], "The WAV data has samples before their format.";
            return format, chunk, "";
        }
        if has_tag(bytes, at, "fmt ") {
            error: string;
            format, error = read_format(chunk);
            if error return .{}, .[], error;
        }
        at = body + size + (size & 1);
    }
    return .{}, .[], ifx at < bytes.count then CUT_SHORT else "The WAV data has no samples.";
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
MOST_SAMPLE_RATE :: 384000;
MOST_CHANNELS :: 256;
CUT_SHORT :: "The WAV data is cut short.";

chunks_of :: (file: [] u8) -> [] u8, error: string {
    size := little32(file, 4);
    if !size || is_unknown(size) return file, "";
    end := CHUNK_HEADER_SIZE + size;
    if end > file.count return .[], CUT_SHORT;
    if !blocks.is_tag_or_padding(array_view(file, end)) return .[], "The WAV data goes on after the end that it names.";
    return array_view(file, 0, end), "";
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
