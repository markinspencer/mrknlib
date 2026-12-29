#scope_module

Bits :: struct {
    cache: u64;
    count: s64;
    next: *u8;
    end: *u8;
}

bits_of :: (bytes: [] u8) -> Bits {
    return .{next = bytes.data, end = bytes.data + bytes.count};
}

fill :: inline (bits: *Bits) {
    if bits.end - bits.next >= 8 {
        bits.cache |= byte_swap((cast(*u64) bits.next).*) >> cast(u64) bits.count;
        bits.next += (63 - bits.count) >> 3;
        bits.count |= 56;
        return;
    }
    while bits.count <= 56 && bits.next < bits.end {
        bits.cache |= (cast(u64) bits.next.*) << cast(u64) (56 - bits.count);
        bits.next += 1;
        bits.count += 8;
    }
}

skip :: inline (bits: *Bits, count: s64) {
    bits.cache <<= cast(u64) count;
    bits.count -= count;
}

take :: (bits: *Bits, size: s64) -> value: s64, ok: bool {
    if !size return 0, true;
    fill(bits);
    if bits.count < size return 0, false;
    value := cast(s64) (bits.cache >> cast(u64) (64 - size));
    skip(bits, size);
    return value, true;
}

take_signed :: (bits: *Bits, size: s64) -> value: s64, ok: bool {
    value, ok := take(bits, size);
    unused := cast(u64) (64 - size);
    return (value << unused) >> unused, ok;
}

take_zeros :: (bits: *Bits) -> count: s64, ok: bool {
    count := 0;
    while true {
        fill(bits);
        if !bits.count return 0, false;
        zeros := leading_zeros(bits.cache);
        if zeros < bits.count {
            skip(bits, zeros + 1);
            return count + zeros, true;
        }
        count += bits.count;
        skip(bits, bits.count);
    }
    return 0, false;
}

bytes_taken :: (bits: Bits, start: *u8) -> s64 {
    return bits.next - start - bits.count / 8;
}

leading_zeros :: inline (value: u64) -> s64 {
    if !value return 64;
    highest_bit: u64;
    #asm { bsr.q highest_bit, value; }
    return 63 - cast(s64) highest_bit;
}

#scope_file

#import "Bit_Operations";
