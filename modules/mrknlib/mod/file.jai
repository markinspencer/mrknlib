#scope_module

Module :: struct {
    orders: [] u8;
    channel_count: s64;
    notes: [] u8;
    samples: [MOST_SAMPLES] Sample;
}

Sample :: struct {
    data: [] u8;
    loop_start, loop_size: s64;
    volume: u8;
    finetune: u8;
}

Note :: struct {
    sample: s64;
    period: s64;
    effect: Effect;
    parameter: u8;
}

Effect :: enum u8 {
    ARPEGGIO;
    SLIDE_UP;
    SLIDE_DOWN;
    SLIDE_TO_NOTE;
    VIBRATO;
    SLIDE_AND_VOLUME;
    VIBRATO_AND_VOLUME;
    TREMOLO;
    PANNING;
    SAMPLE_OFFSET;
    VOLUME_SLIDE;
    JUMP;
    VOLUME;
    BREAK;
    EXTENDED;
    SPEED;
}

ROWS :: 64;
MOST_SAMPLES :: 31;

load_module :: (bytes: [] u8) -> Module, error: string {
    module: Module;
    module.channel_count = channels_named(bytes);
    sample_count := MOST_SAMPLES;
    if !module.channel_count {
        if !looks_like_old_file(bytes) return .{}, "The data does not start like a MOD file.";
        module.channel_count = 4;
        sample_count = OLD_SAMPLES;
    }
    orders := HEADER + sample_count * SAMPLE_HEADER;
    order_count := bytes[orders];
    if !order_count || order_count > MOST_ORDERS return .{}, tprint("The MOD file plays % patterns. It can play 1 to %.", order_count, MOST_ORDERS);
    table := array_view(bytes, orders + 2, MOST_ORDERS);
    module.orders = array_view(table, 0, order_count);
    last_pattern: u8;
    for table last_pattern = max(last_pattern, it);
    if last_pattern >= MOST_ORDERS return .{}, tprint("The MOD file plays pattern %. The last one can be %.", last_pattern, MOST_ORDERS - 1);

    place := orders + 2 + MOST_ORDERS + ifx sample_count == OLD_SAMPLES then 0 else SIGNATURE;
    size := (cast(s64) last_pattern + 1) * ROWS * module.channel_count * NOTE_SIZE;
    if place + size > bytes.count return .{}, CUT_SHORT;
    module.notes = array_view(bytes, place, size);
    place += size;
    for 0..sample_count - 1 {
        sample := read_sample(bytes, HEADER + it * SAMPLE_HEADER);
        end := place + sample.data.count;
        if end > bytes.count return .{}, CUT_SHORT;
        sample.data = array_view(bytes, place, sample.data.count);
        module.samples[it] = sample;
        place = end;
    }
    return module, "";
}

notes_of_row :: (module: *Module, order: s64, row: s64) -> [] u8 {
    size := module.channel_count * NOTE_SIZE;
    return array_view(module.notes, (cast(s64) module.orders[order] * ROWS + row) * size, size);
}

note_at :: (notes: [] u8, channel: s64) -> Note {
    bytes := array_view(notes, channel * NOTE_SIZE, NOTE_SIZE);
    return .{
        sample = (bytes[0] & 0xf0) | (bytes[2] >> 4),
        period = big_u16(bytes, 0) & 0xfff,
        effect = xx (bytes[2] & 0xf),
        parameter = bytes[3]
    };
}

#scope_file

#import "Basic";
String :: #import "String";

HEADER :: 20;
SAMPLE_HEADER :: 30;
SIGNATURE :: 4;
SIGNATURE_PLACE :: 1080;
OLD_SAMPLES :: 15;
OLD_HEADER :: 600;
MOST_OLD_PATTERNS :: 64;
MOST_ORDERS :: 128;
NOTE_SIZE :: 4;
CUT_SHORT :: "The MOD file is cut short.";

Name :: struct {
    text: string;
    channels: s64;
}

NAMES :: Name.[
    .{"M.K.", 4}, .{"M!K!", 4}, .{"FLT4", 4}, .{"FLT8", 8}, .{"4CHN", 4}, .{"6CHN", 6}, .{"8CHN", 8},
    .{"10CH", 10}, .{"12CH", 12}, .{"14CH", 14}, .{"16CH", 16}, .{"18CH", 18}, .{"20CH", 20},
    .{"22CH", 22}, .{"24CH", 24}, .{"26CH", 26}, .{"28CH", 28}, .{"30CH", 30}, .{"32CH", 32}
];

channels_named :: (bytes: [] u8) -> s64 {
    if bytes.count < SIGNATURE_PLACE + SIGNATURE return 0;
    for NAMES if String.begins_with(string.{SIGNATURE, bytes.data + SIGNATURE_PLACE}, it.text) return it.channels;
    return 0;
}

looks_like_old_file :: (bytes: [] u8) -> bool {
    if bytes.count < OLD_HEADER return false;
    size := OLD_HEADER;
    for 0..OLD_SAMPLES - 1 {
        sample := read_sample(bytes, HEADER + it * SAMPLE_HEADER);
        if sample.volume > 64 return false;
        size += sample.data.count;
    }
    orders := HEADER + OLD_SAMPLES * SAMPLE_HEADER;
    for array_view(bytes, orders + 2, MOST_ORDERS) if it >= MOST_OLD_PATTERNS return false;
    return bytes[orders] > 0 && bytes[orders] <= MOST_ORDERS && size < bytes.count;
}

read_sample :: (bytes: [] u8, place: s64) -> Sample {
    size := big_u16(bytes, place + 22) * 2;
    start := min(big_u16(bytes, place + 26) * 2, size);
    return .{
        data = .{size, null},
        loop_start = start,
        loop_size = min(big_u16(bytes, place + 28) * 2, size - start),
        volume = bytes[place + 25],
        finetune = bytes[place + 24] & 0xf
    };
}

big_u16 :: (bytes: [] u8, place: s64) -> s64 {
    return cast(s64) bytes[place] * 256 + bytes[place + 1];
}
