load_codepoints :: (text: string) -> [] s32 {
    codepoints := NewArray(count_codepoints(text), s32, initialize = false);
    position: s64;
    for * codepoints {
        codepoint, size := get_codepoint(text, position);
        it.* = codepoint;
        position += size;
    }
    return codepoints;
}

load_utf8 :: (codepoints: [] s32) -> string {
    builder: String_Builder;
    defer free_buffers(*builder);
    bytes: [LONGEST_CHARACTER] u8;
    for codepoints if is_character(it) {
        encoded := string.{bytes.count, bytes.data};
        Unicode.character_utf32_to_utf8(cast(u32) it, *encoded);
        append(*builder, encoded);
    }
    return builder_to_string(*builder);
}

get_codepoint_count :: (text: string) -> s32 {
    return to_s32(count_codepoints(text));
}

get_codepoint :: (text: string, position: int = 0) -> codepoint: s32, size: s32 {
    if position < 0 || position >= text.count return 0, 0;
    code, size, status := Unicode.character_utf8_to_utf32(text.data + position, text.count - position, true);
    if status != .CONVERSION_OK return BROKEN_BYTE, 1;
    return cast(s32) code, cast(s32) size;
}

get_codepoint_next :: get_codepoint;

get_codepoint_previous :: (text: string, position: int) -> codepoint: s32, size: s32 {
    if position <= 0 || position > text.count return 0, 0;
    start := position - 1;
    while start > 0 && position - start < LONGEST_CHARACTER && continues_character(text[start]) start -= 1;
    codepoint, size := get_codepoint(text, start);
    if start + size != position return BROKEN_BYTE, 1;
    return codepoint, size;
}

codepoint_to_utf8 :: (codepoint: s32) -> string {
    if !is_character(codepoint) return "";
    return Unicode.character_utf32_to_utf8(cast(u32) codepoint,, temp);
}

#scope_file

#import "Basic";

Unicode :: #import "Unicode";

BROKEN_BYTE: s32 : #char "?";
LONGEST_CHARACTER :: 4;

count_codepoints :: (text: string) -> s64 {
    count, position: s64;
    while position < text.count {
        _, size := get_codepoint(text, position);
        position += size;
        count += 1;
    }
    return count;
}

continues_character :: (byte: u8) -> bool {
    return (byte & 0xc0) == 0x80;
}

is_character :: (codepoint: s32) -> bool {
    is_surrogate := codepoint >= 0xd800 && codepoint <= 0xdfff;
    return codepoint >= 0 && codepoint <= 0x10ffff && !is_surrogate;
}
