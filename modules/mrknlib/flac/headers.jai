#scope_module

Channel_Layout :: enum u8 {
    INDEPENDENT :: 0;
    LEFT_SIDE   :: 8;
    SIDE_RIGHT  :: 9;
    MIDDLE_SIDE :: 10;
}

Header :: struct {
    size: s64;
    first_frame: s64;
    frame_count: s64;
    layout: Channel_Layout;
}

read_stream_info :: (bytes: [] u8) -> Reader, error: string {
    if bytes.count < 4 || cast(string) array_view(bytes, 0, 4) != "fLaC" return .{}, "The data does not start like a FLAC file.";
    data := array_view(bytes, 4);

    reader: Reader;
    first, last := true, false;
    while !last {
        if data.count < BLOCK_HEADER_SIZE return .{}, CUT_SHORT;
        last = (data[0] & 0x80) != 0;
        type := data[0] & 0x7f;
        size := big(data, 1, 3);
        if data.count - BLOCK_HEADER_SIZE < size return .{}, CUT_SHORT;
        if first {
            if type != STREAM_INFO || size < STREAM_INFO_SIZE return .{}, "The FLAC data does not describe its samples.";
            error: string;
            reader, error = parse_stream_info(array_view(data, BLOCK_HEADER_SIZE));
            if error return .{}, error;
        }
        first = false;
        data = array_view(data, BLOCK_HEADER_SIZE + size);
    }
    if !data return .{}, CUT_SHORT;
    reader.data = data;
    return reader, "";
}

read_header :: (reader: *Reader, at: s64) -> Header, ok: bool {
    bytes := array_view(reader.data, at, min(MOST_HEADER_SIZE, reader.data.count - at));
    if bytes.count < LEAST_HEADER_SIZE || bytes[0] != 0xff || (bytes[1] & 0xfe) != 0xf8 return .{}, false;
    block_code, rate_code := bytes[2] >> 4, bytes[2] & 15;
    layout_code, size_code := bytes[3] >> 4, (bytes[3] >> 1) & 7;
    if !block_code || rate_code == 15 || layout_code > 10 || (bytes[3] & 1) return .{}, false;
    channels := ifx layout_code < 8 then cast(s64) layout_code + 1 else 2;
    sample_bits := ifx size_code then SAMPLE_BITS[size_code] else reader.sample_bits;
    if channels != reader.channels || sample_bits != reader.sample_bits return .{}, false;

    number, number_size := read_number(array_view(bytes, 4));
    if !number_size return .{}, false;
    header := Header.{
        size = 4 + number_size,
        layout = ifx layout_code < 8 then .INDEPENDENT else cast(Channel_Layout) layout_code
    };
    block_size := ifx block_code == 6 then 1 else ifx block_code == 7 then 2 else 0;
    rate_size := ifx rate_code == 12 then 1 else ifx rate_code == 13 || rate_code == 14 then 2 else 0;
    if bytes.count < header.size + block_size + rate_size + 1 return .{}, false;
    header.frame_count = ifx block_size then big(bytes, header.size, block_size) + 1 else BLOCK_FRAMES[block_code];
    header.size += block_size + rate_size + 1;

    if checksum8(array_view(bytes, 0, header.size)) || header.frame_count > reader.most_frames return .{}, false;
    has_block_number := reader.numbers_blocks && !(bytes[1] & 1);
    header.first_frame = ifx has_block_number then number * reader.most_frames else number;
    return header, true;
}

big :: (bytes: [] u8, at: s64, size: s64) -> s64 {
    value := 0;
    for at..at + size - 1 value = (value << 8) | bytes[it];
    return value;
}

#scope_file

BLOCK_HEADER_SIZE :: 4;
STREAM_INFO :: 0;
STREAM_INFO_SIZE :: 34;
LEAST_HEADER_SIZE :: 6;
MOST_HEADER_SIZE :: 16;
CUT_SHORT :: "The FLAC data is cut short.";
BLOCK_FRAMES :: s64.[0, 192, 576, 1152, 2304, 4608, 0, 0, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768];
SAMPLE_BITS :: s64.[0, 8, 12, 0, 16, 20, 24, 0];

parse_stream_info :: (info: [] u8) -> Reader, error: string {
    MOST_SAMPLE_BITS :: 24;
    packed := big(info, 10, 8);
    reader := Reader.{
        frame_count = packed & 0xf_ffff_ffff,
        channels = cast(s32) (((packed >> 41) & 7) + 1),
        sample_rate = cast(s32) ((packed >> 44) & 0xf_ffff),
        sample_bits = ((packed >> 36) & 31) + 1,
        numbers_blocks = big(info, 0, 2) == big(info, 2, 2),
        most_frames = big(info, 2, 2)
    };
    if !reader.sample_rate return .{}, "The FLAC data has no sample rate.";
    if reader.sample_bits > MOST_SAMPLE_BITS {
        return .{}, tprint("The FLAC data has samples with % bits. They can have up to %.", reader.sample_bits, MOST_SAMPLE_BITS);
    }
    if reader.sample_bits < 4 || !reader.most_frames return .{}, "The FLAC data has an invalid description of its samples.";
    return reader, "";
}

read_number :: (bytes: [] u8) -> number: s64, size: s64 {
    first := cast(s64) bytes[0];
    if first < 0x80 return first, 1;
    size := 2;
    while size < 8 && first & (0x80 >> cast(u64) size) size += 1;
    if first < 0xc0 || size == 8 || bytes.count < size return 0, 0;
    number := first & (0x7f >> cast(u64) size);
    for 1..size - 1 {
        if (bytes[it] & 0xc0) != 0x80 return 0, 0;
        number = (number << 6) | (bytes[it] & 0x3f);
    }
    return number, size;
}
