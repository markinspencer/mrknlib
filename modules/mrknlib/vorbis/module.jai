#load "bits.jai";
#load "checksums.jai";
#load "codebooks.jai";
#load "decoder.jai";
#load "floors.jai";
#load "headers.jai";
#load "laps.jai";
#load "levels.jai";
#load "line_floors.jai";
#load "lsp_floors.jai";
#load "memory.jai";
#load "packets.jai";
#load "pages.jai";
#load "places.jai";
#load "residues.jai";
#load "setup.jai";
#load "streams.jai";
#load "transform.jai";

Reader :: struct {
    Sample :: s16;
    frame_count: s64;
    channels, sample_rate: s32;
    position: s64;

    memory: Memory;
    stream: Stream;
    setup: Setup;
    decoder: Decoder;
    first: Cursor;
    start: s64;
    last_page: s64;
    next: Place;
    block: blocks.Block(Sample);
}

open :: (bytes: [] u8) -> Reader, error: string {
    stream, unsuitable := choose_stream(bytes);
    if unsuitable return .{}, unsuitable;
    reader := Reader.{stream = stream, memory = new_memory(MOST_MEMORY)};
    error := prepare(*reader);
    if error {
        close(*reader);
        return .{}, error;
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
    release(*reader.memory);
    reader.* = .{};
}

#scope_module

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";

MOST_MEMORY :: 16 * 1024 * 1024;

prepare :: (reader: *Reader) -> error: string {
    NO_MEMORY :: "There is not enough memory for the Vorbis data or it needs more than 16 MiB.";
    valid := read_headers(reader);
    if reader.memory.ran_out return NO_MEMORY;
    if !valid return "The Vorbis headers are damaged.";
    if !prepare_decoder(reader) return NO_MEMORY;
    if !measure(reader) return "The Vorbis data has no samples.";
    return "";
}
