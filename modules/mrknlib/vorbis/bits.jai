#scope_module

Bits :: struct {
    bytes: *u8;
    position: s64;
    end: s64;
}

OVERREAD :: 8;

peek :: inline (bits: Bits) -> u64 {
    return (cast(*u64) (bits.bytes + (bits.position >> 3))).* >> cast(u64) (bits.position & 7);
}

take :: (bits: *Bits, count: s64) -> s64 {
    if bits.position + count > bits.end {
        run_out(bits);
        return 0;
    }
    value := cast(s64) (peek(bits.*) & ((cast(u64) 1 << cast(u64) count) - 1));
    bits.position += count;
    return value;
}

run_out :: (bits: *Bits) {
    bits.position = bits.end + 1;
}

has_run_out :: (bits: Bits) -> bool {
    return bits.position > bits.end;
}

bits_to_hold :: (value: s64) -> s64 {
    count := 0;
    while value >> count count += 1;
    return count;
}
