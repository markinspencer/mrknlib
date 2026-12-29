#scope_module

MOST_FRAME_SIZE :: MOST_FREE_SIZE + 4;

Decoder :: struct {
    allocator: Allocator;
    places: Places;
    main: [MOST_KEPT + MOST_FRAME_SIZE + MOST_OVERREAD] u8;
    known: s64;
    band_places: [MOST_CHANNELS][MOST_BANDS] u8;
    spectrum: [MOST_CHANNELS * LINES] float32;
    overlap: [MOST_CHANNELS][BANDS * OVERLAP] float32;
    overlap_subbands: [MOST_CHANNELS] s64;
    rows: [(HISTORY + SLOTS) * ROW] float32;
}

new_decoder :: () -> *Decoder {
    decoder := cast(*Decoder) alloc(size_of(Decoder));
    if !decoder return null;
    decoder.allocator = context.allocator;
    decoder.places = .{};
    forget_sound(decoder);
    return decoder;
}

decode_block :: (reader: *Reader) -> bool {
    wanted := reader.position + reader.delay;
    if reader.next.frame != wanted approach(reader, wanted);
    while true {
        first := reader.next.frame;
        if !decode_next(reader) return false;
        if reader.next.frame > wanted {
            reader.block.first_frame = first - reader.delay;
            reader.block.frame_count = reader.next.frame - first;
            return true;
        }
    }
    return false;
}

skip_next :: (reader: *Reader) -> bool {
    frame: Frame = ---;
    if !next_frame(*reader.next, reader.data, *frame) return false;
    decoder := reader.decoder;
    if frame.starts_over decoder.known = 0;
    enter_main_data(decoder, frame);
    keep_main_data(decoder, frame, reader.next.kept);
    return true;
}

forget_sound :: (decoder: *Decoder) {
    decoder.known = 0;
    memset(*decoder.overlap, 0, size_of(type_of(decoder.overlap)));
    decoder.overlap_subbands = .[0, 0];
    memset(*decoder.rows, 0, size_of(type_of(decoder.rows)));
}

#scope_file

decode_next :: (reader: *Reader) -> bool {
    frame: Frame = ---;
    if !next_frame(*reader.next, reader.data, *frame) return false;
    decoder := reader.decoder;
    if frame.starts_over forget_sound(decoder);
    if layer_of(frame.header) == 3 {
        enter_main_data(decoder, frame);
        if frame.frame_count decode_layer_3(reader, *frame);
        keep_main_data(decoder, frame, reader.next.kept);
    }
    else decode_subbands(reader, frame);
    return true;
}

enter_main_data :: (decoder: *Decoder, frame: Frame) {
    main := frame.main.bytes;
    memcpy(decoder.main.data + MOST_KEPT, main.data, main.count);
}

keep_main_data :: (decoder: *Decoder, frame: Frame, kept: s64) {
    count := frame.main.bytes.count;
    memcpy(decoder.main.data + MOST_KEPT - kept, decoder.main.data + MOST_KEPT + count - kept, kept);
    decoder.known = min(kept, min(frame.main.borrowed, decoder.known) + count);
}

decode_layer_3 :: (reader: *Reader, frame: *Frame) {
    decoder := reader.decoder;
    count := frame.main.bytes.count;
    memset(decoder.main.data + MOST_KEPT + count, 0, MOST_OVERREAD);
    bits := Bits.{decoder.main.data, (MOST_KEPT - frame.main.borrowed) * 8, (MOST_KEPT + count) * 8};
    memset(*decoder.band_places, 0, size_of(type_of(decoder.band_places)));
    channels := channels_of(frame.header);
    all_granules := read_granules(frame.bytes, frame.header);
    for 0..granules_of(frame.header) - 1 {
        granules := all_granules.data + it * channels;
        memset(decoder.spectrum.data, 0, size_of(type_of(decoder.spectrum)));
        filled_lines := 0;
        for channel: 0..channels - 1 {
            filled_lines = max(filled_lines, read_channel(decoder, *bits, frame.header, granules[channel], channel));
        }
        if channels == 2 {
            places := decoder.band_places[1].data;
            combine_channels(frame.header, granules[0], granules[1], places, decoder.spectrum.data);
        }
        for channel: 0..channels - 1 to_time(decoder, frame.header, granules[channel], channel, filled_lines);
        samples := reader.block.samples.data + it * LINES * reader.channels;
        synthesize(decoder.rows.data, decoder.spectrum.data, SLOTS, channels, samples, reader.channels);
    }
    if channels < reader.channels {
        decoder.overlap[1] = decoder.overlap[0];
        decoder.overlap_subbands[1] = decoder.overlap_subbands[0];
    }
}

read_channel :: (decoder: *Decoder, bits: *Bits, header: Header, granule: Granule, channel: s64) -> filled_lines: s64 {
    gains: [MOST_BANDS] float32 = ---;
    end := bits.position + granule.bits;
    read_gains(bits, header, granule, channel == 1, decoder.band_places[channel].data, gains.data);
    return read_spectrum(bits, granule, gains.data, end, decoder.spectrum.data + channel * LINES);
}

to_time :: (decoder: *Decoder, header: Header, granule: Granule, channel: s64, filled_lines: s64) {
    spectrum := decoder.spectrum.data + channel * LINES;
    long_subbands := 0;
    if granule.mixed long_subbands = ifx is_lowest_rate(header) then 4 else 2;
    if granule.short_bands reorder(granule, spectrum, long_subbands);
    filled_subbands := ifx granule.short_bands then BANDS else min(filled_lines / SLOTS + 2, BANDS);
    reduce_aliases(spectrum, (ifx granule.short_bands then long_subbands else filled_subbands) - 1);
    busy_subbands := max(filled_subbands, decoder.overlap_subbands[channel]);
    to_subbands(spectrum, decoder.overlap[channel].data, granule.block_type, long_subbands, busy_subbands);
    decoder.overlap_subbands[channel] = filled_subbands;
}

is_lowest_rate :: (header: Header) -> bool {
    LOWEST_RATE :: 8000;
    return sample_rate_of(header) == LOWEST_RATE;
}

decode_subbands :: (reader: *Reader, frame: Frame) {
    decoder := reader.decoder;
    bits := Bits.{frame.bytes.data, head_size_of(frame.header) * 8, frame.bytes.count * 8};
    subbands := read_subbands(*bits, frame.header);
    channels := channels_of(frame.header);
    group := ifx layer_of(frame.header) == 1 then 1 else 3;
    for 0..frame.frame_count / FRAMES_PER_BLOCK - 1 {
        memset(decoder.spectrum.data, 0, size_of(type_of(decoder.spectrum)));
        read_block(*bits, *subbands, group, it, decoder.spectrum.data);
        samples := reader.block.samples.data + it * FRAMES_PER_BLOCK * reader.channels;
        synthesize(decoder.rows.data, decoder.spectrum.data, SLOTS_PER_BLOCK, channels, samples, reader.channels);
    }
}

#import "Basic";
