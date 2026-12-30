#scope_module

Track :: struct {
    id: u64;
    source: Source;
    own_file: [] u8;
    block: [] u8;

    queued: s64;
    places: [..] Place;
    looping: bool;
    ended: bool;
    damaged: bool;
    end: s64;
}

Place :: struct {
    queued: s64;
    frame: s64;
}

add_track :: (source: Source) -> AudioStream, error: string {
    if source.frame_count > U32_MAX return .{}, "It has more than 4294967295 frames.";
    if source.channels > MOST_CHANNELS return .{}, tprint("Music can have up to % channels, not %.", MOST_CHANNELS, source.channels);
    stream, error := make_stream(source.sample_rate, source.sample_size, min(source.channels, SPEAKERS));
    if error return .{}, error;
    stream.channels = cast(u32) source.channels;

    voice := live_voice(stream);
    size := voice.buffers.frames * frame_size(*source);
    track := New(Track);
    track.* = .{id = stream.id, source = source, block = .{size, alloc(size)}};
    if !track.block.data {
        mixing.remove_voice(voice);
        free(track);
        return .{}, "There is not enough memory for the music.";
    }
    go_to(track, 0);
    array_add(*audio.tracks, track);
    return stream, "";
}

find_track :: (id: u64) -> *Track {
    for audio.tracks if it.id == id return it;
    return null;
}

remove_track :: (track: *Track) {
    array_unordered_remove_by_value(*audio.tracks, track);
    free_track(track);
}

free_tracks :: () {
    for audio.tracks free_track(it);
    array_free(audio.tracks);
}

go_to :: (track: *Track, frame: s64) {
    track.source.seek(track.source.reader, frame);
    track.queued = 0;
    track.ended = false;
    track.damaged = false;
    track.places.count = 0;
    array_add(*track.places, .{0, frame});
}

stop_track :: (track: *Track, voice: *mixing.Voice) {
    mixing.stop(voice);
    go_to(track, 0);
}

has_ended :: (track: *Track, voice: *mixing.Voice) -> bool {
    return !goes_on(track) && mixing.frames_played(voice) >= track.end;
}

frame_heard :: (track: *Track, voice: *mixing.Voice) -> s64 {
    return frame_at(track, mixing.frames_played(voice));
}

seconds :: (track: *Track, frames: s64) -> float32 {
    return cast(float32) (cast(float64) frames / track.source.sample_rate);
}

refill :: (track: *Track, voice: *mixing.Voice, looping: bool) -> error: string {
    forget_places(track, mixing.frames_played(voice));
    track.looping = looping;
    error := "";
    for 1..mixing.BUFFERS {
        if error || !mixing.has_room(voice) break;
        frames: s64;
        frames, error = decode_block(track, voice.buffers.frames);
        conversion := queue_block(track, voice, frames);
        if conversion error = conversion;
    }
    return error;
}

#scope_file

#import "Basic";
#import "Math";
#import "Extensions/SDL3";

MOST_CHANNELS :: 8;
SPEAKERS :: 2;

free_track :: (track: *Track) {
    push_allocator(context.default_allocator);
    track.source.close(track.source.reader);
    array_free(track.places);
    array_free(track.block);
    array_free(track.own_file);
    free(track);
}

goes_on :: (track: *Track) -> bool {
    return !track.ended || (track.looping && !track.damaged);
}

decode_block :: (track: *Track, wanted: s64) -> frames: s64, error: string {
    source := *track.source;
    done := 0;
    while done < wanted && goes_on(track) {
        if track.ended array_add(*track.places, .{track.queued + done, source.repeat(source.reader)});
        frames, damaged := source.read(source.reader, track.block.data + done * frame_size(source), wanted - done);
        done += frames;
        track.ended = damaged || source.is_at_end(source.reader);
        track.damaged = damaged;
        track.end = track.queued + done;
        if damaged return done, tprint("The music is damaged after % seconds and ends there.", seconds(track, frame_at(track, track.end)));
    }
    return done, "";
}

queue_block :: (track: *Track, voice: *mixing.Voice, frames: s64) -> error: string {
    track.queued += voice.buffers.frames;
    if track.source.channels <= SPEAKERS || !frames {
        mixing.fill(voice, track.block.data, frames);
        return "";
    }
    format := ifx track.source.sample_size == 16 then SDL_AudioFormat.S16 else .F32;
    from := SDL_AudioSpec.{format, xx track.source.channels, xx track.source.sample_rate};
    to := SDL_AudioSpec.{format, SPEAKERS, from.freq};
    stereo: *u8;
    size: s32;
    ok := SDL_ConvertAudioSamples(*from, track.block.data, xx (frames * frame_size(*track.source)), *to, *stereo, *size);
    defer SDL_free(stereo);
    mixing.fill(voice, stereo, ifx ok then frames else 0);
    return ifx ok then "" else tprint("Could not make stereo of % channels (%).", from.channels, to_string(SDL_GetError()));
}

frame_size :: (source: *Source) -> s64 {
    return source.channels * source.sample_size / 8;
}

frame_at :: (track: *Track, queued: s64) -> s64 {
    place := track.places[places_passed(track, queued)];
    return min(place.frame + queued - place.queued, track.source.frame_count);
}

places_passed :: (track: *Track, queued: s64) -> s64 {
    passed := 0;
    while passed + 1 < track.places.count && track.places[passed + 1].queued <= queued passed += 1;
    return passed;
}

forget_places :: (track: *Track, played: s64) {
    passed := places_passed(track, played);
    if !passed return;
    for passed..track.places.count - 1 track.places[it - passed] = track.places[it];
    track.places.count -= passed;
}
