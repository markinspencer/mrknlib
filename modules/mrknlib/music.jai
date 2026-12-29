Music :: struct {
    stream: AudioStream;
    frame_count: u32;
    looping: bool;
}

load_music_stream :: (file_name: string) -> Music, string {
    music, error := load_from_file(file_name);
    return music, reported(error);
}

load_music_stream_from_memory :: (file_type: string, data: [] u8) -> Music, string {
    music, error := make_music(file_type, data);
    return music, reported(error);
}

is_music_valid :: (music: Music) -> bool {
    return live_track(music) != null;
}

unload_music_stream :: (music: Music) -> bool, string {
    track, voice, error := live_track(music);
    if error return false, error;
    if context.inside_callback return false, INSIDE_CALLBACK;
    mixing.remove_voice(voice);
    remove_track(track);
    return true, "";
}

play_music_stream :: (music: Music) -> bool, string {
    _, voice, error := live_track(music);
    if error return false, error;
    if voice.playing mixing.resume(voice);
    else mixing.start(voice);
    return true, "";
}

is_music_stream_playing :: (music: Music) -> bool {
    _, voice := live_track(music);
    return voice && mixing.is_playing(voice);
}

update_music_stream :: (music: Music) -> bool, string {
    track, voice, error := live_track(music);
    if !error && voice.playing error = refill(track, voice, music.looping);
    return !error, error;
}

stop_music_stream :: (music: Music) -> bool, string {
    track, voice, error := live_track(music);
    if error return false, error;
    stop_track(track, voice);
    return true, "";
}

pause_music_stream :: (music: Music) -> bool, string {
    _, voice, error := live_track(music);
    if error return false, error;
    mixing.pause(voice);
    return true, "";
}

resume_music_stream :: (music: Music) -> bool, string {
    _, voice, error := live_track(music);
    if error return false, error;
    mixing.resume(voice);
    return true, "";
}

seek_music_stream :: (music: Music, position: float32) -> bool, string {
    track, voice, error := live_track(music);
    if error return false, error;
    if !track.source.can_seek return false, "XM and MOD music cannot seek. Use stop_music_stream() to go back to the start.";
    length := get_music_time_length(music);
    if !(position >= 0 && position <= length) return false, tprint("Choose a time from 0 to % seconds.", length);
    frame := track.source.frame_count;
    if position < length frame = cast(s64) (cast(float64) position * track.source.sample_rate + 0.5);
    mixing.restart(voice);
    go_to(track, frame);
    return true, "";
}

set_music_volume :: (music: Music, volume: float32) -> bool, string {
    _, voice, error := live_track(music);
    if !error error = change_volume(voice, volume);
    return !error, error;
}

set_music_pitch :: (music: Music, pitch: float32) -> bool, string {
    _, voice, error := live_track(music);
    if !error error = change_pitch(voice, pitch);
    return !error, error;
}

set_music_pan :: (music: Music, pan: float32) -> bool, string {
    _, voice, error := live_track(music);
    if !error error = change_pan(voice, pan);
    return !error, error;
}

get_music_time_length :: (music: Music) -> float32 {
    track := live_track(music);
    return ifx track then seconds(track, track.source.frame_count) else 0;
}

get_music_time_played :: (music: Music) -> float32 {
    track, voice := live_track(music);
    return ifx track then seconds(track, frame_heard(track, voice)) else 0;
}

#scope_file

#import "Basic";

load_from_file :: (file_name: string) -> Music, error: string {
    if !audio.device return .{}, NO_DEVICE;
    push_allocator(context.default_allocator);
    bytes, unreadable := read_file_data(file_name);
    if unreadable return .{}, unreadable;
    music, error := make_music(extension_of(file_name), bytes);
    if error {
        array_free(bytes);
        return .{}, tprint("Could not load %. %", file_name, error);
    }
    live_track(music).own_file = bytes;
    return music, "";
}

make_music :: (file_type: string, data: [] u8) -> Music, error: string {
    if !audio.device return .{}, NO_DEVICE;
    if !data return .{}, "It has no bytes.";
    push_allocator(context.default_allocator);
    source, unreadable := open_source(file_type, data);
    if unreadable return .{}, unreadable;
    stream, error := add_track(source);
    if error {
        source.close(source.reader);
        return .{}, error;
    }
    return .{stream = stream, frame_count = cast(u32) source.frame_count, looping = true}, "";
}

live_track :: (music: Music) -> *Track, *mixing.Voice, error: string {
    voice, error := live_voice(music.stream, "music");
    if error return null, null, error;
    track := find_track(voice.id);
    if !track return null, null, "This stream belongs to no music.";
    if has_ended(track, voice) stop_track(track, voice);
    return track, voice, "";
}
