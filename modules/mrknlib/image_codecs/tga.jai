decode_tga :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < TGA_HEADER_SIZE return .{}, TGA_CUT_SHORT;
    has_palette := bytes[1] == 1;
    if bytes[1] > 1 return .{}, "The TGA data has an unknown palette type.";
    kind := bytes[2] & ~TGA_RUN_LENGTH;
    is_run_length_encoded := (bytes[2] & TGA_RUN_LENGTH) != 0;
    is_indexed := kind == TGA_INDEXED;
    if (!is_indexed && kind != TGA_COLOR && kind != TGA_GRAY) || (is_indexed && !has_palette) {
        return .{}, "The TGA data has an unknown image type.";
    }
    descriptor := bytes[17];
    if descriptor & TGA_INTERLEAVED return .{}, "Interleaved TGA data is not supported.";

    palette := Tga_Palette.{first = little16(bytes, 3), count = little16(bytes, 5)};
    if !has_palette palette.count = 0;
    palette_entry_size := (cast(s64) bytes[7] + 7) / 8;
    pixel_bits := cast(s64) bytes[16];
    pixel_size := (pixel_bits + 7) / 8;
    if is_indexed && pixel_size != 1 && pixel_size != 2 return .{}, "The TGA data has an unknown index size.";

    encoding := tga_encoding(ifx is_indexed then cast(s64) bytes[7] else pixel_bits, kind == TGA_GRAY);
    if encoding == .UNKNOWN return .{}, "The TGA data has an unknown pixel size.";
    width, height := little16(bytes, 12), little16(bytes, 14);
    format := tga_format(encoding);
    size, size_error := get_pixel_data_size(xx width, xx height, format);
    if size_error return .{}, size_error;

    reader := Byte_Reader.{bytes = bytes, at = TGA_HEADER_SIZE + bytes[0]};
    palette.bytes = array_view(bytes, reader.at, palette.count * palette_entry_size);
    reader.at += palette.count * palette_entry_size;
    pixel_count := width * height;
    needed := ifx is_run_length_encoded then divide_up(pixel_count, MOST_TGA_RUN) * (1 + pixel_size) else pixel_count * pixel_size;
    if remaining_bytes(reader) < needed return .{}, TGA_CUT_SHORT;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;

    image, error := blank_image(xx width, xx height, format);
    if error return .{}, error;
    channels := size / pixel_count;
    pixel: [4] u8;
    packet_left, literals_left: s64;
    for row: 0..height-1 {
        y := ifx descriptor & TGA_TOP_ROW_FIRST then row else height - 1 - row;
        for column: 0..width-1 {
            if is_run_length_encoded && !packet_left {
                packet := read_byte(*reader);
                packet_left = 1 + (packet & 127);
                is_run := packet >= 128;
                literals_left = ifx is_run then 1 else packet_left;
            }
            if !is_run_length_encoded literals_left = 1;
            if literals_left {
                if is_indexed {
                    found := look_up_tga_color(*reader, pixel_size, palette, encoding, *pixel);
                    if !found {
                        unload_image(image);
                        return .{}, "A TGA pixel is outside the palette or the data is cut short.", size;
                    }
                } else {
                    read_tga_color(*reader, encoding, *pixel);
                }
                literals_left -= 1;
            }
            packet_left -= 1;
            x := ifx descriptor & TGA_RIGHT_COLUMN_FIRST then width - 1 - column else column;
            memcpy(image.data.data + (y * width + x) * channels, pixel.data, channels);
        }
        if reader.is_cut_short || (row == height - 1 && is_run_length_encoded && packet_left) {
            unload_image(image);
            return .{}, ifx reader.is_cut_short then TGA_CUT_SHORT else "The last TGA run is longer than the image.", size;
        }
    }
    return image, "", size;
}

encode_tga :: (image: Image) -> [] u8, error: string {
    if image.width > MOST_TGA_EDGE || image.height > MOST_TGA_EDGE {
        return .[], "A TGA image can have at most 65535 pixels on each edge.";
    }
    has_alpha := image.format == .UNCOMPRESSED_GRAY_ALPHA || image.format == .UNCOMPRESSED_R8G8B8A8;
    is_gray := image.format == .UNCOMPRESSED_GRAYSCALE || image.format == .UNCOMPRESSED_GRAY_ALPHA;
    channels := image.data.count / (cast(s64) image.width * image.height);

    bytes := allocate_bytes(TGA_HEADER_SIZE + image.data.count);
    if !bytes return .[], OUT_OF_MEMORY;
    memset(bytes.data, 0, TGA_HEADER_SIZE);
    bytes[2] = cast(u8) ifx is_gray then TGA_GRAY else TGA_COLOR;
    put_little16(bytes, 12, image.width);
    put_little16(bytes, 14, image.height);
    bytes[16] = cast(u8) (channels * 8);
    bytes[17] = cast(u8) (TGA_TOP_ROW_FIRST | ifx has_alpha then 8 else 0);

    pixels := array_view(bytes, TGA_HEADER_SIZE);
    memcpy(pixels.data, image.data.data, pixels.count);
    if !is_gray swap_red_and_blue(pixels, channels);
    return bytes, "";
}

swap_red_and_blue :: (pixels: [] u8, channels: s64) {
    at := 0;
    while at < pixels.count {
        pixels[at], pixels[at + 2] = pixels[at + 2], pixels[at];
        at += channels;
    }
}

#scope_file

#import "Basic";

TGA_HEADER_SIZE :: 18;
TGA_INDEXED :: 1;
TGA_COLOR :: 2;
TGA_GRAY :: 3;
TGA_RUN_LENGTH :: 8;
TGA_RIGHT_COLUMN_FIRST :: 0x10;
TGA_TOP_ROW_FIRST :: 0x20;
TGA_INTERLEAVED :: 0xc0;
MOST_TGA_EDGE :: 65535;
MOST_TGA_RUN :: 128;
TGA_CUT_SHORT :: "The TGA data is cut short.";

Tga_Encoding :: enum {
    UNKNOWN;
    GRAY;
    GRAY_ALPHA;
    COLOR_555;
    COLOR;
    COLOR_ALPHA;
}

Tga_Palette :: struct {
    bytes: [] u8;
    first: s64;
    count: s64;
}

tga_encoding :: (bits: s64, is_gray: bool) -> Tga_Encoding {
    if is_gray {
        if bits == {
            case 8;  return .GRAY;
            case 16; return .GRAY_ALPHA;
        }
        return .UNKNOWN;
    }
    if bits == {
        case 8;  return .GRAY;
        case 15; return .COLOR_555;
        case 16; return .COLOR_555;
        case 24; return .COLOR;
        case 32; return .COLOR_ALPHA;
    }
    return .UNKNOWN;
}

tga_format :: (encoding: Tga_Encoding) -> PixelFormat {
    if encoding == {
        case .GRAY;        return .UNCOMPRESSED_GRAYSCALE;
        case .GRAY_ALPHA;  return .UNCOMPRESSED_GRAY_ALPHA;
        case .COLOR_ALPHA; return .UNCOMPRESSED_R8G8B8A8;
    }
    return .UNCOMPRESSED_R8G8B8;
}

read_tga_color :: (reader: *Byte_Reader, encoding: Tga_Encoding, pixel: *[4] u8) {
    if encoding == {
        case .GRAY;
            pixel.*[0] = read_byte(reader);
        case .GRAY_ALPHA;
            pixel.*[0] = read_byte(reader);
            pixel.*[1] = read_byte(reader);
        case .COLOR_555;
            packed := read_little16(reader);
            for 0..2 pixel.*[it] = cast(u8) (((packed >> (10 - 5 * it)) & 31) * 255 / 31);
        case;
            pixel.*[2] = read_byte(reader);
            pixel.*[1] = read_byte(reader);
            pixel.*[0] = read_byte(reader);
            if encoding == .COLOR_ALPHA pixel.*[3] = read_byte(reader);
    }
}

look_up_tga_color :: (reader: *Byte_Reader, index_size: s64, palette: Tga_Palette, encoding: Tga_Encoding, pixel: *[4] u8) -> bool {
    index := (ifx index_size == 1 then cast(s64) read_byte(reader) else read_little16(reader)) - palette.first;
    if reader.is_cut_short || index < 0 || index >= palette.count return false;
    entry := Byte_Reader.{bytes = palette.bytes, at = index * palette.bytes.count / palette.count};
    read_tga_color(*entry, encoding, pixel);
    return true;
}
