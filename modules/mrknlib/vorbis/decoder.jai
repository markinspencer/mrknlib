#scope_module

Decoder :: struct {
    packet: [] u8;
    channels: [] Channel;
    mixed: [] float32;
    work: [] float32;
    joined: [] float32;
    spectra: [] *float32;
    classes: [] u8;
    transforms: [2] Transform;
    quarter_before: s64;
}

Channel :: struct {
    is_heard: bool;
    is_read: bool;
    shape: Shape;
    spectrum: [] float32;
    before: [] float32;
}

prepare_decoder :: (reader: *Reader) -> bool {
    memory, decoder := *reader.memory, *reader.decoder;
    channels := cast(s64) reader.channels;
    most_lines := reader.setup.block_sizes[1] / 2;
    decoder.packet = take_array(memory, u8, most_packet_size(channels, most_lines) + OVERREAD);
    decoder.channels = take_array(memory, Channel, channels);
    for * decoder.channels {
        it.spectrum = take_array(memory, float32, most_lines);
        it.before = take_array(memory, float32, most_lines / 2);
    }
    decoder.mixed = take_array(memory, float32, most_lines * channels);
    decoder.work = take_array(memory, float32, most_lines);
    decoder.joined = take_array(memory, float32, most_lines);
    decoder.spectra = take_array(memory, *float32, channels);
    decoder.classes = take_array(memory, u8, most_lines * channels);
    for * decoder.transforms prepare_transform(it, reader.setup.block_sizes[it_index], memory);
    reader.block.samples = take_array(memory, reader.Sample, most_lines * channels);
    return !memory.ran_out;
}

decode_block :: (reader: *Reader) -> bool {
    first_granule := max(reader.start, 0);
    wanted := first_granule + reader.position;
    if reader.next.granule != wanted approach(reader, wanted);
    while true {
        first := reader.next.granule;
        if !decode_next(reader) return false;
        if reader.next.granule > wanted {
            reader.block.first_frame = first - first_granule;
            reader.block.frame_count = reader.next.granule - first;
            return true;
        }
    }
    return false;
}

#scope_file

most_packet_size :: (channels: s64, lines: s64) -> s64 {
    MOST :: 1024 * 1024;
    MOST_CODE_BYTES :: 4;
    MOST_CODES_PER_LINE :: 9;
    MOST_HEAD_CODES :: 2;
    codes := MOST_CODES_PER_LINE * lines + MOST_POSTS + MOST_PARTS + MOST_HEAD_CODES;
    return min(channels * codes * MOST_CODE_BYTES, MOST);
}

decode_next :: (reader: *Reader) -> bool {
    decoder := *reader.decoder;
    packet, found := next_packet(reader.stream, *reader.next.cursor, decoder.packet);
    if !found return false;
    mode := mode_of(reader.setup, packet);
    if mode {
        bits := Bits.{decoder.packet.data, mode.head_size, min(packet.size, decoder.packet.count - OVERREAD) * 8};
        quarter := mode.block_size / 4;
        decode_sound(reader, mode, *bits);
        if decoder.quarter_before reader.next.granule += decoder.quarter_before + quarter;
        decoder.quarter_before = quarter;
    }
    return is_in_step(reader, packet, reader.next.granule);
}

decode_sound :: (reader: *Reader, mode: *Mode, bits: *Bits) {
    decoder := *reader.decoder;
    mapping := mode.mapping;
    line_count := mode.block_size / 2;
    for * channel, index: decoder.channels {
        floor := mapping.submaps[mapping.submap_of_channel[index]].floor;
        channel.is_heard = read_shape(floor, bits, *channel.shape);
        channel.is_read = channel.is_heard;
        memset(channel.spectrum.data, 0, line_count * size_of(float32));
    }
    for mapping.couplings {
        first, second := *decoder.channels[it.magnitude], *decoder.channels[it.angle];
        if first.is_read || second.is_read first.is_read, second.is_read = true;
    }
    for 0..mapping.submaps.count - 1 read_spectra(decoder, mapping, it, bits, line_count);
    for < 0..mapping.couplings.count - 1 uncouple(decoder, mapping.couplings[it], line_count);
    for channel: 0..decoder.channels.count - 1 finish_channel(reader, mode, channel);
}

read_spectra :: (decoder: *Decoder, mapping: *Mapping, submap_index: s64, bits: *Bits, line_count: s64) {
    residue := mapping.submaps[submap_index].residue;
    is_interleaved := residue.kind == .INTERLEAVED;
    is_read := false;
    count := 0;
    for * channel, index: decoder.channels {
        if mapping.submap_of_channel[index] != submap_index continue;
        if channel.is_read is_read = true;
        else if !is_interleaved continue;
        decoder.spectra[count] = channel.spectrum.data;
        count += 1;
    }
    if !is_read return;
    spectra := array_view(decoder.spectra, 0, count);
    if !is_interleaved || count == 1 {
        add_residue(residue, bits, spectra, line_count, decoder.classes.data);
        return;
    }
    mixed: [1] *float32 = .[decoder.mixed.data];
    memset(decoder.mixed.data, 0, line_count * count * size_of(float32));
    add_residue(residue, bits, mixed, line_count * count, decoder.classes.data);
    for spectrum, index: spectra for 0..line_count - 1 spectrum[it] = decoder.mixed.data[it * count + index];
}

uncouple :: (decoder: *Decoder, coupling: Coupling, line_count: s64) {
    magnitudes := decoder.channels[coupling.magnitude].spectrum.data;
    angles := decoder.channels[coupling.angle].spectrum.data;
    for 0..line_count - 1 {
        magnitude, angle := magnitudes[it], angles[it];
        change := ifx magnitude > 0 then angle else -angle;
        magnitudes[it] = ifx angle > 0 then magnitude else magnitude + change;
        angles[it] = ifx angle > 0 then magnitude - change else magnitude;
    }
}

finish_channel :: (reader: *Reader, mode: *Mode, index: s64) {
    decoder := *reader.decoder;
    channel := *decoder.channels[index];
    quarter, before := mode.block_size / 4, decoder.quarter_before;
    spectrum := array_view(channel.spectrum, 0, quarter * 2);
    if channel.is_heard {
        floor := mode.mapping.submaps[mode.mapping.submap_of_channel[index]].floor;
        apply_shape(floor, mode.transform_index, *channel.shape, spectrum);
        to_time(*decoder.transforms[mode.transform_index], spectrum.data, decoder.work.data);
    }
    else memset(spectrum.data, 0, spectrum.count * size_of(float32));

    if before {
        shorter := ifx min(before, quarter) * 4 == decoder.transforms[0].size then 0 else 1;
        window := decoder.transforms[shorter].window.data;
        join_blocks(channel.before.data, before, spectrum.data, quarter, window, decoder.joined.data);
        samples := reader.block.samples.data + index;
        write_samples(decoder.joined.data, before + quarter, samples, decoder.channels.count);
    }
    memcpy(channel.before.data, spectrum.data + quarter, quarter * size_of(float32));
}

#import "Basic";
