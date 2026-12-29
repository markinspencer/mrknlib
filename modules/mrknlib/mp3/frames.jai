#scope_module

MOST_KEPT :: 511;
MOST_FREE_SIZE :: 2304;

Stream :: struct {
    byte: s64;
    frame: s64;
    header: Header;
    free_size: s64;
    failed_searches: s64;
    kept: s64;
}

Frame :: struct {
    header: Header;
    frame_count: s64;
    starts_over: bool;
    skipped: s64;
    end: s64;
    bytes: [] u8;
    main: Main_Data;
}

Main_Data :: struct {
    bytes: [] u8;
    borrowed: s64;
}

next_frame :: (stream: *Stream, data: [] u8, frame: *Frame) -> bool {
    size := size_of_next(stream.*, data);
    frame.starts_over = !size;
    frame.skipped = 0;
    if !size {
        frame.skipped, size = find_frame(stream, data);
        if !size return false;
    }
    frame.bytes = .{size, data.data + stream.byte};
    frame.header = header_at(frame.bytes.data);
    stream.header = frame.header;
    stream.byte += size;
    frame.end = stream.byte;
    frame.main = .{};
    if layer_of(frame.header) == 3 take_main_data(stream, frame);
    else frame.frame_count = frames_of(frame.header);
    stream.frame += frame.frame_count;
    return true;
}

first_sounding_frame :: (data: [] u8) -> Frame, found: bool {
    stream: Stream;
    frame: Frame;
    while next_frame(*stream, data, *frame) if frame.frame_count return frame, true;
    return frame, false;
}

#scope_file

size_of_next :: (stream: Stream, data: [] u8) -> s64 {
    rest := array_view(data, stream.byte);
    if rest.count <= HEADER_SIZE || !stream.header return 0;
    header := header_at(rest.data);
    if !continues(stream.header, header) return 0;
    size := size_of_frame(header, stream.free_size);
    if size == rest.count return size;
    if size + HEADER_SIZE > rest.count || !continues(header, header_at(rest.data + size)) return 0;
    return size;
}

find_frame :: (stream: *Stream, data: [] u8) -> skipped: s64, size: s64 {
    MOST_FAILED_SEARCHES :: 1000;
    first := stream.byte;
    stream.byte = data.count;
    stream.kept = 0;
    stream.free_size = 0;
    for first..data.count - HEADER_SIZE - 1 {
        if data[it] != 0xff continue;
        rest := array_view(data, it);
        header := header_at(rest.data);
        if !is_valid(header) continue;
        free := has_free_size(header);
        free_size := ifx free && stream.failed_searches < MOST_FAILED_SEARCHES then find_free_size(rest) else 0;
        size := size_of_frame(header, free_size);
        fills_rest := it == first && size == rest.count;
        if (free_size || !free) && (fills_rest || is_followed(rest, size, free_size)) {
            stream.byte = it;
            stream.free_size = free_size;
            return it - first, size;
        }
        if free stream.failed_searches += 1;
    }
    return data.count - first, 0;
}

find_free_size :: (data: [] u8) -> s64 {
    header := header_at(data.data);
    for HEADER_SIZE..min(MOST_FREE_SIZE, (data.count - HEADER_SIZE + 1) / 2) - 1 {
        if data[it] != 0xff continue;
        next := header_at(data.data + it);
        if !continues(header, next) continue;
        free_size := it - padding_of(header);
        after := it + size_of_frame(next, free_size);
        if after + HEADER_SIZE > data.count || !continues(header, header_at(data.data + after)) continue;
        if free_size return free_size;
    }
    return 0;
}

is_followed :: (data: [] u8, size: s64, free_size: s64) -> bool {
    FRAMES_TO_CHECK :: 10;
    header := header_at(data.data);
    next := size;
    for 0..FRAMES_TO_CHECK - 1 {
        if next + HEADER_SIZE > data.count return it > 0;
        following := header_at(data.data + next);
        if !continues(header, following) return false;
        next += size_of_frame(following, free_size);
    }
    return true;
}

take_main_data :: (stream: *Stream, frame: *Frame) {
    frame.frame_count = 0;
    side, valid := measure_side_info(frame.bytes, frame.header);
    if !valid {
        stream.header = 0;
        return;
    }
    frame.main.bytes = array_view(frame.bytes, side.end);
    frame.main.borrowed = min(stream.kept, side.main_begin);
    used := 0;
    if frame.main.borrowed == side.main_begin {
        frame.frame_count = frames_of(frame.header);
        used = (side.main_bits + 7) >> 3;
    }
    stream.kept = min(MOST_KEPT, frame.main.borrowed + frame.main.bytes.count - used);
}

#import "Basic";
