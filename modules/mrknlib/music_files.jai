#scope_module

Source :: struct {
    reader: *void;
    frame_count: s64;
    sample_rate: s64;
    sample_size: s64;
    channels: s64;
    can_seek: bool;

    read: (reader: *void, samples: *void, frames: s64) -> frames: s64, damaged: bool;
    is_at_end: (reader: *void) -> bool;
    seek: (reader: *void, frame: s64);
    repeat: (reader: *void) -> frame: s64;
    close: (reader: *void);
}

open_source :: (file_type: string, data: [] u8) -> Source, error: string {
    if detect_sound_type(file_type, data) == {
        case .WAV;  return open_recording(data, wav.open, wav.read, wav.seek, wav.close);
        case .QOA;  return open_recording(data, qoa.open, qoa.read, qoa.seek, qoa.close);
        case .FLAC; return open_recording(data, flac.open, flac.read, flac.seek, flac.close);
        case .MP3;  return open_recording(data, mp3.open, mp3.read, mp3.seek, mp3.close);
        case .OGG;  return open_recording(data, vorbis.open, vorbis.read, vorbis.seek, vorbis.close);
        case .XM;
            song, error := xm.open(data, cast(s32) audio.mixer.rate);
            return open_song(song, error, xm.read, xm.is_at_end, xm.restart, xm.repeat, xm.close);
        case .MOD;
            song, error := mod.open(data);
            return open_song(song, error, mod.read, mod.is_at_end, mod.restart, mod.repeat, mod.close);
    }
    return .{}, "The bytes do not start like a known music file.";
}

#scope_file

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";
flac :: #import "mrknlib/flac";
mod :: #import "mrknlib/mod";
mp3 :: #import "mrknlib/mp3";
qoa :: #import "mrknlib/qoa";
vorbis :: #import "mrknlib/vorbis";
wav :: #import "mrknlib/wave";
xm :: #import "mrknlib/xm";

open_recording :: (data: [] u8, open: (bytes: [] u8) -> ($Reader, string),
                   $read: (reader: *Reader, samples: [] Reader.Sample) -> s64,
                   $seek: (reader: *Reader, frame: s64) -> bool,
                   $close: (reader: *Reader)) -> Source, error: string {
    opened, invalid := open(data);
    if invalid return .{}, invalid;
    source := describe(opened);
    source.can_seek = true;
    source.read = (reader: *void, samples: *void, frames: s64) -> s64, bool {
        typed := cast(*Reader) reader;
        given := read(typed, .{frames * typed.channels, xx samples});
        return given, blocks.stopped_at_damage(typed, frames, given);
    };
    source.is_at_end = (reader: *void) -> bool {
        typed := cast(*Reader) reader;
        return typed.position == typed.frame_count;
    };
    source.seek = (reader: *void, frame: s64) { seek(xx reader, frame); };
    source.repeat = (reader: *void) -> s64 {
        seek(xx reader, 0);
        return 0;
    };
    source.close = (reader: *void) {
        close(xx reader);
        free(reader);
    };
    return source, "";
}

open_song :: (opened: $Song, error: string,
              $read: (song: *Song, samples: [] Song.Sample) -> s64,
              $is_at_end: (song: *Song) -> bool,
              $restart: (song: *Song),
              $repeat: (song: *Song) -> s64,
              $close: (song: *Song)) -> Source, error: string {
    if error return .{}, error;
    source := describe(opened);
    source.read = (reader: *void, samples: *void, frames: s64) -> s64, bool {
        song := cast(*Song) reader;
        return read(song, .{frames * song.channels, xx samples}), false;
    };
    source.is_at_end = (reader: *void) -> bool { return is_at_end(xx reader); };
    source.seek = (reader: *void, frame: s64) { restart(xx reader); };
    source.repeat = (reader: *void) -> s64 { return repeat(xx reader); };
    source.close = (reader: *void) {
        close(xx reader);
        free(reader);
    };
    return source, "";
}

describe :: (opened: $Reader) -> Source {
    reader := New(Reader);
    reader.* = opened;
    return .{
        reader = reader,
        frame_count = opened.frame_count,
        sample_rate = opened.sample_rate,
        sample_size = size_of(Reader.Sample) * 8,
        channels = opened.channels
    };
}
