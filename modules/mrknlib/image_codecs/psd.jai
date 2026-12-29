decode_psd :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < PSD_HEADER_SIZE return .{}, PSD_CUT_SHORT;
    if big16(bytes, 4) != 1 return .{}, "Only version 1 of the PSD format is supported.";
    channel_count := big16(bytes, 12);
    height, width := big32(bytes, 14), big32(bytes, 18);
    depth := big16(bytes, 22);
    if !channel_count || channel_count > MOST_PSD_CHANNELS return .{}, "The PSD data has an unknown channel count.";
    if depth != 8 && depth != 16 return .{}, "Only PSD data with 8 or 16 bits per channel is supported.";
    if big16(bytes, 24) != PSD_RGB return .{}, "Only PSD data in RGB mode is supported.";
    if width > MOST_PSD_EDGE || height > MOST_PSD_EDGE return .{}, "A PSD image can have at most 30000 pixels on each edge.";
    size, size_error := get_pixel_data_size(xx width, xx height, PixelFormat.UNCOMPRESSED_R8G8B8A8);
    if size_error return .{}, size_error;

    reader := Byte_Reader.{bytes = bytes, at = PSD_HEADER_SIZE};
    for 1..PSD_SECTIONS_BEFORE_PIXELS {
        section_size := read_big32(*reader);
        reader.at += section_size;
    }
    compression := read_big16(*reader);
    if reader.is_cut_short return .{}, PSD_CUT_SHORT;
    if compression > 1 return .{}, "The PSD data has an unknown compression.";
    is_packed := compression == 1;
    row_size := width * depth / 8;
    row_count := height * channel_count;
    pixels_size := row_count * row_size;
    if is_packed {
        if remaining_bytes(reader) < row_count * 2 return .{}, PSD_CUT_SHORT;
        pixels_size = 0;
        for 1..row_count pixels_size += read_big16(*reader);
        if pixels_size < row_count * 2 * divide_up(row_size, MOST_PSD_RUN) return .{}, PSD_CUT_SHORT;
    }
    if remaining_bytes(reader) < pixels_size return .{}, PSD_CUT_SHORT;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;
    stored_channels := min(channel_count, 4);

    row := allocate_bytes(row_size);
    if !row return .{}, OUT_OF_MEMORY;
    defer free(row.data);
    image, error := blank_image(xx width, xx height, PixelFormat.UNCOMPRESSED_R8G8B8A8);
    if error return .{}, error;
    for channel: 0..stored_channels-1 for y: 0..height-1 {
        row_error := ifx is_packed then unpack_psd_row(*reader, row) else read_psd_row(*reader, row);
        if row_error {
            unload_image(image);
            return .{}, row_error, size;
        }
        target := image.data.data + y * width * 4 + channel;
        for x: 0..width-1 target[x * 4] = row[x * depth / 8];
    }
    if stored_channels == 4 {
        remove_white_matte(image.data);
    } else {
        for 0..width*height-1 image.data[it * 4 + 3] = 255;
    }
    return image, "", size;
}

#scope_file

#import "Basic";
#import "Math";

PSD_HEADER_SIZE :: 26;
PSD_RGB :: 3;
PSD_SECTIONS_BEFORE_PIXELS :: 3;
MOST_PSD_CHANNELS :: 56;
MOST_PSD_EDGE :: 30000;
MOST_PSD_RUN :: 128;
PSD_CUT_SHORT :: "The PSD data is cut short.";

read_psd_row :: (reader: *Byte_Reader, row: [] u8) -> error: string {
    if remaining_bytes(reader.*) < row.count return PSD_CUT_SHORT;
    memcpy(row.data, reader.bytes.data + reader.at, row.count);
    reader.at += row.count;
    return "";
}

unpack_psd_row :: (reader: *Byte_Reader, row: [] u8) -> error: string {
    NOTHING :: 128;
    at := 0;
    while at < row.count {
        packet := cast(s64) read_byte(reader);
        if packet == NOTHING continue;
        is_run := packet > NOTHING;
        count := ifx is_run then 257 - packet else packet + 1;
        if reader.is_cut_short return PSD_CUT_SHORT;
        if count > row.count - at return "A run in the PSD data does not fit its row.";
        value := ifx is_run then read_byte(reader) else 0;
        for 1..count {
            row[at] = ifx is_run then value else read_byte(reader);
            at += 1;
        }
    }
    return ifx reader.is_cut_short then PSD_CUT_SHORT else "";
}

remove_white_matte :: (pixels: [] u8) {
    at := 0;
    while at < pixels.count {
        alpha := cast(s64) pixels[at + 3];
        is_blended := alpha > 0 && alpha < 255;
        if is_blended for channel: 0..2 {
            above_white := max(pixels[at + channel] + alpha - 255, 0);
            pixels[at + channel] = cast(u8) ((above_white * 255 + alpha / 2) / alpha);
        }
        at += 4;
    }
}
