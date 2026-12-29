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
    zeros := 0;
    while zeros < bytes.count && !bytes[zeros] zeros += 1;
    tags := array_view(bytes, zeros);
    id3_tag := array_view(tags, ape_tag_size(tags));
    return !id3_tag || (id3_tag.count == ID3_TAG_SIZE && begins_with(id3_tag, "TAG"));
}

#scope_file

#import "Basic";
String :: #import "String";

ID3_TAG_SIZE :: 128;
APE_NAME :: "APETAGEX";
APE_EDGE_SIZE :: 32;
APE_SIZE_PLACE :: 12;

ape_tag_size :: (bytes: [] u8) -> s64 {
    if bytes.count < 2 * APE_EDGE_SIZE || !begins_with(bytes, APE_NAME) return 0;
    size_after_header := size_in_ape_edge(bytes);
    size := APE_EDGE_SIZE + size_after_header;
    if size < 2 * APE_EDGE_SIZE || size > bytes.count return 0;
    footer := array_view(bytes, size - APE_EDGE_SIZE);
    if !begins_with(footer, APE_NAME) || size_in_ape_edge(footer) != size_after_header return 0;
    return size;
}

size_in_ape_edge :: (edge: [] u8) -> s64 {
    return (cast(*u32) *edge[APE_SIZE_PLACE]).*;
}

begins_with :: (bytes: [] u8, text: string) -> bool {
    return String.begins_with(cast(string) bytes, text);
}
