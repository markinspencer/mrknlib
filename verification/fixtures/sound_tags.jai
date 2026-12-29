id3_tag :: () -> string {
    TITLE_AND_MORE :: 125;
    text := alloc_string(TITLE_AND_MORE);
    memset(text.data, #char "x", text.count);
    return join("TAG", text);
}

ape_tag :: (has_header := true) -> string {
    TITLE :: "\x01\0\0\0\0\0\0\0Title\0x";
    SIZE_AFTER_HEADER :: "\x2f\0\0\0";
    HEADER_FLAGS :: "\0\0\0\xa0";
    FOOTER_FLAGS :: "\0\0\0\x80";
    FOOTER_ALONE_FLAGS :: "\0\0\0\0";
    edge :: (flags: string) -> string {
        return join("APETAGEX", "\xd0\x07\0\0", SIZE_AFTER_HEADER, "\x01\0\0\0", flags, "\0\0\0\0\0\0\0\0");
    }
    if !has_header return join(TITLE, edge(FOOTER_ALONE_FLAGS));
    return join(edge(HEADER_FLAGS), TITLE, edge(FOOTER_FLAGS));
}
