#scope_module

Source :: struct {
    reader: *void;
    frame_count: s64;
    sample_rate: s64;
    sample_size: s64;
    channels: s64;
    can_seek: bool;

    read: (reader: *void, samples: *void, frames: s64) -> frames: s64, damaged: bool;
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
    }
    return .{}, "The bytes do not start like a known music file.";
}

#scope_file

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";
flac :: #import "mrknlib/flac";
mp3 :: #import "mrknlib/mp3";
qoa :: #import "mrknlib/qoa";
vorbis :: #import "mrknlib/vorbis";
wav :: #import "mrknlib/wave";

open_recording :: (data: [] u8, open: (bytes: [] u8) -> ($Reader, string),
                   $read: (reader: *Reader, samples: [] Reader.Sample) -> s64,
                   $seek: (reader: *Reader, frame: s64) -> bool,
                   $close: (reader: *Reader)) -> Source, error: string {
    opened, invalid := open(data);
    if invalid return .{}, invalid;
    reader := New(Reader);
    reader.* = opened;
    return .{
        reader = reader,
        frame_count = opened.frame_count,
        sample_rate = opened.sample_rate,
        sample_size = size_of(Reader.Sample) * 8,
        channels = opened.channels,
        can_seek = true,
        read = (reader: *void, samples: *void, frames: s64) -> s64, bool {
            typed := cast(*Reader) reader;
            given := read(typed, .{frames * typed.channels, xx samples});
            return given, blocks.stopped_at_damage(typed, frames, given);
        },
        seek = (reader: *void, frame: s64) { seek(xx reader, frame); },
        repeat = (reader: *void) -> s64 {
            seek(xx reader, 0);
            return 0;
        },
        close = (reader: *void) {
            close(xx reader);
            free(reader);
        }
    }, "";
}
