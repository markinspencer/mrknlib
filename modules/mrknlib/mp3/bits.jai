#scope_module

Bits :: struct {
    bytes: *u8;
    position: s64;
    end: s64;
}

take :: (bits: *Bits, count: s64) -> s64 {
    first := bits.position;
    bits.position += count;
    if bits.position > bits.end return 0;
    value: u64 = 0;
    for first >> 3..((bits.position + 7) >> 3) - 1 value = (value << 8) | bits.bytes[it];
    return cast(s64) (value >> cast(u64) (-bits.position & 7)) & ((1 << count) - 1);
}

peek :: inline (bytes: *u8, position: s64) -> u64 {
    return byte_swap((cast(*u64) (bytes + (position >> 3))).*) << cast(u64) (position & 7);
}

#scope_file

#import "Bit_Operations";
