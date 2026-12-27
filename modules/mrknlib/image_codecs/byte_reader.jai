Byte_Reader :: struct {
    bytes: [] u8;
    at: s64;
    is_cut_short: bool;
}

read_byte :: (reader: *Byte_Reader) -> u8 {
    if reader.at >= reader.bytes.count {
        reader.is_cut_short = true;
        return 0;
    }
    reader.at += 1;
    return reader.bytes[reader.at - 1];
}

read_little16 :: (reader: *Byte_Reader) -> s64 {
    low := cast(s64) read_byte(reader);
    return low | ((cast(s64) read_byte(reader)) << 8);
}

read_big16 :: (reader: *Byte_Reader) -> s64 {
    high := cast(s64) read_byte(reader);
    return (high << 8) | read_byte(reader);
}

read_big32 :: (reader: *Byte_Reader) -> s64 {
    high := read_big16(reader);
    return (high << 16) | read_big16(reader);
}

remaining_bytes :: (reader: Byte_Reader) -> s64 {
    return reader.bytes.count - reader.at;
}

divide_up :: (count: s64, size: s64) -> s64 {
    return (count + size - 1) / size;
}
