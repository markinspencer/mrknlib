Block :: struct (Sample: Type) {
    samples: [] Sample;
    first_frame: s64;
    frame_count: s64;
    allocator: Allocator;
}

allocate :: (block: *Block, frames: s64, channels: s64) -> bool {
    count := frames * channels;
    memory := alloc(count * size_of(block.Sample));
    if !memory return false;
    block.* = .{samples = .{count, memory}, allocator = context.allocator};
    return true;
}

release :: (block: *Block) {
    if block.samples.data free(block.samples.data, block.allocator);
    block.* = .{};
}

read :: (reader: *$Reader, samples: [] $Sample, $decode_block: (reader: *Reader) -> bool) -> frames: s64 {
    channels := cast(s64) reader.channels;
    wanted := min(samples.count / channels, reader.frame_count - reader.position);
    done := 0;
    while done < wanted {
        offset := reader.position - reader.block.first_frame;
        if offset < 0 || offset >= reader.block.frame_count {
            if !decode_block(reader) break;
            offset = reader.position - reader.block.first_frame;
        }
        count := min(wanted - done, reader.block.frame_count - offset);
        source := reader.block.samples.data + offset * channels;
        memcpy(samples.data + done * channels, source, count * channels * size_of(Sample));
        reader.position += count;
        done += count;
    }
    return done;
}

stopped_at_damage :: (reader: *$Reader, wanted_frames: s64, given_frames: s64) -> bool {
    return given_frames < wanted_frames && reader.position < reader.frame_count;
}

is_tag_or_padding :: (bytes: [] u8) -> bool {
    for TAGS if String.begins_with(cast(string) bytes, it) return true;
    for bytes if it return false;
    return true;
}

#scope_file

#import "Basic";
String :: #import "String";

TAGS :: string.["TAG", "APETAGEX"];
