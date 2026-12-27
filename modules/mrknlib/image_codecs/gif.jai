decode_gif_image :: (bytes: [] u8) -> Image, error: string {
    layout, unreadable := read_gif_layout(bytes);
    if unreadable return .{}, unreadable;
    image, error := decode_gif_frames(array_view(bytes, 0, layout.first_frame_end), layout, 1);
    return image, error;
}

decode_gif_animation :: (bytes: [] u8, delays: *[..] float32) -> Image, frames: s32, error: string {
    layout, unreadable := read_gif_layout(bytes);
    if unreadable return .{}, 0, unreadable;
    if layout.frame_count * layout.frame_size > MAX_ANIMATION_BYTES {
        return .{}, 0, tprint("The frames of an animation can hold at most % bytes.", MAX_ANIMATION_BYTES);
    }
    image, error := decode_gif_frames(bytes, layout, layout.frame_count, delays);
    if error return .{}, 0, error;
    return image, xx (image.data.count / layout.frame_size), "";
}

#scope_file

#import "Basic";
#import "Math";
Codec :: #import "Extensions/Image";

MAX_ANIMATION_BYTES :: 0x7fff_ffff;
GIF_HEADER_SIZE :: 13;
GIF_FRAME_HEADER_SIZE :: 9;
GIF_EXTENSION :: 0x21;
GIF_FRAME :: 0x2c;
GIF_END :: 0x3b;
MOST_GIF_PIXELS_PER_BYTE :: 4096 * 8 / 3;
MOST_BYTES_PER_LISTED_FRAME :: 512;
GIF_CUT_SHORT :: "The GIF data is cut short.";

Gif_Layout :: struct {
    frame_size: s64;
    frame_count: s64;
    largest_frame: s64;
    first_frame_end: s64;
}

palette_size :: (flags: u8) -> s64 {
    has_palette := flags & 0x80;
    return ifx has_palette then 3 * (2 << (flags & 7)) else 0;
}

end_of_blocks :: (bytes: [] u8, start: s64) -> s64, found: bool {
    at := start;
    while at < bytes.count {
        size := cast(s64) bytes[at];
        at += 1 + size;
        if !size return at, true;
    }
    return at, false;
}

read_gif_layout :: (bytes: [] u8) -> Gif_Layout, error: string {
    if bytes.count < GIF_HEADER_SIZE return .{}, GIF_CUT_SHORT;
    layout: Gif_Layout;
    size, size_error := get_pixel_data_size(xx little16(bytes, 6), xx little16(bytes, 8), PixelFormat.UNCOMPRESSED_R8G8B8A8);
    if size_error return .{}, size_error;
    layout.frame_size = size;

    at := GIF_HEADER_SIZE + palette_size(bytes[10]);
    while at < bytes.count {
        block := bytes[at];
        at += 1;
        if block == GIF_END {
            if !layout.frame_count return .{}, "The GIF data has no frames.";
            return layout, "";
        }
        if block == GIF_EXTENSION {
            after, complete := end_of_blocks(bytes, at + 1);
            if !complete return .{}, GIF_CUT_SHORT;
            at = after;
            continue;
        }
        if block != GIF_FRAME return .{}, "The GIF data has an unknown block.";
        if at + GIF_FRAME_HEADER_SIZE > bytes.count return .{}, GIF_CUT_SHORT;

        pixel_count := little16(bytes, at + 4) * little16(bytes, at + 6);
        pixels_start := at + GIF_FRAME_HEADER_SIZE + palette_size(bytes[at + 8]) + 1;
        pixels_end, complete := end_of_blocks(bytes, pixels_start);
        if !complete return .{}, GIF_CUT_SHORT;
        if pixel_count > (pixels_end - pixels_start) * MOST_GIF_PIXELS_PER_BYTE {
            return .{}, "The GIF data is too short for the size of a frame.";
        }
        at = pixels_end;
        layout.frame_count += 1;
        layout.largest_frame = max(layout.largest_frame, pixel_count);
        if layout.frame_count == 1 layout.first_frame_end = at;
    }
    return .{}, GIF_CUT_SHORT;
}

decode_gif_frames :: (bytes: [] u8, layout: Gif_Layout, frame_count: s64, delays: *[..] float32 = null) -> Image, error: string {
    data := allocate_bytes(frame_count * layout.frame_size);
    if !data return .{}, OUT_OF_MEMORY;
    frame_lists := frame_count * MOST_BYTES_PER_LISTED_FRAME;
    working_memory := (frame_count + 2) * layout.frame_size + layout.largest_frame + frame_lists;
    if !has_memory(working_memory + SMALL_ALLOCATIONS) {
        array_free(data);
        return .{}, OUT_OF_MEMORY;
    }

    limits := Codec.Gif_Limits.{max_frames = frame_count, max_bytes = S64_MAX, max_pixels = S64_MAX};
    animation, failure := Codec.decode_gif(bytes, limits);
    if failure.kind != .NONE {
        array_free(data);
        return .{}, tprint("Could not decode the GIF data: %.", failure.message);
    }
    defer array_free(animation.frames);

    decoded := animation.frames.count;
    width, height := animation.frames[0].image.width, animation.frames[0].image.height;
    if delays array_resize(delays, decoded);
    for * animation.frames {
        memcpy(data.data + it_index * layout.frame_size, it.image.pixels.data, layout.frame_size);
        Codec.free(*it.image);
        if delays delays.*[it_index] = it.delay_ms / 1000.0;
    }
    return .{
        data = array_view(data, 0, decoded * layout.frame_size),
        width = width,
        height = height,
        format = .UNCOMPRESSED_R8G8B8A8,
        allocator = context.allocator
    }, "";
}
