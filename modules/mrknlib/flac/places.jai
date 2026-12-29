#scope_module

Place :: struct {
    byte: s64;
    frame: s64;
}

nearest_place :: (reader: *Reader) -> Place {
    nearest: Place;
    end := reader.data.count;
    while end - nearest.byte > 1 {
        middle := (nearest.byte + end) / 2;
        place, found := next_place(reader, middle, end);
        if found && place.frame <= reader.position nearest = place;
        else end = middle;
    }
    return nearest;
}

count_frames :: (reader: *Reader) -> error: string {
    end, found := end_of_last_block(reader);
    if !found return "The FLAC data has no undamaged block.";
    if !blocks.is_tag_or_padding(array_view(reader.data, end.byte)) return "The FLAC data is damaged or cut short at its end.";
    named_frames := reader.frame_count;
    if named_frames && named_frames != end.frame return tprint("The FLAC data ends after % frames instead of %.", end.frame, named_frames);
    reader.frame_count = end.frame;
    return "";
}

#scope_file

end_of_last_block :: (reader: *Reader) -> Place, found: bool {
    MOST_FALSE_HEADERS :: 16;
    defer reader.next = .{};
    false_headers := 0;
    byte := reader.data.count - 1;
    while byte >= 0 && false_headers < MOST_FALSE_HEADERS {
        header, valid := read_header(reader, byte);
        if valid {
            reader.next = .{byte, header.first_frame};
            if decode_next(reader) return reader.next, true;
            false_headers += 1;
        }
        byte -= 1;
    }
    return .{}, false;
}

next_place :: (reader: *Reader, first: s64, end: s64) -> Place, found: bool {
    for first..end - 1 {
        if reader.data[it] != 0xff continue;
        header, valid := read_header(reader, it);
        if valid return .{it, header.first_frame}, true;
    }
    return .{}, false;
}
