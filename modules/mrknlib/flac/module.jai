#load "bits.jai";
#load "checksums.jai";
#load "frames.jai";
#load "headers.jai";
#load "places.jai";
#load "prediction.jai";
#load "residuals.jai";
#load "samples.jai";

Reader :: struct {
    Sample :: s16;
    frame_count: s64;
    channels, sample_rate: s32;
    position: s64;

    sample_bits: s64;
    most_frames: s64;
    numbers_blocks: bool;
    data: [] u8;
    next: Place;
    planes: blocks.Block(s32);
    block: blocks.Block(Sample);
}

open :: (bytes: [] u8) -> Reader, error: string {
    reader, error := read_stream_info(bytes);
    if error return .{}, error;
    if !allocate_blocks(*reader) {
        close(*reader);
        return .{}, "There is not enough memory for the FLAC data.";
    }
    if !reader.frame_count reader.frame_count = count_frames(*reader);
    if !reader.frame_count {
        close(*reader);
        return .{}, "The FLAC data has no samples.";
    }
    return reader, "";
}

read :: (reader: *Reader, samples: [] Reader.Sample) -> frames: s64 {
    return blocks.read(reader, samples, decode_block);
}

seek :: (reader: *Reader, frame: s64) -> bool {
    if frame < 0 || frame > reader.frame_count return false;
    reader.position = frame;
    return true;
}

close :: (reader: *Reader) {
    blocks.release(*reader.planes);
    blocks.release(*reader.block);
    reader.* = .{};
}

#scope_module

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";

MOST_CHANNELS :: 8;
MOST_ORDER :: 32;

allocate_blocks :: (reader: *Reader) -> bool {
    return blocks.allocate(*reader.planes, MOST_ORDER + reader.most_frames, reader.channels) &&
           blocks.allocate(*reader.block, reader.most_frames, reader.channels);
}
