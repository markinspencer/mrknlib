#load "file.jai";
#load "mixing.jai";
#load "notes.jai";
#load "pitch.jai";
#load "song.jai";
#load "ticks.jai";
#load "voices.jai";

Reader :: struct {
    Sample :: float32;
    frame_count: s64;
    channels: s32 = 2;
    sample_rate: s32;

    module: Module;
    song: Song;
    voices: [] Voice;
    random: u32 = FIRST_RANDOM;
    frames_in_tick: s64;
    has_returned: bool;
}

open :: (bytes: [] u8, sample_rate: s32) -> Reader, error: string {
    module, invalid := load_module(bytes);
    if invalid {
        free_module(*module);
        return .{}, invalid;
    }
    reader := Reader.{sample_rate = sample_rate, module = module};
    reader.voices = NewArray(module.channel_count, Voice);
    reader.song.loops = NewArray(module.channel_count, Pattern_Loop);
    rows.allocate(*reader.song.path, module.orders.count, MOST_ROWS);
    restart(*reader);
    error: string;
    reader.frame_count, error = count_frames(*reader.song, *module, sample_rate);
    if error {
        close(*reader);
        return .{}, error;
    }
    restart(*reader);
    return reader, "";
}

read :: (reader: *Reader, samples: [] Reader.Sample) -> frames: s64 {
    wanted := samples.count / 2;
    memset(samples.data, 0, samples.count * size_of(Reader.Sample));
    done := 0;
    while done < wanted && !is_at_end(reader) {
        frames := min(wanted - done, reader.frames_in_tick);
        mix_voices(reader, array_view(samples, done * 2, frames * 2));
        reader.frames_in_tick -= frames;
        done += frames;
    }
    return done;
}

is_at_end :: (reader: *Reader) -> bool {
    if !reader.frames_in_tick start_tick(reader);
    return reader.has_returned;
}

repeat :: (reader: *Reader) -> frame: s64 {
    reader.has_returned = false;
    return rows.start_of_row(*reader.song.path);
}

restart :: (reader: *Reader) {
    restart_song(*reader.song, *reader.module);
    for * reader.voices it.* = .{};
    reader.random = FIRST_RANDOM;
    reader.frames_in_tick = 0;
    reader.has_returned = false;
}

close :: (reader: *Reader) {
    free_module(*reader.module);
    rows.release(*reader.song.path);
    array_free(reader.song.loops);
    array_free(reader.voices);
    reader.* = .{};
}

#scope_file

#import "Basic";
rows :: #import "mrknlib/song_rows";

FIRST_RANDOM :: 24492;

start_tick :: (reader: *Reader) {
    song := *reader.song;
    if !song.tick {
        slots: [] Slot;
        slots, reader.has_returned = next_row(song, *reader.module);
        for * slots {
            voice := *reader.voices[it_index];
            voice.slot = it;
            if !is_delayed(it) play_slot(reader, voice);
        }
    }
    for * reader.voices run_tick(reader, it);
    reader.frames_in_tick = end_tick(song, reader.sample_rate);
}
