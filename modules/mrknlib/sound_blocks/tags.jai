without_end_tags :: (bytes: [] u8) -> [] u8 {
    return without_ape_tag(without_id3_tag(bytes));
}

is_tag_or_padding :: (bytes: [] u8) -> bool {
    for without_end_tags(bytes) if it return false;
    return true;
}

#scope_file

without_id3_tag :: (bytes: [] u8) -> [] u8 {
    SIZE :: 128;
    first := bytes.count - SIZE;
    if first < 0 || !is_text_at(bytes, first, "TAG") return bytes;
    return array_view(bytes, 0, first);
}

without_ape_tag :: (bytes: [] u8) -> [] u8 {
    NAME :: "APETAGEX";
    EDGE_SIZE :: 32;
    footer := bytes.count - EDGE_SIZE;
    if footer < 0 || !is_text_at(bytes, footer, NAME) return bytes;
    size := size_in_ape_edge(bytes, footer);
    first := bytes.count - size;
    if first < 0 || first > footer return bytes;
    header := first - EDGE_SIZE;
    has_header := header >= 0 && is_text_at(bytes, header, NAME) && size_in_ape_edge(bytes, header) == size;
    return array_view(bytes, 0, ifx has_header then header else first);
}

size_in_ape_edge :: (bytes: [] u8, edge: s64) -> s64 {
    SIZE_PLACE :: 12;
    return (cast(*u32) *bytes[edge + SIZE_PLACE]).*;
}

is_text_at :: (bytes: [] u8, place: s64, text: string) -> bool {
    return string.{text.count, bytes.data + place} == text;
}
