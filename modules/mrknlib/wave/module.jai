#load "adpcm.jai";
#load "chunks.jai";
#load "encodings.jai";
#load "paths.jai";

Reader :: struct {
    Sample :: s16;
    frame_count: s64;
    channels, sample_rate: s32;
    position: s64;

    encoding: Encoding;
    sample_size: s64;
    data: [] u8;
    block_size: s64;
    block: blocks.Block(Sample);
}

open :: (bytes: [] u8) -> Reader, error: string {
    format, data, error := find_samples(bytes);
    if error return .{}, error;
    invalid := check_format(format);
    if invalid return .{}, invalid;

    reader := Reader.{
        channels = xx format.channels,
        sample_rate = xx format.sample_rate,
        encoding = format.encoding,
        sample_size = format.sample_size,
        data = data
    };
    if is_adpcm(format.encoding) {
        reader.block_size = format.block_size;
        reader.frame_count = frames_in_blocks(format.encoding, data.count, format.block_size, format.channels);
    } else {
        reader.frame_count = data.count / (format.channels * format.sample_size);
    }
    if !reader.frame_count return .{}, "The WAV data has no samples.";
    if !is_adpcm(format.encoding) return reader, "";

    most_frames := frames_in(format.encoding, format.block_size, format.channels);
    if !blocks.allocate(*reader.block, most_frames, format.channels) return .{}, "There is not enough memory for the WAV data.";
    return reader, "";
}

read :: (reader: *Reader, samples: [] Reader.Sample) -> frames: s64 {
    if is_adpcm(reader.encoding) return blocks.read(reader, samples, decode_block);

    frames := min(samples.count / reader.channels, reader.frame_count - reader.position);
    frame_size := reader.channels * reader.sample_size;
    convert(reader.encoding, reader.sample_size, reader.data.data + reader.position * frame_size,
        array_view(samples, 0, frames * reader.channels));
    reader.position += frames;
    return frames;
}

seek :: (reader: *Reader, frame: s64) -> bool {
    if frame < 0 || frame > reader.frame_count return false;
    reader.position = frame;
    return true;
}

close :: (reader: *Reader) {
    blocks.release(*reader.block);
    reader.* = .{};
}

#scope_module

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";
