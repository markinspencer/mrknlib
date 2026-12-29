#scope_module

follow_chunks :: (bytes: [] u8) -> Format, samples: [] u8, error: string {
    tags := blocks.without_end_tags(bytes).count;
    ending := Ending.{bytes = bytes, tags = tags, padding = tags};
    paths: Paths;
    put_in(*paths, 0, .{});
    last_error: string;
    while paths.count {
        likeliest := paths.items[0];
        if likeliest.ended return likeliest.format, likeliest.samples, "";

        index := hindmost(paths);
        path := take_out(*paths, index);
        size, error := follow_chunk(*path, *ending);
        if error {
            last_error = error;
            continue;
        }
        can_have_filler := size & 1;
        if can_have_filler {
            put_in(*paths, index, path);
            path.at += 1;
        }
        put_in(*paths, index, path);
    }
    return .{}, .[], last_error;
}

#scope_file

Path :: struct {
    at := FIRST_CHUNK;
    format: Format;
    samples: [] u8;
    found_samples: bool;
    ended: bool;
}

Paths :: struct {
    MOST :: 8;
    items: [MOST] Path;
    count: s64;
}

put_in :: (paths: *Paths, index: s64, path: Path) {
    if index == Paths.MOST return;
    paths.count = min(paths.count + 1, Paths.MOST);
    for < index + 1..paths.count - 1 paths.items[it] = paths.items[it - 1];
    paths.items[index] = path;
}

take_out :: (paths: *Paths, index: s64) -> Path {
    removed := paths.items[index];
    paths.count -= 1;
    for index..paths.count - 1 paths.items[it] = paths.items[it + 1];
    return removed;
}

hindmost :: (paths: Paths) -> index: s64 {
    index := 0;
    for 1..paths.count - 1 {
        path := paths.items[it];
        if !path.ended && path.at < paths.items[index].at index = it;
    }
    return index;
}

follow_chunk :: (path: *Path, ending: *Ending) -> size: s64, error: string {
    bytes := ending.bytes;
    if ends_at(ending, path.at) {
        if !path.found_samples return 0, ifx path.at < bytes.count then CUT_SHORT else "The WAV data has no samples.";
        path.ended = true;
        return 0, "";
    }
    body, damaged := read_chunk(bytes, path.at);
    if damaged return 0, damaged;
    if !path.found_samples && has_tag(bytes, path.at, "fmt ") {
        invalid: string;
        path.format, invalid = read_format(body);
        if invalid return 0, invalid;
    }
    if !path.found_samples && has_tag(bytes, path.at, "data") {
        if !path.format.channels return 0, "The WAV data has samples before their format.";
        path.samples = body;
        path.found_samples = true;
    }
    path.at += CHUNK_HEADER_SIZE + body.count;
    return body.count, "";
}

Ending :: struct {
    bytes: [] u8;
    tags: s64;
    padding: s64;
}

ends_at :: (ending: *Ending, at: s64) -> bool {
    if ending.bytes.count - at < CHUNK_HEADER_SIZE return true;
    if at > ending.tags return false;
    while ending.padding > at && !ending.bytes[ending.padding - 1] ending.padding -= 1;
    return ending.padding <= at;
}

read_chunk :: (bytes: [] u8, at: s64) -> body: [] u8, error: string {
    FIRST_LETTER :: #char " ";
    LAST_LETTER :: #char "~";
    for at..at + 3 if bytes[it] < FIRST_LETTER || bytes[it] > LAST_LETTER return .[], "The WAV data has bytes that belong to no chunk.";
    first := at + CHUNK_HEADER_SIZE;
    size := little32(bytes, at + 4);
    available := bytes.count - first;
    if is_unknown(size) && has_tag(bytes, at, "data") size = available;
    if size > available return .[], CUT_SHORT;
    return array_view(bytes, first, size), "";
}
