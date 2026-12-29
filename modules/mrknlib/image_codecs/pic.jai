decode_pic :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < PIC_HEADER_SIZE return .{}, PIC_CUT_SHORT;
    width, height := big16(bytes, 92), big16(bytes, 94);
    reader := Byte_Reader.{bytes = bytes, at = PIC_HEADER_SIZE};

    packets: [MOST_PIC_PACKETS] Pic_Packet;
    packet_count, smallest_row: s64;
    has_alpha := false;
    is_chained := true;
    while is_chained {
        if packet_count == MOST_PIC_PACKETS return .{}, "The PIC data has too many channel packets.";
        is_chained = read_byte(*reader) != 0;
        bits := read_byte(*reader);
        packet := *packets[packet_count];
        packet.compression = read_byte(*reader);
        packet.channels = read_byte(*reader) & 0xf0;
        if reader.is_cut_short return .{}, PIC_CUT_SHORT;
        if bits != 8 return .{}, "Only PIC data with 8 bits per channel is supported.";
        if packet.compression > PIC_MIXED_RUNS return .{}, "The PIC data has an unknown compression.";
        if !packet.channels return .{}, "A PIC packet names no channel.";
        has_alpha = has_alpha || (packet.channels & PIC_ALPHA) != 0;
        smallest_row += smallest_pic_row(packet.*, width);
        packet_count += 1;
    }

    format := ifx has_alpha then PixelFormat.UNCOMPRESSED_R8G8B8A8 else .UNCOMPRESSED_R8G8B8;
    size, size_error := get_pixel_data_size(xx width, xx height, format);
    if size_error return .{}, size_error;
    if remaining_bytes(reader) < height * smallest_row return .{}, PIC_CUT_SHORT;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;
    image, error := blank_image(xx width, xx height, format);
    if error return .{}, error;
    memset(image.data.data, 255, size);

    pixel_size := size / (width * height);
    for y: 0..height-1 {
        row := array_view(image.data, y * width * pixel_size, width * pixel_size);
        for 0..packet_count-1 {
            row_error := read_pic_row(*reader, packets[it], row, pixel_size);
            if row_error {
                unload_image(image);
                return .{}, row_error, size;
            }
        }
    }
    return image, "", size;
}

#scope_file

#import "Basic";

PIC_HEADER_SIZE :: 104;
PIC_RAW :: 0;
PIC_RUNS :: 1;
PIC_MIXED_RUNS :: 2;
PIC_RED :: 0x80;
PIC_ALPHA :: 0x10;
MOST_PIC_PACKETS :: 10;
PIC_CUT_SHORT :: "The PIC data is cut short.";

Pic_Packet :: struct {
    compression: u8;
    channels: u8;
}

smallest_pic_row :: (packet: Pic_Packet, width: s64) -> s64 {
    value_size := 0;
    for 0..3 if packet.channels & (PIC_RED >> it) value_size += 1;
    if packet.compression == {
        case PIC_RAW;  return width * value_size;
        case PIC_RUNS; return divide_up(width, 255) * (1 + value_size);
    }
    return 1 + value_size;
}

read_pic_value :: (reader: *Byte_Reader, channels: u8, pixel: *u8) {
    for 0..3 if channels & (PIC_RED >> it) pixel[it] = read_byte(reader);
}

read_pic_row :: (reader: *Byte_Reader, packet: Pic_Packet, row: [] u8, pixel_size: s64) -> error: string {
    at := 0;
    while at < row.count {
        count := 1;
        is_run := false;
        if packet.compression != PIC_RAW {
            count = read_byte(reader);
            is_run = packet.compression == PIC_RUNS || count >= 128;
            if packet.compression == PIC_MIXED_RUNS {
                if count == 128 count = read_big16(reader);
                else count = ifx is_run then count - 127 else count + 1;
            }
        }
        if reader.is_cut_short return PIC_CUT_SHORT;
        if !count || count * pixel_size > row.count - at return "A run in the PIC data does not fit its row.";

        value: [4] u8;
        for 1..count {
            if it == 1 || !is_run read_pic_value(reader, packet.channels, value.data);
            for channel: 0..3 if packet.channels & (PIC_RED >> channel) row[at + channel] = value[channel];
            at += pixel_size;
        }
    }
    return ifx reader.is_cut_short then PIC_CUT_SHORT else "";
}
