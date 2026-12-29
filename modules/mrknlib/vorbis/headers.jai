#scope_module

read_headers :: (reader: *Reader) -> valid: bool {
    cursor := first_page_of(reader.stream);
    if !read_identification(reader, *cursor) return false;
    _, found := next_packet(reader.stream, *cursor, .[]);
    if !found || !read_tables(reader, *cursor) return false;
    reader.first = cursor;
    return true;
}

#scope_file

first_page_of :: (stream: Stream) -> Cursor {
    page := read_page(stream.data, 0);
    while page.serial != stream.serial page = read_page(stream.data, page.end);
    return cursor_on(page);
}

read_identification :: (reader: *Reader, cursor: *Cursor) -> bool {
    VERSION :: 7;
    CHANNELS :: 11;
    SAMPLE_RATE :: 12;
    BLOCK_SIZES :: 28;
    END_MARK :: 29;
    SIZE :: 30;
    MOST_BLOCK_BITS :: 13;
    LEAST_BLOCK_BITS :: 6;

    bytes: [SIZE] u8;
    packet, found := next_packet(reader.stream, cursor, bytes);
    if !found || packet.size < SIZE return false;
    version := (cast(*u32) *bytes[VERSION]).*;
    sample_rate := (cast(*s32) *bytes[SAMPLE_RATE]).*;
    short_bits, long_bits := bytes[BLOCK_SIZES] & 15, bytes[BLOCK_SIZES] >> 4;
    if version || !bytes[CHANNELS] || sample_rate <= 0 || !(bytes[END_MARK] & 1) return false;
    if short_bits < LEAST_BLOCK_BITS || short_bits > long_bits || long_bits > MOST_BLOCK_BITS return false;
    reader.channels = bytes[CHANNELS];
    reader.sample_rate = sample_rate;
    reader.setup.block_sizes = .[1 << short_bits, 1 << long_bits];
    return true;
}

read_tables :: (reader: *Reader, cursor: *Cursor) -> bool {
    MARK :: "\x05vorbis";
    ahead := cursor.*;
    packet, found := next_packet(reader.stream, *ahead, .[]);
    if !found || packet.size < MARK.count return false;
    scratch := new_memory(MOST_SCRATCH);
    defer release(*scratch);
    bytes := take_array(*scratch, u8, packet.size + OVERREAD);
    if !bytes {
        reader.memory.ran_out = true;
        return false;
    }
    next_packet(reader.stream, cursor, bytes);
    if string.{MARK.count, bytes.data} != MARK return false;
    bits := Bits.{bytes.data, MARK.count * 8, packet.size * 8};
    return read_setup(*reader.setup, reader.channels, *reader.memory, *bits);
}
