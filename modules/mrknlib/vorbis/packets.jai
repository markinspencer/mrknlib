#scope_module

Cursor :: struct {
    page: Page;
    size_index: s64;
    next: *u8;
}

Packet :: struct {
    size: s64;
    first_byte: u8;
    granule: s64;
    page_byte: s64;
}

cursor_on :: (page: Page) -> Cursor {
    return .{page, 0, page.body};
}

next_packet :: (stream: Stream, cursor: *Cursor, buffer: [] u8) -> Packet, found: bool {
    start := cursor.*;
    packet := Packet.{granule = NO_GRANULE};
    while true {
        if cursor.size_index == cursor.page.sizes.count {
            if !enter_next_page(stream, cursor) break;
            is_continued := (cursor.page.kind & .CONTINUED) != 0;
            if packet.size && !is_continued break;
            if is_continued && !packet.size take_part(cursor);
            continue;
        }
        part, ended := take_part(cursor);
        if !packet.size && part packet.first_byte = part[0];
        if packet.size < buffer.count {
            memcpy(buffer.data + packet.size, part.data, min(part.count, buffer.count - packet.size));
        }
        packet.size += part.count;
        if !ended continue;
        packet.page_byte = cursor.page.byte;
        if cursor.size_index == cursor.page.ended_sizes packet.granule = cursor.page.granule;
        return packet, true;
    }
    cursor.* = start;
    return packet, false;
}

last_packet_on :: (page: Page) -> Cursor, found: bool {
    start := page.ended_sizes - 1;
    while start > 0 && page.sizes[start - 1] == FULL_SIZE start -= 1;
    is_whole := start > 0 || (!start && !(page.kind & .CONTINUED));
    cursor := cursor_on(page);
    while cursor.size_index < start take_part(*cursor);
    return cursor, is_whole;
}

enter_next_page :: (stream: Stream, cursor: *Cursor) -> bool {
    page := cursor.page;
    if page.kind & .LAST return false;
    while true {
        valid: bool;
        page, valid = read_page(stream.data, page.end);
        if !valid return false;
        if page.serial != stream.serial continue;
        if page.kind & .FIRST return false;
        cursor.* = cursor_on(page);
        return true;
    }
    return false;
}

#scope_file

take_part :: (cursor: *Cursor) -> part: [] u8, ended: bool {
    part := [] u8.{0, cursor.next};
    ended := false;
    while !ended && cursor.size_index < cursor.page.sizes.count {
        size := cursor.page.sizes[cursor.size_index];
        cursor.size_index += 1;
        part.count += size;
        ended = size != FULL_SIZE;
    }
    cursor.next += part.count;
    return part, ended;
}
