#scope_module

Places :: struct {
    COUNT :: 512;
    list: [COUNT] Stream;
    count: s64;
    distance: s64;
}

mark_places :: (places: *Places, data: [] u8) -> raw_frames: s64 {
    FIRST_DISTANCE :: 4 * MOST_FRAMES;
    places.distance = FIRST_DISTANCE;
    stream: Stream;
    frame: Frame = ---;
    while true {
        if stream.frame >= places.count * places.distance mark(places, stream);
        if !next_frame(*stream, data, *frame) return stream.frame;
    }
    return 0;
}

approach :: (reader: *Reader, wanted: s64) {
    WARM_UP :: 2 * MOST_FRAMES;
    last_unheard := wanted - WARM_UP;
    places := *reader.decoder.places;
    index := place_before(places, last_unheard);
    step := 1;
    while true {
        reader.next = places.list[index];
        forget_sound(reader.decoder);
        while reader.next.frame <= last_unheard && skip_next(reader) {}
        if reader.decoder.known == reader.next.kept || !index return;
        index = max(index - step, 0);
        step *= 2;
    }
}

#scope_file

mark :: (places: *Places, stream: Stream) {
    if places.count == Places.COUNT {
        places.count /= 2;
        places.distance *= 2;
        for 0..places.count - 1 places.list[it] = places.list[it * 2];
    }
    places.list[places.count] = stream;
    places.count += 1;
}

place_before :: (places: *Places, frame: s64) -> s64 {
    index := clamp(frame / places.distance, 0, places.count - 1);
    while index && places.list[index].frame > frame index -= 1;
    return index;
}

#import "Basic";
