#load "bits.jai";
#load "decoder.jai";
#load "frames.jai";
#load "headers.jai";
#load "huffman_tables.jai";
#load "hybrid.jai";
#load "places.jai";
#load "scale_factors.jai";
#load "side_info.jai";
#load "spectrum.jai";
#load "stereo.jai";
#load "subbands.jai";
#load "synthesis.jai";
#load "tags.jai";

Reader :: struct {
    Sample :: float32;
    frame_count: s64;
    channels, sample_rate: s32;
    position: s64;

    delay: s64;
    data: [] u8;
    next: Stream;
    decoder: *Decoder;
    block: blocks.Block(Sample);
}

open :: (bytes: [] u8) -> Reader, error: string {
    data, cut_short := without_tags(bytes);
    if cut_short return .{}, "The MP3 data ends inside of its ID3 tag.";
    first, found := first_sounding_frame(data);
    if !found return .{}, "The data has no MP3 frames.";

    info := read_info(first);
    if info.found data = array_view(data, first.end);
    reader := Reader.{
        channels = cast(s32) channels_of(first.header),
        sample_rate = cast(s32) sample_rate_of(first.header),
        delay = info.delay,
        data = data,
        decoder = new_decoder()
    };
    if !reader.decoder || !blocks.allocate(*reader.block, MOST_FRAMES, reader.channels) {
        close(*reader);
        return .{}, "There is not enough memory for the MP3 data.";
    }
    raw_count := mark_places(*reader.decoder.places, data);
    if info.end raw_count = min(raw_count, info.end);
    reader.frame_count = raw_count - reader.delay;
    if reader.frame_count <= 0 {
        close(*reader);
        return .{}, "The MP3 data has no samples.";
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
    if reader.decoder free(reader.decoder, reader.decoder.allocator);
    blocks.release(*reader.block);
    reader.* = .{};
}

#scope_module

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";

MOST_CHANNELS :: 2;
MOST_FRAMES :: 1152;
