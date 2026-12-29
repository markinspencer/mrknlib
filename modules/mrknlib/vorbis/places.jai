#scope_module

Place :: struct {
    cursor: Cursor;
    granule: s64;
}

measure :: (reader: *Reader) -> has_samples: bool {
    if !find_start(reader) return false;
    last := last_page_of(reader);
    reader.last_page = last.byte;
    end := last.granule;
    if !approach(reader, end - 1) end = min(end, reader.next.granule);
    reader.frame_count = end - max(reader.start, 0);
    return reader.frame_count > 0;
}

approach :: (reader: *Reader, wanted: s64) -> is_reached: bool {
    reader.decoder.quarter_before = 0;
    reader.next = place_before(reader, wanted);
    ahead := reader.next;
    size_before := 0;
    while true {
        start := ahead.cursor;
        packet, found := next_packet(reader.stream, *ahead.cursor, .[]);
        if !found return false;
        mode := mode_of(reader.setup, packet);
        if mode {
            if size_before ahead.granule += (size_before + mode.block_size) / 4;
            if ahead.granule > wanted return true;
            reader.next = .{start, ahead.granule};
            size_before = mode.block_size;
        }
        if !is_in_step(reader, packet, ahead.granule) return false;
    }
    return false;
}

is_in_step :: (reader: *Reader, packet: Packet, granule: s64) -> bool {
    return packet.granule == NO_GRANULE || packet.granule == granule || packet.page_byte >= reader.last_page;
}

#scope_file

find_start :: (reader: *Reader) -> bool {
    cursor := reader.first;
    size_before := 0;
    length := 0;
    while true {
        packet, found := next_packet(reader.stream, *cursor, .[]);
        if !found return false;
        mode := mode_of(reader.setup, packet);
        if mode {
            if size_before length += (size_before + mode.block_size) / 4;
            size_before = mode.block_size;
        }
        if packet.granule == NO_GRANULE continue;
        reader.start = ifx cursor.page.kind & .LAST then 0 else packet.granule - length;
        return true;
    }
    return false;
}

last_page_of :: (reader: *Reader) -> Page {
    REACH :: 2 * MOST_PAGE_SIZE;
    end := reader.stream.data.count;
    first := max(reader.first.page.byte, end - REACH);
    while true {
        page, found := find_page_backwards(*reader.stream, first, end);
        if !found || page.serial != reader.stream.serial break;
        if page.granule != NO_GRANULE return page;
        end = page.byte;
    }
    cursor := reader.first;
    last := cursor.page;
    while enter_next_page(reader.stream, *cursor) if cursor.page.granule != NO_GRANULE last = cursor.page;
    return last;
}

place_before :: (reader: *Reader, wanted: s64) -> Place {
    nearest := Place.{reader.first, reader.start};
    first, end := reader.first.page.byte, reader.last_page;
    while first < end {
        middle := first + (end - first) / 2;
        place, found := find_place(reader, middle, end);
        if found && place.granule <= wanted {
            nearest = place;
            first = place.cursor.page.byte + 1;
        }
        else end = middle;
    }
    return nearest;
}

find_place :: (reader: *Reader, first: s64, end: s64) -> Place, found: bool {
    next := first;
    while true {
        page, found := find_page(*reader.stream, next, end);
        if !found return .{}, false;
        next = page.end;
        if page.serial != reader.stream.serial || page.granule == NO_GRANULE continue;
        cursor, is_whole := last_packet_on(page);
        if !is_whole continue;
        ahead := cursor;
        packet := next_packet(reader.stream, *ahead, .[]);
        if mode_of(reader.setup, packet) return .{cursor, page.granule}, true;
    }
    return .{}, false;
}

#import "Basic";
