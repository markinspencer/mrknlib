#import "Basic";
#import "String";
mod :: #import "mrknlib/mod";
xm :: #import "mrknlib/xm";

RATE_OF_C4 :: 8363;
AMIGA_PERIODS :: s64.[
    856, 808, 762, 720, 678, 640, 604, 570, 538, 508, 480, 453,
    428, 404, 381, 360, 339, 320, 302, 285, 269, 254, 240, 226,
    214, 202, 190, 180, 170, 160, 151, 143, 135, 127, 120, 113
];

Song :: struct {
    channels: s64 = 1;
    speed: s64 = 6;
    beats: s64 = 125;
    orders: [] u8 = .[0];
    restart: s64;
    uses_amiga_periods: bool;
    patterns: [] string;
    instruments: [] Instrument;
}

Instrument :: struct {
    samples: [] Sample;
    volume, panning: Envelope;
    fade: s64;
    vibrato: [4] u8;
}

Sample :: struct {
    data: [] s8;
    loop: enum { NONE; FORWARD; PING_PONG; };
    loop_start, loop_end: s64;
    volume: s64 = 64;
    panning: s64 = 128;
    relative_note: s64;
    finetune: s64;
    has_16_bits: bool;
    is_stereo: bool;
}

Envelope :: struct {
    points: [] [2] s64;
    sustain, loop_start, loop_end: s64 = -1;
}

Cell :: struct {
    note: s64;
    period: s64;
    instrument: s64;
    volume: s64;
    effect: s64;
    parameter: s64;
}

KEY_OFF :: 97;
XM_HEADER_SIZE :: 276;
XM_PATTERN_HEADER_SIZE :: 9;
XM_INSTRUMENT_HEADER_SIZE :: 263;
XM_SAMPLE_HEADER_SIZE :: 40;

xm_file :: (song: Song) -> [] u8 {
    file: String_Builder;
    append(*file, "Extended Module: ");
    append_text(*file, "test", 20);
    put(*file, 0x1a, 1);
    append_text(*file, "mrknlib", 20);
    put(*file, 0x104, 2);
    put(*file, XM_HEADER_SIZE, 4);
    linear := ifx song.uses_amiga_periods then 0 else 1;
    for s64.[song.orders.count, song.restart, song.channels, song.patterns.count, song.instruments.count, linear, song.speed, song.beats] {
        put(*file, it, 2);
    }
    for 0..255 put(*file, ifx it < song.orders.count then song.orders[it] else 0, 1);
    for song.patterns put_xm_pattern(*file, song, it);
    for * song.instruments put_xm_instrument(*file, it);
    return xx builder_to_string(*file,, temp);
}

mod_file :: (song: Song, signature: string) -> [] u8 {
    ROWS :: 64;
    MOST_ORDERS :: 128;
    file: String_Builder;
    append_text(*file, "test", 20);
    sample_count := ifx signature then 31 else 15;
    for 0..sample_count - 1 {
        append_text(*file, "sample", 22);
        sample: Sample;
        sample.volume = 0;
        if it < song.instruments.count sample = song.instruments[it].samples[0];
        put_big(*file, sample.data.count / 2);
        put(*file, sample.finetune & 0xf, 1);
        put(*file, sample.volume, 1);
        put_big(*file, sample.loop_start / 2);
        put_big(*file, max((sample.loop_end - sample.loop_start) / 2, 1));
    }
    put(*file, song.orders.count, 1);
    put(*file, 127, 1);
    for 0..MOST_ORDERS - 1 put(*file, ifx it < song.orders.count then song.orders[it] else 0, 1);
    append(*file, signature);
    for text: song.patterns {
        cells := cells_of(song, text);
        for 0..ROWS * song.channels - 1 {
            cell: Cell;
            if it < cells.count cell = cells[it];
            put(*file, (cell.instrument & 0xf0) | (cell.period >> 8), 1);
            put(*file, cell.period & 0xff, 1);
            put(*file, ((cell.instrument & 0xf) << 4) | cell.effect, 1);
            put(*file, cell.parameter, 1);
        }
    }
    for song.instruments for it.samples[0].data put(*file, it, 1);
    return xx builder_to_string(*file,, temp);
}

hear :: (reader: *$Reader, frames: s64) -> [] Reader.Sample {
    samples := NewArray(frames * 2, Reader.Sample,, temp);
    done := 0;
    while done < frames {
        given := read(reader, array_view(samples, done * 2, (frames - done) * 2));
        done += given;
        if done < frames repeat(reader);
    }
    return samples;
}

read :: xm.read;
read :: mod.read;
repeat :: xm.repeat;
repeat :: mod.repeat;
restart :: xm.restart;
restart :: mod.restart;
close :: xm.close;
close :: mod.close;

sine_wave :: (frames: s64, periods: s64, height := 120.0) -> [] s8 {
    samples := NewArray(frames, s8,, temp);
    for * samples it.* = cast(s8) (sin(TAU * periods * it_index / frames) * height);
    return samples;
}

cells_of :: (song: Song, text: string) -> [] Cell {
    cells: [..] Cell;
    cells.allocator = temp;
    for line: split(trim(text), "\n",, temp) {
        row := split(trim(line), "|",, temp);
        assert(row.count <= song.channels, "A row of the song has % channels: %", row.count, line);
        for 0..song.channels - 1 array_add(*cells, ifx it < row.count then parse_cell(trim(row[it])) else .{});
    }
    return cells;
}

#scope_file

#import "Math";

put :: (file: *String_Builder, value: s64, size: s64) {
    for 0..size - 1 append(file, cast,trunc(u8) (value >> (it * 8)));
}

put_big :: (file: *String_Builder, value: s64) {
    put(file, value >> 8, 1);
    put(file, value & 0xff, 1);
}

append_text :: (file: *String_Builder, text: string, size: s64) {
    append(file, text);
    for text.count..size - 1 put(file, 0, 1);
}

put_xm_pattern :: (file: *String_Builder, song: Song, text: string) {
    IS_PACKED :: 0x80;
    cells := cells_of(song, text);
    packed: String_Builder;
    for cells {
        fields := s64.[it.note, it.instrument, it.volume, it.effect, it.parameter];
        flags := IS_PACKED;
        for field: fields if field flags |= 1 << it_index;
        put(*packed, flags, 1);
        for field: fields if field put(*packed, field, 1);
    }
    bytes := builder_to_string(*packed,, temp);
    put(file, XM_PATTERN_HEADER_SIZE, 4);
    put(file, 0, 1);
    put(file, cells.count / song.channels, 2);
    put(file, bytes.count, 2);
    append(file, bytes);
}

put_xm_instrument :: (file: *String_Builder, instrument: *Instrument) {
    NOTES :: 96;
    MIDDLE :: 48;
    put(file, XM_INSTRUMENT_HEADER_SIZE, 4);
    append_text(file, "instrument", 22);
    put(file, 0, 1);
    put(file, instrument.samples.count, 2);
    put(file, XM_SAMPLE_HEADER_SIZE, 4);
    for 0..NOTES - 1 put(file, ifx it >= MIDDLE && instrument.samples.count > 1 then 1 else 0, 1);
    envelopes := Envelope.[instrument.volume, instrument.panning];
    for envelope: envelopes for 0..11 {
        point: [2] s64;
        if it < envelope.points.count point = envelope.points[it];
        put(file, point[0], 2);
        put(file, point[1], 2);
    }
    for envelopes put(file, it.points.count, 1);
    for envelope: envelopes for s64.[envelope.sustain, envelope.loop_start, envelope.loop_end] put(file, max(it, 0), 1);
    for envelopes {
        flags := ifx it.points then 1 else 0;
        if it.sustain >= 0 flags |= 2;
        if it.loop_end >= 0 flags |= 4;
        put(file, flags, 1);
    }
    for instrument.vibrato put(file, it, 1);
    put(file, instrument.fade, 2);
    append_text(file, "", 22);
    for * instrument.samples put_xm_sample_header(file, it);
    for instrument.samples put_deltas(file, it);
}

put_xm_sample_header :: (file: *String_Builder, sample: *Sample) {
    width := ifx sample.has_16_bits then 2 else 1;
    frame_size := width * ifx sample.is_stereo then 2 else 1;
    flags := cast(s64) sample.loop;
    if sample.has_16_bits flags |= 0x10;
    if sample.is_stereo   flags |= 0x20;
    put(file, sample.data.count * width, 4);
    put(file, sample.loop_start * frame_size, 4);
    put(file, (sample.loop_end - sample.loop_start) * frame_size, 4);
    put(file, sample.volume, 1);
    put(file, sample.finetune, 1);
    put(file, flags, 1);
    put(file, sample.panning, 1);
    put(file, sample.relative_note, 1);
    append_text(file, "", 23);
}

put_deltas :: (file: *String_Builder, sample: Sample) {
    before := 0;
    for sample.data {
        if sample.is_stereo && it_index == sample.data.count / 2 before = 0;
        value := cast(s64) it * ifx sample.has_16_bits then 256 else 1;
        put(file, value - before, ifx sample.has_16_bits then 2 else 1);
        before = value;
    }
}

parse_cell :: (text: string) -> Cell {
    NAMES :: string.["C-", "C#", "D-", "D#", "E-", "F-", "F#", "G-", "G#", "A-", "A#", "B-"];
    cell: Cell;
    fields := split(text, " ",, temp);
    assert(fields.count == 4, "A cell needs a note, an instrument, a volume and an effect: %", text);
    if fields[0] == "off" cell.note = KEY_OFF;
    else if is_digit(fields[0][0]) cell.period = string_to_int(fields[0]);
    else if fields[0] != "..." {
        for NAMES if begins_with(fields[0], it) cell.note = it_index + 1 + 12 * digit(fields[0][2]);
        assert(cell.note > 0, "This is no note: %", fields[0]);
        place := cell.note - 13;
        if place >= 0 && place < AMIGA_PERIODS.count cell.period = AMIGA_PERIODS[place];
    }
    cell.instrument = hex(fields[1]);
    cell.volume = hex(fields[2]);
    cell.effect = digit(fields[3][0]);
    cell.parameter = hex(slice(fields[3], 1, 2));
    return cell;
}

hex :: (text: string) -> s64 {
    value := 0;
    for 0..text.count - 1 value = value * 16 + digit(text[it]);
    return value;
}

digit :: (letter: u8) -> s64 {
    if letter == #char "." return 0;
    if is_digit(letter) return letter - #char "0";
    capital := to_upper(letter);
    assert(capital >= #char "A" && capital <= #char "Z", "This is no digit: %", letter);
    return capital - #char "A" + 10;
}
