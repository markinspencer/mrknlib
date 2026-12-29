#scope_module

NO_GRANULE :: -1;

Page :: struct {
    byte: s64;
    end: s64;
    kind: Page_Kind;
    granule: s64;
    serial: u32;
    sizes: [] u8;
    body: *u8;
    ended_sizes: s64;
}

Page_Kind :: enum_flags u8 {
    CONTINUED :: 1;
    FIRST :: 2;
    LAST :: 4;
}

read_page :: (data: [] u8, byte: s64) -> Page, valid: bool {
    page: Page;
    if byte + HEAD_SIZE > data.count || !starts_page(data.data + byte) return page, false;
    head := data.data + byte;
    size_count := cast(s64) head[SIZE_COUNT];
    if byte + HEAD_SIZE + size_count > data.count return page, false;
    page.byte = byte;
    page.kind = xx head[KIND];
    page.granule = (cast(*s64) (head + GRANULE)).*;
    page.serial = (cast(*u32) (head + SERIAL)).*;
    page.sizes = .{size_count, head + HEAD_SIZE};
    page.body = head + HEAD_SIZE + size_count;
    page.end = byte + HEAD_SIZE + size_count;
    for page.sizes {
        page.end += it;
        if it != FULL_SIZE page.ended_sizes = it_index + 1;
    }
    if page.end > data.count return page, false;
    return page, checksum_of(head, page.end - byte) == (cast(*u32) (head + CHECKSUM)).*;
}

find_page :: (stream: *Stream, first: s64, end: s64) -> Page, found: bool {
    for first..min(end, stream.data.count - HEAD_SIZE + 1) - 1 {
        page, valid := read_likely_page(stream, it);
        if valid return page, true;
    }
    return .{}, false;
}

find_page_backwards :: (stream: *Stream, first: s64, end: s64) -> Page, found: bool {
    for < max(first, 0)..min(end, stream.data.count - HEAD_SIZE + 1) - 1 {
        page, valid := read_likely_page(stream, it);
        if valid return page, true;
    }
    return .{}, false;
}

FULL_SIZE :: 255;
MOST_PAGE_SIZE :: HEAD_SIZE + FULL_SIZE + FULL_SIZE * FULL_SIZE;

#scope_file

HEAD_SIZE :: 27;
KIND :: 5;
GRANULE :: 6;
SERIAL :: 14;
CHECKSUM :: 22;
SIZE_COUNT :: 26;

starts_page :: inline (head: *u8) -> bool {
    MARK :: 0x5367_674f;
    return (cast(*u32) head).* == MARK && !head[4];
}

checksum_of :: (head: *u8, size: s64) -> u32 {
    NOTHING :: u8.[0, 0, 0, 0];
    sum := checksum(0, .{CHECKSUM, head});
    sum = checksum(sum, NOTHING);
    return checksum(sum, .{size - SIZE_COUNT, head + SIZE_COUNT});
}

read_likely_page :: inline (stream: *Stream, byte: s64) -> Page, valid: bool {
    MOST_FALSE_PAGES :: 1000;
    if !starts_page(stream.data.data + byte) || stream.false_pages == MOST_FALSE_PAGES return .{}, false;
    page, valid := read_page(stream.data, byte);
    if !valid stream.false_pages += 1;
    return page, valid;
}
