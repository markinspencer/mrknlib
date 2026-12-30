little16 :: (bytes: [] u8, at: s64) -> s64 {
    return cast(s64) bytes[at] | ((cast(s64) bytes[at + 1]) << 8);
}

little32 :: (bytes: [] u8, at: s64) -> s64 {
    return little16(bytes, at) | (little16(bytes, at + 2) << 16);
}

big16 :: (bytes: [] u8, at: s64) -> s64 {
    return ((cast(s64) bytes[at]) << 8) | bytes[at + 1];
}

big32 :: (bytes: [] u8, at: s64) -> s64 {
    return (big16(bytes, at) << 16) | big16(bytes, at + 2);
}

put_little16 :: (bytes: [] u8, at: s64, value: s64) {
    bytes[at] = cast,trunc(u8) value;
    bytes[at + 1] = cast,trunc(u8) (value >> 8);
}

put_little32 :: (bytes: [] u8, at: s64, value: s64) {
    put_little16(bytes, at, value);
    put_little16(bytes, at + 2, value >> 16);
}
