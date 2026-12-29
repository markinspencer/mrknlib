#scope_module

take_samples :: (bits: *Bits, samples: [] s32, size: s64) -> bool {
    for * samples {
        value, ok := take_signed(bits, size);
        if !ok return false;
        it.* = cast(s32) value;
    }
    return true;
}

take_residuals :: (bits: *Bits, samples: [] s32, order: s64) -> bool {
    layout, ok := take(bits, 6);
    parameter_size := 4 + (layout >> 4);
    part_count := 1 << cast(u64) (layout & 15);
    part_frames := samples.count / part_count;
    if !ok || parameter_size > 5 || part_frames * part_count != samples.count || part_frames < order return false;

    first := order;
    for 1..part_count {
        part := array_view(samples, first, it * part_frames - first);
        first += part.count;
        parameter, found := take(bits, parameter_size);
        if !found return false;
        if parameter < (1 << parameter_size) - 1 {
            if !take_rice(bits, part, parameter) return false;
            continue;
        }
        size:, found = take(bits, 5);
        if !found || !take_samples(bits, part, size) return false;
    }
    return true;
}

#scope_file

take_rice :: (shared_bits: *Bits, samples: [] s32, parameter: s64) -> bool {
    bits := shared_bits.*;
    unused := cast(u64) (63 - parameter);
    for * samples {
        fill(*bits);
        zeros := leading_zeros(bits.cache);
        size := zeros + 1 + parameter;
        code: u64;
        if size <= bits.count {
            low := ((bits.cache << cast(u64) zeros) << 1) >> 1 >> unused;
            code = ((cast(u64) zeros) << cast(u64) parameter) | low;
            skip(*bits, size);
        } else {
            ok: bool;
            shared_bits.* = bits;
            code, ok = take_long_code(shared_bits, parameter);
            if !ok return false;
            bits = shared_bits.*;
        }
        half := cast,trunc(s32) (code >> 1);
        is_negative := cast(s32) (code & 1);
        it.* = half ^ -is_negative;
    }
    shared_bits.* = bits;
    return true;
}

take_long_code :: (bits: *Bits, parameter: s64) -> code: u64, ok: bool {
    zeros, found := take_zeros(bits);
    if !found return 0, false;
    low, ok := take(bits, parameter);
    return ((cast(u64) zeros) << cast(u64) parameter) | cast(u64) low, ok;
}

#import "Basic";
