#load "decode.jai";
#load "encode.jai";
#load "prediction.jai";

Reader :: struct {
    Sample :: s16;
    frame_count: s64;
    channels, sample_rate: s32;
    position: s64;

    data: [] u8;
    block: blocks.Block(Sample);
}

open :: (bytes: [] u8) -> Reader, error: string {
    if bytes.count < FILE_HEADER_SIZE || read_big64(bytes.data) >> 32 != MAGIC return .{}, "The data does not start like a QOA file.";
    if bytes.count < FILE_HEADER_SIZE + BLOCK_HEADER_SIZE return .{}, CUT_SHORT;
    data := array_view(bytes, FILE_HEADER_SIZE);
    first_block := read_big64(data.data);
    reader := Reader.{
        frame_count = cast(s64) (read_big64(bytes.data) & 0xffff_ffff),
        channels = cast(s32) (first_block >> 56),
        sample_rate = cast(s32) ((first_block >> 32) & MOST_SAMPLE_RATE),
        data = data
    };
    if !reader.frame_count return .{}, "The QOA data does not say how many samples it has.";
    if !reader.channels || reader.channels > MOST_CHANNELS {
        return .{}, tprint("The QOA data has % channels. It can have 1 to %.", reader.channels, MOST_CHANNELS);
    }
    if !reader.sample_rate return .{}, "The QOA data has no sample rate.";
    size := size_of_blocks(reader.frame_count, reader.channels);
    if data.count < size return .{}, CUT_SHORT;
    if !block_at(reader, reader.frame_count - 1) || !blocks.is_tag_or_padding(array_view(data, size)) {
        return .{}, tprint("The QOA data does not end after % frames.", reader.frame_count);
    }
    if !blocks.allocate(*reader.block, FRAMES_PER_BLOCK, reader.channels) return .{}, "There is not enough memory for the QOA data.";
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
    blocks.release(*reader.block);
    reader.* = .{};
}

#scope_module

#import "Basic";
blocks :: #import "mrknlib/sound_blocks";

MAGIC :: 0x716f6166;
MOST_CHANNELS :: 8;
MOST_SAMPLE_RATE :: 0xff_ffff;
FRAMES_PER_SLICE :: 20;
SLICES_PER_BLOCK :: 256;
FRAMES_PER_BLOCK :: FRAMES_PER_SLICE * SLICES_PER_BLOCK;
SLICE_SIZE :: 8;
FILE_HEADER_SIZE :: 8;
BLOCK_HEADER_SIZE :: 8;
STATE_SIZE :: 16;
CUT_SHORT :: "The QOA data is cut short.";

size_of_blocks :: (frames: s64, channels: s64) -> s64 {
    block_count := (frames + FRAMES_PER_BLOCK - 1) / FRAMES_PER_BLOCK;
    slice_count := (frames + FRAMES_PER_SLICE - 1) / FRAMES_PER_SLICE;
    return block_count * (BLOCK_HEADER_SIZE + STATE_SIZE * channels) + slice_count * SLICE_SIZE * channels;
}

block_header :: (channels: s64, sample_rate: s64, frames: s64) -> u64 {
    return cast(u64) ((channels << 56) | (sample_rate << 32) | (frames << 16) | size_of_blocks(frames, channels));
}

read_big64 :: inline (bytes: *u8) -> u64 {
    return byte_swap((cast(*u64) bytes).*);
}

#scope_file

#import "Bit_Operations";
