#scope_module

Info :: struct {
    found: bool;
    delay: s64;
    end: s64;
}

without_tags :: (bytes: [] u8) -> data: [] u8, cut_short: bool {
    data := without_ape_tag(without_id3_end(bytes));
    HEADER :: 10;
    if data.count < HEADER || !starts_with(data, "ID3") return data, false;
    HAS_FOOTER :: 0x10;
    size := HEADER + ifx data[5] & HAS_FOOTER then HEADER else 0;
    for 6..9 size += (cast(s64) (data[it] & 0x7f)) << (7 * (9 - it));
    if size > data.count return .[], true;
    return array_view(data, size), false;
}

read_info :: (frame: Frame) -> Info {
    HAS_FRAMES :: 1;
    HAS_BYTES :: 2;
    HAS_CONTENTS :: 4;
    HAS_QUALITY :: 8;
    ENCODER_SIZE :: 36;
    ENCODER_DELAY :: 21;
    DECODER_DELAY :: 529;

    info: Info;
    if layer_of(frame.header) != 3 || frame.skipped return info;
    tag := frame.main.bytes;
    if tag.count < 8 || !(starts_with(tag, "Xing") || starts_with(tag, "Info")) return info;
    flags := tag[7];
    next := 8;
    if flags & HAS_FRAMES {
        if tag.count - next < 4 return info;
        info.end = cast(s64) header_at(*tag[next]) * frames_of(frame.header);
        next += 4;
    }
    if flags & HAS_BYTES next += 4;
    if flags & HAS_CONTENTS next += 100;
    if flags & HAS_QUALITY next += 4;
    if next > tag.count return info;
    if next == tag.count || tag[next] {
        if tag.count - next < ENCODER_SIZE return info;
        sizes := *tag[next + ENCODER_DELAY];
        packed := header_at(sizes) >> 8;
        info.delay = (packed >> 12) + DECODER_DELAY;
        padding := max(cast(s64) (packed & 0xfff) - DECODER_DELAY, 0);
        if info.end > padding info.end -= padding;
        else info.end = 0;
    }
    info.found = true;
    return info;
}

#scope_file

without_id3_end :: (bytes: [] u8) -> [] u8 {
    SIZE :: 128;
    end := bytes.count - SIZE;
    if end > 0 && starts_with(array_view(bytes, end), "TAG") return array_view(bytes, 0, end);
    return bytes;
}

without_ape_tag :: (bytes: [] u8) -> [] u8 {
    NAME :: "APETAGEX";
    EDGE_SIZE :: 32;
    SIZE_PLACE :: 12;
    footer := bytes.count - EDGE_SIZE;
    if footer < 0 || !starts_with(array_view(bytes, footer), NAME) return bytes;
    size_after_header := cast(s64) (cast(*u32) *bytes[footer + SIZE_PLACE]).*;
    first := bytes.count - size_after_header;
    if first < 0 || first > footer return bytes;
    header := first - EDGE_SIZE;
    if header >= 0 && starts_with(array_view(bytes, header), NAME) first = header;
    return array_view(bytes, 0, first);
}

starts_with :: (bytes: [] u8, text: string) -> bool {
    if bytes.count < text.count return false;
    return string.{text.count, bytes.data} == text;
}

#import "Basic";
