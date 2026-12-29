#scope_module

Module :: struct {
    orders: [] u8;
    restart_order: s64;
    channel_count: s64;
    ticks_per_row: s64;
    beats: s64;
    has_linear_periods: bool;

    patterns: [] Pattern;
    instruments: [] Instrument;
    empty_row: [] Slot;
}

Pattern :: struct {
    row_count: s64;
    slots: [] Slot;
}

Slot :: struct {
    note: u8;
    instrument: u8;
    volume: u8;
    effect: Effect;
    parameter: u8;
}

Effect :: enum u8 {
    ARPEGGIO         :: 0x0;
    SLIDE_UP         :: 0x1;
    SLIDE_DOWN       :: 0x2;
    SLIDE_TO_NOTE    :: 0x3;
    VIBRATO          :: 0x4;
    SLIDE_AND_VOLUME :: 0x5;
    VIBRATO_VOLUME   :: 0x6;
    TREMOLO          :: 0x7;
    PANNING          :: 0x8;
    SAMPLE_OFFSET    :: 0x9;
    VOLUME_SLIDE     :: 0xa;
    JUMP             :: 0xb;
    VOLUME           :: 0xc;
    BREAK            :: 0xd;
    EXTENDED         :: 0xe;
    SPEED            :: 0xf;
    SONG_VOLUME      :: 16;
    SONG_VOLUME_SLIDE :: 17;
    KEY_OFF          :: 20;
    ENVELOPE_PLACE   :: 21;
    PANNING_SLIDE    :: 25;
    RETRIGGER        :: 27;
    TREMOR           :: 29;
    EXTRA_FINE_SLIDE :: 33;
}

Instrument :: struct {
    samples: [] Sample;
    sample_of_note: [NOTES] u8;
    volume_envelope: Envelope;
    panning_envelope: Envelope;
    vibrato: Waveform;
    vibrato_sweep: u8;
    vibrato_depth: u8;
    vibrato_rate: u8;
    fade: u16;
}

Envelope :: struct {
    points: [MOST_POINTS] Point;
    count: s64;
    sustain, loop_start, loop_end: u8;
    is_on, has_sustain, has_loop: bool;
}

Point :: struct {
    tick: u16;
    value: u16;
}

Sample :: struct {
    left, right: [] float32;
    loop: Loop;
    loop_start, loop_end: s64;
    has_16_bits: bool;
    volume: float32;
    panning: float32;
    tuning: float32;
    relative_note: s64;
}

Loop :: enum u8 {
    NONE;
    FORWARD;
    PING_PONG;
}

Waveform :: enum u8 {
    SINE;
    RAMP_DOWN;
    SQUARE;
    RANDOM;
    RAMP_UP;
}

NOTES :: 96;
MOST_ROWS :: 256;

load_module :: (bytes: [] u8) -> Module, error: string {
    file := File.{bytes = bytes};
    module: Module;
    place, error := read_header(*file, *module);
    if !error place, error = read_patterns(*file, *module, place);
    if !error error = read_instruments(*file, *module, place);
    if file.is_cut error = "The XM file is cut short.";
    return module, error;
}

free_module :: (module: *Module) {
    for module.patterns array_free(it.slots);
    for module.instruments {
        for sample: it.samples free_sample(sample);
        array_free(it.samples);
    }
    array_free(module.patterns);
    array_free(module.instruments);
    array_free(module.empty_row);
    array_free(module.orders);
    module.* = .{};
}

#scope_file

#import "Basic";

SIGNATURE :: "Extended Module: ";
VERSION :: 0x104;
HEADER :: 60;
ORDER_TABLE :: 20;
MOST_ORDERS :: 256;
MOST_CHANNELS :: 128;
MOST_PATTERNS :: 256;
MOST_POINTS :: 12;
LEAST_PATTERN_HEADER :: 9;
LEAST_INSTRUMENT_HEADER :: 29;
LEAST_SAMPLE_HEADER :: 18;

File :: struct {
    bytes: [] u8;
    is_cut: bool;
}

read_header :: (file: *File, module: *Module) -> place: s64, error: string {
    if file.bytes.count < HEADER || string.{SIGNATURE.count, file.bytes.data} != SIGNATURE return 0, "The data does not start like an XM file.";
    version := u16_at(file, 58);
    if version != VERSION return 0, tprint("The XM file has the version %.%. Only 1.04 can be read.", version >> 8, formatInt(version & 0xff, base = 16, minimum_digits = 2));

    order_count := u16_at(file, HEADER + 4);
    if !order_count || order_count > MOST_ORDERS return 0, tprint("The XM file plays % patterns. It can play 1 to %.", order_count, MOST_ORDERS);
    module.channel_count = u16_at(file, HEADER + 8);
    if !module.channel_count || module.channel_count > MOST_CHANNELS return 0, tprint("The XM file has % channels. It can have 1 to %.", module.channel_count, MOST_CHANNELS);
    module.ticks_per_row = u16_at(file, HEADER + 16);
    module.beats = u16_at(file, HEADER + 18);
    if !module.beats return 0, "The XM file has a speed of 0 beats.";
    module.has_linear_periods = (u16_at(file, HEADER + 14) & 1) != 0;

    pattern_count := u16_at(file, HEADER + 10);
    module.patterns = NewArray(min(pattern_count, MOST_PATTERNS), Pattern);
    module.instruments = NewArray(u16_at(file, HEADER + 12), Instrument);
    module.empty_row = NewArray(module.channel_count, Slot);
    if order_count > 1 && u8_at(file, HEADER + ORDER_TABLE + order_count - 1) >= pattern_count order_count -= 1;
    module.orders = NewArray(order_count, u8);
    for * module.orders {
        it.* = u8_at(file, HEADER + ORDER_TABLE + it_index);
        if it.* >= pattern_count return 0, tprint("The XM file plays pattern %, but it has only %.", it.*, pattern_count);
    }
    restart := u16_at(file, HEADER + 6);
    module.restart_order = ifx restart < order_count then restart else 0;
    return HEADER + u32_at(file, HEADER), "";
}

read_patterns :: (file: *File, module: *Module, first: s64) -> place: s64, error: string {
    place := first;
    for 0..u16_at(file, HEADER + 10) - 1 {
        header := u32_at(file, place);
        rows := u16_at(file, place + 5);
        size := u16_at(file, place + 7);
        if file.is_cut return 0, "";
        if header < LEAST_PATTERN_HEADER || !rows || rows > MOST_ROWS return 0, tprint("Pattern % of the XM file is damaged.", it);
        place += header;
        if it < module.patterns.count {
            pattern := *module.patterns[it];
            pattern.row_count = rows;
            if size {
                pattern.slots = NewArray(rows * module.channel_count, Slot);
                unpack_slots(file, pattern.slots, place, place + size);
            }
        }
        place += size;
    }
    return place, "";
}

unpack_slots :: (file: *File, slots: [] Slot, first: s64, end: s64) {
    IS_PACKED :: 0x80;
    place := first;
    for * slots {
        if place >= end return;
        fields: u8 = 0b1_1111;
        if u8_at(file, place) & IS_PACKED {
            fields = u8_at(file, place);
            place += 1;
        }
        target := cast(*u8) it;
        for field: 0..size_of(Slot) - 1 if fields & (1 << field) {
            target[field] = u8_at(file, place);
            place += 1;
        }
    }
}

read_instruments :: (file: *File, module: *Module, first: s64) -> error: string {
    place := first;
    for * module.instruments {
        header := u32_at(file, place);
        sample_count := u16_at(file, place + 27);
        if file.is_cut return "";
        if header < LEAST_INSTRUMENT_HEADER return tprint("Instrument % of the XM file is damaged.", it_index + 1);
        if !sample_count {
            place += header;
            continue;
        }
        read_instrument(file, it, place);
        sample_header := u32_at(file, place + 29);
        place += header;
        if sample_header < LEAST_SAMPLE_HEADER || place + sample_header * sample_count > file.bytes.count {
            return tprint("The samples of instrument % in the XM file are damaged or cut short.", it_index + 1);
        }
        it.samples = NewArray(sample_count, Sample);
        data := place + sample_header * sample_count;
        for * sample: it.samples data = read_sample(file, sample, place + sample_header * it_index, data);
        place = data;
    }
    return "";
}

read_instrument :: (file: *File, instrument: *Instrument, place: s64) {
    for * instrument.sample_of_note it.* = u8_at(file, place + 33 + it_index);
    read_envelope(file, *instrument.volume_envelope, place + 129, place + 225, place + 227, place + 233);
    read_envelope(file, *instrument.panning_envelope, place + 177, place + 226, place + 230, place + 234);
    instrument.vibrato = xx u8_at(file, place + 235);
    if instrument.vibrato == {
        case .RAMP_DOWN; instrument.vibrato = .SQUARE;
        case .SQUARE;    instrument.vibrato = .RAMP_DOWN;
    }
    instrument.vibrato_sweep = u8_at(file, place + 236);
    instrument.vibrato_depth = u8_at(file, place + 237);
    instrument.vibrato_rate = u8_at(file, place + 238);
    instrument.fade = u16_at(file, place + 239);
}

read_envelope :: (file: *File, envelope: *Envelope, points: s64, count: s64, marks: s64, flags: s64) {
    envelope.count = min(u8_at(file, count), MOST_POINTS);
    for 0..envelope.count - 1 envelope.points[it] = .{u16_at(file, points + it * 4), u16_at(file, points + it * 4 + 2)};
    envelope.sustain = min(u8_at(file, marks), MOST_POINTS - 1);
    envelope.loop_start = min(u8_at(file, marks + 1), MOST_POINTS - 1);
    envelope.loop_end = min(u8_at(file, marks + 2), MOST_POINTS - 1);
    envelope.is_on = (u8_at(file, flags) & 1) != 0;
    envelope.has_sustain = (u8_at(file, flags) & 2) != 0;
    envelope.has_loop = (u8_at(file, flags) & 4) != 0;
}

read_sample :: (file: *File, sample: *Sample, header: s64, data: s64) -> end: s64 {
    LOOP :: 0x3;
    HAS_16_BITS :: 0x10;
    IS_STEREO :: 0x20;
    size := cast(s64) u32_at(file, header);
    flags := u8_at(file, header + 14);
    sample.volume = min(u8_at(file, header + 12), 64) / 64.0;
    sample.tuning = cast(float32) cast,no_check(s8) u8_at(file, header + 13) / 128;
    sample.panning = u8_at(file, header + 15) / 255.0;
    sample.relative_note = cast,no_check(s8) u8_at(file, header + 16);
    sample.has_16_bits = (flags & HAS_16_BITS) != 0;

    end := data + size;
    if end > file.bytes.count {
        file.is_cut = true;
        return end;
    }
    channels := ifx flags & IS_STEREO then 2 else 1;
    frame_size := channels * ifx sample.has_16_bits then 2 else 1;
    frames := size / frame_size;
    bytes := array_view(file.bytes, data, size);
    sample.left = unpack_samples(array_view(bytes, 0, size / channels), frames, sample.has_16_bits);
    sample.right = sample.left;
    if channels == 2 sample.right = unpack_samples(array_view(bytes, frames * frame_size / 2, frames * frame_size / 2), frames, sample.has_16_bits);

    sample.loop_start = u32_at(file, header + 4) / frame_size;
    sample.loop_end = min(sample.loop_start + u32_at(file, header + 8) / frame_size, frames);
    if sample.loop_start < frames {
        if flags & LOOP == {
            case 0;
            case 1; sample.loop = .FORWARD;
            case;   sample.loop = .PING_PONG;
        }
    }
    return end;
}

unpack_samples :: (bytes: [] u8, frames: s64, has_16_bits: bool) -> [] float32 {
    samples := NewArray(frames, float32, initialize = false);
    if has_16_bits {
        deltas := [] s16.{frames, xx bytes.data};
        value: s16;
        for * samples {
            value += deltas[it_index];
            it.* = value / 32768.0;
        }
    } else {
        deltas := [] s8.{frames, xx bytes.data};
        value: s8;
        for * samples {
            value += deltas[it_index];
            it.* = value / 128.0;
        }
    }
    return samples;
}

free_sample :: (sample: Sample) {
    if sample.right.data != sample.left.data array_free(sample.right);
    array_free(sample.left);
}

u8_at :: (file: *File, place: s64) -> u8 {
    if place < file.bytes.count return file.bytes[place];
    file.is_cut = true;
    return 0;
}

u16_at :: (file: *File, place: s64) -> u16 {
    return u8_at(file, place) | ((cast(u16) u8_at(file, place + 1)) << 8);
}

u32_at :: (file: *File, place: s64) -> u32 {
    return u16_at(file, place) | ((cast(u32) u16_at(file, place + 2)) << 16);
}
