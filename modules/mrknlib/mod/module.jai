#load "file.jai";
#load "mixing.jai";
#load "notes.jai";
#load "pitch.jai";
#load "song.jai";
#load "ticks.jai";
#load "voices.jai";

Reader :: struct {
    Sample :: s16;
    frame_count: s64;
    channels: s32 = 2;
    sample_rate: s32 = SAMPLE_RATE;

    module: Module;
    song: Song;
    voices: [] Voice;
    last_left, last_right: s16;
    has_returned: bool;
}

open :: (bytes: [] u8) -> Reader, error: string {
    module, invalid := load_module(bytes);
    if invalid return .{}, invalid;
    reader := Reader.{module = module};
    reader.voices = NewArray(module.channel_count, Voice);
    reader.song.loops = NewArray(module.channel_count, Pattern_Loop);
    rows.allocate(*reader.song.path, module.orders.count, ROWS);
    restart(*reader);
    error: string;
    reader.frame_count, error = count_frames(*reader.song, *module);
    if error {
        close(*reader);
        return .{}, error;
    }
    restart(*reader);
    return reader, "";
}

read :: (reader: *Reader, samples: [] Reader.Sample) -> frames: s64 {
    wanted := samples.count / 2;
    done := 0;
    while done < wanted && !is_at_end(reader) {
        frames := min(wanted - done, reader.song.frames_to_event);
        mix_voices(reader, array_view(samples, done * 2, frames * 2));
        reader.song.frames_to_event -= frames;
        done += frames;
    }
    return done;
}

is_at_end :: (reader: *Reader) -> bool {
    if !reader.song.frames_to_event start_event(reader);
    return reader.has_returned;
}

repeat :: (reader: *Reader) -> frame: s64 {
    reader.has_returned = false;
    return rows.start_of_row(*reader.song.path);
}

restart :: (reader: *Reader) {
    restart_song(*reader.song);
    for * reader.voices it.* = .{};
    reader.last_left = 0;
    reader.last_right = 0;
    reader.has_returned = false;
}

close :: (reader: *Reader) {
    rows.release(*reader.song.path);
    array_free(reader.song.loops);
    array_free(reader.voices);
    reader.* = .{};
}

#scope_module

SAMPLE_RATE :: 48000;

#scope_file

#import "Basic";
rows :: #import "mrknlib/song_rows";

start_event :: (reader: *Reader) {
    event: Event;
    notes: [] u8;
    event, notes, reader.has_returned = next_event(*reader.song, *reader.module);
    if #complete event == {
        case .ROW;  for * reader.voices play_note(reader, it, note_at(notes, it_index));
        case .TICK; for * reader.voices run_tick(it);
        case .REST;
    }
}
