#scope_module

PEP_MODELS :: 3;

Pep_Model :: struct {
    kind: Pep_Neighbors;
    escape: s64;
    symbols: s64;
    slots: [] u32;
    sums: [] u32;
    frequencies: [] u16;
    used: u32;
    highest_frequency: u16 = PEP_FIRST_HIGHEST;
    memory: [] u8;
}

make_pep_model :: (kind: s64, colors: s64, pixels: s64) -> Pep_Model, ok: bool {
    model := Pep_Model.{kind = cast(Pep_Neighbors) kind, escape = colors, symbols = colors + 1};
    slots: s64 = PEP_HASHED_SLOTS;
    if model.kind == {
        case .ABOVE_AND_LEFT; slots = model.symbols * model.symbols;
        case .LEFT;           slots = model.symbols;
    }
    groups := min(slots, pixels) + 1;
    slot_bytes, sum_bytes := slots * size_of(u32), groups * size_of(u32);
    model.memory = allocate_bytes(slot_bytes + sum_bytes + groups * model.symbols * size_of(u16));
    if !model.memory return .{}, false;
    memset(model.memory.data, 0, model.memory.count);
    model.slots = .{slots, xx model.memory.data};
    model.sums = .{groups, xx (model.memory.data + slot_bytes)};
    model.frequencies = .{groups * model.symbols, xx (model.memory.data + slot_bytes + sum_bytes)};
    for 0..colors-1 model.frequencies[it] = 1;
    model.sums[0] = xx colors;
    return model, true;
}

pep_group :: (using model: *Pep_Model, indices: *u8, x: s64, y: s64, width: s64) -> s64 {
    slot := pep_slot(model, indices + y * width + x, x, y, width);
    if !slots[slot] {
        used += 1;
        slots[slot] = used;
    }
    return slots[slot];
}

encode_pep_pixels :: (indices: [] u8, width: s64, colors: s64, kind: s64, output: [] u8) -> size: s64, ok: bool {
    model, has_memory := make_pep_model(kind, colors, indices.count);
    if !has_memory return 0, false;
    defer free(model.memory.data);

    encoder := Pep_Encoder.{bytes = output};
    for symbol: indices {
        group := pep_group(*model, indices.data, it_index % width, it_index / width, width);
        is_known := pep_frequencies(model, group)[symbol] != 0;
        if is_known {
            if !encode_pep_symbol(*encoder, model, group, symbol) return 0, false;
            count_pep_symbol(*model, group, symbol);
            continue;
        }
        if model.sums[group] {
            if !encode_pep_symbol(*encoder, model, group, model.escape) return 0, false;
            count_pep_escape(*model, group);
        }
        if !encode_pep_symbol(*encoder, model, 0, symbol) return 0, false;
        count_pep_symbol(*model, 0, symbol);
        introduce_pep_symbol(*model, group, symbol);
    }
    for 1..4 if !shift_out(*encoder) return 0, false;
    return encoder.at, true;
}

decode_pep_pixels :: (bytes: [] u8, width: s64, colors: s64, kind: s64, indices: [] u8) -> error: string {
    model, has_memory := make_pep_model(kind, colors, indices.count);
    if !has_memory return OUT_OF_MEMORY;
    defer free(model.memory.data);

    decoder := Pep_Decoder.{reader = .{bytes = bytes}};
    for 1..4 shift_in(*decoder);
    decoder.range = PEP_WHOLE_RANGE;
    for * indices {
        group := pep_group(*model, indices.data, it_index % width, it_index / width, width);
        symbol := model.escape;
        if model.sums[group] {
            symbol = decode_pep_symbol(*decoder, model, group);
            if symbol == model.escape count_pep_escape(*model, group);
            else if symbol != PEP_NO_SYMBOL count_pep_symbol(*model, group, symbol);
        }
        if symbol == model.escape {
            symbol = decode_pep_symbol(*decoder, model, 0);
            is_new := symbol != PEP_NO_SYMBOL && !pep_frequencies(model, group)[symbol];
            if !is_new symbol = PEP_NO_SYMBOL;
            else {
                count_pep_symbol(*model, 0, symbol);
                introduce_pep_symbol(*model, group, symbol);
            }
        }
        if decoder.reader.is_cut_short return cut_short("PEP");
        if symbol == PEP_NO_SYMBOL return "The PEP data is damaged.";
        it.* = cast(u8) symbol;
    }
    return "";
}

#scope_file

#import "Basic";
#import "Math";

PEP_HASHED_SLOTS :: 1 << 16;
PEP_FIRST_HIGHEST :: 128;
PEP_MOST_COLORS :: 256;
PEP_NO_SYMBOL :: -1;
PEP_WHOLE_RANGE : u32 : 0xffff_ffff;
PEP_LEAST_RANGE : u32 : 1 << 14;
PEP_SAME_HIGHEST_BYTE : u32 : (1 << 24) - 1;

Pep_Neighbors :: enum {
    HASHED;
    ABOVE_AND_LEFT;
    LEFT;
}

Pep_Encoder :: struct {
    bytes: [] u8;
    at: s64;
    low: u32;
    range: u32 = PEP_WHOLE_RANGE;
}

Pep_Decoder :: struct {
    reader: Byte_Reader;
    low: u32;
    range: u32;
    code: u32;
}

pep_frequencies :: (model: Pep_Model, group: s64) -> [] u16 {
    return .{model.symbols, model.frequencies.data + group * model.symbols};
}

pep_slot :: (model: *Pep_Model, pixel: *u8, x: s64, y: s64, width: s64) -> s64 {
    neighbor :: (left: s64, up: s64) -> u32 #expand {
        if x < left || x - left >= width || y < up return cast(u32) model.escape;
        return pixel[-(up * width + left)];
    }
    if model.kind == {
        case .LEFT;           return neighbor(1, 0);
        case .ABOVE_AND_LEFT; return neighbor(0, 1) * model.symbols + neighbor(1, 0);
    }
    hash := neighbor(0, 1) * 1540483477 + neighbor(1, 0) * 3332679571 + neighbor(1, 1) * 3432918353
        + neighbor(-1, 1) * 2246822507 + neighbor(0, 2) * 2146121005 + neighbor(2, 0) * 2890668881
        + neighbor(1, 2) * 830770091 + neighbor(-1, 2) * 1935289751 + neighbor(2, 1) * 2943497623;
    hash ^= hash >> 15;
    return hash & (PEP_HASHED_SLOTS - 1);
}

count_pep_symbol :: (using model: *Pep_Model, group: s64, symbol: s64) {
    counted := pep_frequencies(model.*, group);
    counted[symbol] += 2;
    sums[group] += 2;
    if counted[symbol] < highest_frequency && sums[group] < PEP_LEAST_RANGE return;

    highest_frequency = cast,trunc(u16) (highest_frequency + (PEP_MOST_COLORS - escape) / 2);
    sum: u32;
    for * counted {
        it.* = (it.* + 1) / 2;
        sum += it.*;
    }
    sums[group] = sum;
}

count_pep_escape :: (using model: *Pep_Model, group: s64) {
    pep_frequencies(model.*, group)[escape] += 1;
    sums[group] += 1;
}

introduce_pep_symbol :: (using model: *Pep_Model, group: s64, symbol: s64) {
    counted := pep_frequencies(model.*, group);
    if !sums[group] {
        counted[escape] = 1;
        sums[group] = 1;
    }
    counted[symbol] = 1;
    sums[group] += 1;
}

encode_pep_symbol :: (encoder: *Pep_Encoder, model: Pep_Model, group: s64, symbol: s64) -> ok: bool {
    counted := pep_frequencies(model, group);
    below: u32;
    for 0..symbol-1 below += counted[it];
    encoder.range /= model.sums[group];
    if !encoder.range return false;
    encoder.low += below * encoder.range;
    encoder.range *= counted[symbol];
    while needs_shift(encoder.low, *encoder.range) if !shift_out(encoder) return false;
    return true;
}

shift_out :: (using encoder: *Pep_Encoder) -> ok: bool {
    if at >= bytes.count return false;
    bytes[at] = cast(u8) (low >> 24);
    at += 1;
    low <<= 8;
    range <<= 8;
    return true;
}

decode_pep_symbol :: (using decoder: *Pep_Decoder, model: Pep_Model, group: s64) -> symbol: s64 {
    range /= model.sums[group];
    if !range return PEP_NO_SYMBOL;
    wanted := (code - low) / range;
    below: u32;
    for pep_frequencies(model, group) {
        if wanted - below >= it {
            below += it;
            continue;
        }
        low += below * range;
        range *= it;
        while needs_shift(low, *range) shift_in(decoder);
        return it_index;
    }
    return PEP_NO_SYMBOL;
}

shift_in :: (using decoder: *Pep_Decoder) {
    code = (code << 8) | read_byte(*reader);
    low <<= 8;
    range <<= 8;
}

needs_shift :: (low: u32, range: *u32) -> bool {
    is_settled := (low ^ (low + range.*)) >= PEP_SAME_HIGHEST_BYTE;
    if !is_settled return true;
    if range.* >= PEP_LEAST_RANGE return false;
    range.* = PEP_LEAST_RANGE - (low & (PEP_LEAST_RANGE - 1));
    return true;
}
