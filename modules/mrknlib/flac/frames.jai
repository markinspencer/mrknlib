#scope_module

decode_block :: (reader: *Reader) -> bool {
    if reader.next.frame != reader.position {
        reader.next = nearest_place(reader);
        if decode_next(reader) && holds_position(reader) return true;
        reader.next = .{};
    }
    while decode_next(reader) if holds_position(reader) return true;
    return false;
}

decode_next :: (reader: *Reader) -> bool {
    bytes := array_view(reader.data, reader.next.byte);
    header, valid := read_header(reader, reader.next.byte);
    if !valid || header.first_frame != reader.next.frame return false;

    bits := bits_of(array_view(bytes, header.size));
    for channel: 0..reader.channels - 1 {
        extra_bits := ifx holds_difference(header.layout, channel) then 1 else 0;
        if !decode_channel(*bits, plane(reader, channel, header.frame_count), reader.sample_bits + extra_bits) return false;
    }
    CHECKSUM_SIZE :: 2;
    size := bytes_taken(bits, bytes.data) + CHECKSUM_SIZE;
    if bytes.count < size || checksum16(array_view(bytes, 0, size)) return false;

    write_samples(reader, header);
    reader.next.byte += size;
    reader.next.frame += header.frame_count;
    return true;
}

plane :: (reader: *Reader, channel: s64, frames: s64) -> [] s32 {
    size := MOST_ORDER + reader.most_frames;
    return array_view(reader.planes.samples, channel * size + MOST_ORDER, frames);
}

#scope_file

holds_position :: (reader: *Reader) -> bool {
    offset := reader.position - reader.block.first_frame;
    return offset >= 0 && offset < reader.block.frame_count;
}

holds_difference :: (layout: Channel_Layout, channel: s64) -> bool {
    if layout == .SIDE_RIGHT return channel == 0;
    return layout != .INDEPENDENT && channel == 1;
}

decode_channel :: (bits: *Bits, samples: [] s32, sample_bits: s64) -> bool {
    CONSTANT :: 0;
    VERBATIM :: 1;
    FIXED :: 8;
    LINEAR :: 32;

    type, ok := take(bits, 8);
    if !ok || type & 0x80 return false;
    wasted_bits := 0;
    if type & 1 {
        zeros, found := take_zeros(bits);
        if !found || zeros + 1 >= sample_bits return false;
        wasted_bits = zeros + 1;
    }
    kind, used_bits := type >> 1, sample_bits - wasted_bits;
    decoded := false;
    if kind == CONSTANT {
        value: s64;
        value, decoded = take_signed(bits, used_bits);
        for * samples it.* = cast(s32) value;
    }
    else if kind == VERBATIM decoded = take_samples(bits, samples, used_bits);
    else if kind >= LINEAR decoded = decode_linear(bits, samples, used_bits, kind - LINEAR + 1);
    else if kind >= FIXED decoded = decode_fixed(bits, samples, used_bits, kind - FIXED);

    if decoded && wasted_bits for * samples it.* <<= wasted_bits;
    return decoded;
}
