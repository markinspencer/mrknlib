Codebook :: struct {
    dimensions, entry_count: s64;
    vectors: Vectors;
}

Vectors :: enum {
    NONE;
    GRID;
    LIST;
}

BLOCK_FRAMES :: 32;

vorbis_file :: (book: Codebook) -> [] u8 {
    FIRST_PAGE :: 2;
    LAST_PAGE :: 4;
    comment := cast([] u8) "\x03vorbis\0\0\0\0\0\0\0\0\x01";
    sound := sound_packet();
    return joined(ogg_page(FIRST_PAGE, 0, identification_packet()), ogg_page(0, 0, comment), ogg_page(0, 0, setup_packet(book)),
                  ogg_page(0, 0, sound), ogg_page(LAST_PAGE, BLOCK_FRAMES, sound));
}

#scope_file

BLOCK_BITS :: 6;
LINES :: 32;

Bit_Writer :: struct {
    bytes: [..] u8;
    count: s64;
}

new_writer :: () -> Bit_Writer {
    bits: Bit_Writer;
    bits.bytes.allocator = temp;
    return bits;
}

put :: (bits: *Bit_Writer, width: s64, values: ..s64) {
    for value: values for 0..width - 1 {
        if !(bits.count % 8) array_add(*bits.bytes, 0);
        if value & (1 << it) bits.bytes[bits.count / 8] |= cast(u8) (1 << (bits.count % 8));
        bits.count += 1;
    }
}

put_text :: (bits: *Bit_Writer, text: string) {
    for text put(bits, 8, it);
}

identification_packet :: () -> [] u8 {
    VERSION :: 0;
    CHANNELS :: 1;
    SAMPLE_RATE :: 8000;
    NO_BIT_RATE :: 0;
    bits := new_writer();
    put_text(*bits, "\x01vorbis");
    put(*bits, 32, VERSION);
    put(*bits, 8, CHANNELS);
    put(*bits, 32, SAMPLE_RATE, NO_BIT_RATE, NO_BIT_RATE, NO_BIT_RATE);
    put(*bits, 4, BLOCK_BITS, BLOCK_BITS);
    put(*bits, 1, 1);
    return bits.bytes;
}

setup_packet :: (book: Codebook) -> [] u8 {
    bits := new_writer();
    put_text(*bits, "\x05vorbis");
    put_count(*bits, 8, 2);
    put_codebook(*bits, .{1, 2, .NONE});
    put_codebook(*bits, book);
    put_count(*bits, 6, 1);
    put(*bits, 16, 0);
    put_line_floor(*bits);
    put_residue(*bits);
    put_mapping(*bits);
    put_mode(*bits);
    put(*bits, 1, 1);
    return bits.bytes;
}

sound_packet :: () -> [] u8 {
    IS_SOUND :: 0;
    IS_HEARD :: 1;
    HEIGHT :: 200;
    bits := new_writer();
    put(*bits, 1, IS_SOUND, IS_HEARD);
    put(*bits, 8, HEIGHT, HEIGHT);
    put(*bits, 64, 0);
    return bits.bytes;
}

put_count :: (bits: *Bit_Writer, width: s64, count: s64) {
    put(bits, width, count - 1);
}

put_codebook :: (bits: *Bit_Writer, book: Codebook) {
    MARK :: 0x564342;
    CODE_SIZE :: 1;
    ONE :: 0x6280_0001;
    VALUE_BITS :: 1;
    put(bits, 24, MARK);
    put(bits, 16, book.dimensions);
    put(bits, 24, book.entry_count);
    put(bits, 1, 0, 0);
    for 1..book.entry_count put_count(bits, 5, CODE_SIZE);
    put(bits, 4, cast(s64) book.vectors);
    if book.vectors == .NONE return;
    put(bits, 32, ONE, ONE);
    put_count(bits, 4, VALUE_BITS);
    put(bits, 1, 0);
    for 1..book.entry_count * book.dimensions put(bits, VALUE_BITS, it & 1);
}

put_line_floor :: (bits: *Bit_Writer) {
    LINE_FLOOR :: 1;
    put_count(bits, 6, 1);
    put(bits, 16, LINE_FLOOR);
    put(bits, 5, 0);
    put_count(bits, 2, 1);
    put(bits, 4, BLOCK_BITS - 1);
}

put_residue :: (bits: *Bit_Writer) {
    SCATTERED :: 0;
    CLASSIFIER :: 0;
    TESTED_BOOK :: 1;
    put_count(bits, 6, 1);
    put(bits, 16, SCATTERED);
    put(bits, 24, 0, LINES);
    put_count(bits, 24, LINES);
    put_count(bits, 6, 1);
    put(bits, 8, CLASSIFIER);
    put(bits, 3, 1);
    put(bits, 1, 0);
    put(bits, 8, TESTED_BOOK);
}

put_mapping :: (bits: *Bit_Writer) {
    put_count(bits, 6, 1);
    put(bits, 16, 0);
    put(bits, 1, 0, 0);
    put(bits, 2, 0);
    put(bits, 8, 0, 0, 0);
}

put_mode :: (bits: *Bit_Writer) {
    put_count(bits, 6, 1);
    put(bits, 1, 0);
    put(bits, 16, 0, 0);
    put(bits, 8, 0);
}

ogg_page :: (kind: s64, granule: s64, packet: [] u8) -> [] u8 {
    CHECKSUM :: 22;
    SERIAL :: 1;
    bits := new_writer();
    put_text(*bits, "OggS\0");
    put(*bits, 8, kind);
    put(*bits, 64, granule);
    put(*bits, 32, SERIAL, 0, 0);
    put(*bits, 8, 1, packet.count);
    for packet put(*bits, 8, it);
    sum := page_checksum(bits.bytes);
    memcpy(bits.bytes.data + CHECKSUM, *sum, size_of(u32));
    return bits.bytes;
}

page_checksum :: (page: [] u8) -> u32 {
    sum: u32;
    for page {
        sum ^= (cast(u32) it) << 24;
        for 1..8 sum = ifx sum & 0x8000_0000 then (sum << 1) ^ 0x04c1_1db7 else sum << 1;
    }
    return sum;
}
