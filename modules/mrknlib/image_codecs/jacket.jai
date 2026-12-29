decode_png :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    return decode(bytes, .PNG, most_bytes);
}

decode_jpeg :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    _, reaches_end, scan_count := find_jpeg_segment(bytes, JPEG_END, JPEG_END);
    if !reaches_end return .{}, "The JPEG data is cut short.";
    if scan_count > MOST_JPEG_SCANS return .{}, tprint("A JPEG can have at most % scans.", MOST_JPEG_SCANS);
    rounds := divide_up(max(scan_count, 1), MOST_ORDINARY_JPEG_SCANS);
    image, error, pixel_bytes := decode(bytes, .JPEG, most_bytes / rounds);
    return image, error, pixel_bytes * rounds;
}

decode_qoi :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    return decode(bytes, .QOI, most_bytes);
}

decode_pnm :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    return decode(bytes, .PNM, most_bytes);
}

decode_bmp :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < BMP_HEADERS_SIZE || little32(bytes, 14) == BMP_CORE_HEADER_SIZE return decode(bytes, .BMP, most_bytes);

    bits_per_pixel := little16(bytes, 28);
    compression := little32(bytes, 30);
    run_length_encoded := compression == 1 || compression == 2;
    if run_length_encoded return .{}, "Run-length encoded BMP data is not supported.";
    has_fourth_byte := bits_per_pixel == 32 && compression == 0;
    return decode(bytes, .BMP, most_bytes, add_alpha = has_fourth_byte);
}

encode_png :: (image: Image) -> [] u8, error: string {
    return encode(image, .PNG);
}

encode_bmp :: (image: Image) -> [] u8, error: string {
    return encode(image, .BMP);
}

encode_qoi :: (image: Image) -> [] u8, error: string {
    return encode(image, .QOI);
}

#scope_file

#import "Basic";
Codec :: #import "Extensions/Image";

ANY_SIZE :: 0x7fff_ffff;
BMP_HEADERS_SIZE :: 14 + 40;
BMP_CORE_HEADER_SIZE :: 12;
PNG_HEADER_END :: 33;
JPEG_FIRST_FRAME :: 0xc0;
JPEG_PROGRESSIVE_FRAME :: 0xc2;
JPEG_END :: 0xd9;
JPEG_SCAN :: 0xda;
MOST_ORDINARY_JPEG_SCANS :: 24;
MOST_JPEG_SCANS :: 100;
MOST_INFLATED_BYTES_PER_BYTE :: 1032;
MOST_JPEG_PIXELS_PER_BYTE :: 1024;
MOST_QOI_PIXELS_PER_BYTE :: 62;

decode :: (bytes: [] u8, file_format: Codec.Image_File_Format, most_bytes: s64, add_alpha := false) -> Image, error: string, decoded_bytes: s64 = 0 {
    options := Codec.Decode_Options.{format = file_format, max_pixels = ANY_SIZE};
    info, header_failure := Codec.read_image_info(bytes, options);
    if header_failure.kind != .NONE return .{}, describe(file_format, header_failure);
    size, size_error := get_pixel_data_size(info.width, info.height, decoded_format(bytes, info));
    if size_error return .{}, size_error;
    if bytes.count < fewest_bytes(bytes, info) {
        return .{}, tprint("The % data is too short for the size of the image.", file_format);
    }
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;
    if !has_memory(size + working_memory(bytes, info) + SMALL_ALLOCATIONS) return .{}, OUT_OF_MEMORY;

    picture: Codec.Image;
    failure: Codec.Image_Error;
    if add_alpha {
        picture, failure = Codec.decode_image_as(bytes, .RGBA8, options);
    } else {
        picture, failure = Codec.decode_image(bytes, options);
    }
    if failure.kind != .NONE return .{}, describe(file_format, failure), size;
    return .{
        width = picture.width,
        height = picture.height,
        format = library_format(picture.format),
        data = picture.pixels,
        allocator = context.allocator
    }, "", size;
}

fewest_bytes :: (bytes: [] u8, info: Codec.Image_Info) -> s64 {
    pixel_count := cast(s64) info.width * info.height;
    if info.format == {
        case .PNG;  return info.height * png_row_size(bytes, info) / MOST_INFLATED_BYTES_PER_BYTE;
        case .JPEG; return pixel_count / MOST_JPEG_PIXELS_PER_BYTE;
        case .QOI;  return pixel_count / MOST_QOI_PIXELS_PER_BYTE;
        case .BMP;  return pixel_count * bmp_bits_per_pixel(bytes) / 8;
    }
    return pixel_count * info.channels;
}

working_memory :: (bytes: [] u8, info: Codec.Image_Info) -> s64 {
    width, height := cast(s64) info.width, cast(s64) info.height;
    if info.format == {
        case .PNG;
            MOST_EXTRA_BYTES_PER_INTERLACED_ROW :: 3;
            MOST_BYTES_PER_PIXEL :: 4;
            MOST_CHUNK_LIST_BYTES_PER_BYTE :: 4;
            row_size := png_row_size(bytes, info);
            unfiltered := height * (row_size + MOST_EXTRA_BYTES_PER_INTERLACED_ROW);
            chunks := bytes.count * MOST_CHUNK_LIST_BYTES_PER_BYTE;
            return chunks + unfiltered + row_size + width * MOST_BYTES_PER_PIXEL;
        case .JPEG;
            return jpeg_working_memory(bytes, info);
        case .BMP;
            BYTES_PER_PIXEL_BEFORE_ALPHA :: 3;
            return BYTES_PER_PIXEL_BEFORE_ALPHA * width * height;
    }
    return 0;
}

jpeg_working_memory :: (bytes: [] u8, info: Codec.Image_Info) -> s64 {
    FIRST_COMPONENT :: 8;
    COMPONENT_SIZE :: 3;
    BLOCK_WIDTH :: 8;
    segment := find_jpeg_segment(bytes, JPEG_FIRST_FRAME, JPEG_PROGRESSIVE_FRAME);
    most_across, most_down, unit_samples := 1;
    if info.channels > 1 {
        unit_samples = 0;
        for 0..info.channels - 1 {
            sampling := cast(s64) bytes[segment + FIRST_COMPONENT + it * COMPONENT_SIZE + 1];
            across, down := sampling >> 4, sampling & 15;
            most_across, most_down = max(most_across, across), max(most_down, down);
            unit_samples += across * down;
        }
    }
    units := divide_up(info.width, BLOCK_WIDTH * most_across) * divide_up(info.height, BLOCK_WIDTH * most_down);
    has_coefficients := bytes[segment - 1] == JPEG_PROGRESSIVE_FRAME;
    bytes_per_sample := ifx has_coefficients then 3 else 1;
    return units * unit_samples * BLOCK_WIDTH * BLOCK_WIDTH * bytes_per_sample;
}

png_row_size :: (bytes: [] u8, info: Codec.Image_Info) -> s64 {
    BIT_DEPTH :: 24;
    FILTER_SIZE :: 1;
    return FILTER_SIZE + (cast(s64) info.width * info.channels * bytes[BIT_DEPTH] + 7) / 8;
}

bmp_bits_per_pixel :: (bytes: [] u8) -> s64 {
    has_core_header := little32(bytes, 14) == BMP_CORE_HEADER_SIZE;
    return little16(bytes, ifx has_core_header then 24 else 28);
}

encode :: (image: Image, file_format: Codec.Image_File_Format) -> [] u8, error: string {
    size := image.data.count;
    pixel_count := cast(s64) image.width * image.height;
    working_memory := ifx file_format == .PNG then 5 * size + image.height else size + 10 * pixel_count;
    if !has_memory(working_memory + SMALL_ALLOCATIONS) return .[], OUT_OF_MEMORY;

    picture := Codec.Image.{image.width, image.height, codec_format(image.format), image.data};
    bytes, failure := Codec.encode_image(picture, file_format);
    if failure.kind != .NONE return .[], tprint("Could not encode % data: %.", file_format, failure.message);
    if !bytes return .[], tprint("The image is too large for a % file.", file_format);
    return bytes, "";
}

describe :: (file_format: Codec.Image_File_Format, failure: Codec.Image_Error) -> string {
    return tprint("Could not decode the % data: %.", file_format, failure.message);
}

library_format :: (format: Codec.Pixel_Format) -> PixelFormat {
    if format == {
        case .GRAY8;       return .UNCOMPRESSED_GRAYSCALE;
        case .GRAY_ALPHA8; return .UNCOMPRESSED_GRAY_ALPHA;
        case .RGB8;        return .UNCOMPRESSED_R8G8B8;
    }
    return .UNCOMPRESSED_R8G8B8A8;
}

codec_format :: (format: PixelFormat) -> Codec.Pixel_Format {
    if format == {
        case .UNCOMPRESSED_GRAYSCALE;  return .GRAY8;
        case .UNCOMPRESSED_GRAY_ALPHA; return .GRAY_ALPHA8;
        case .UNCOMPRESSED_R8G8B8;     return .RGB8;
    }
    return .RGBA8;
}

decoded_format :: (bytes: [] u8, info: Codec.Image_Info) -> PixelFormat {
    if info.format == .PNG return png_format(bytes);
    if info.channels == 1 return .UNCOMPRESSED_GRAYSCALE;
    return ifx info.channels == 4 && info.format != .JPEG then PixelFormat.UNCOMPRESSED_R8G8B8A8 else .UNCOMPRESSED_R8G8B8;
}

png_format :: (bytes: [] u8) -> PixelFormat {
    color_type := bytes[25];
    if color_type == {
        case 0; return ifx png_has_transparency(bytes) then PixelFormat.UNCOMPRESSED_GRAY_ALPHA else .UNCOMPRESSED_GRAYSCALE;
        case 4; return .UNCOMPRESSED_GRAY_ALPHA;
        case 6; return .UNCOMPRESSED_R8G8B8A8;
    }
    return ifx png_has_transparency(bytes) then PixelFormat.UNCOMPRESSED_R8G8B8A8 else .UNCOMPRESSED_R8G8B8;
}

png_has_transparency :: (bytes: [] u8) -> bool {
    at := PNG_HEADER_END;
    while at + 8 <= bytes.count {
        if memcmp(bytes.data + at + 4, "tRNS".data, 4) == 0 return true;
        at += 12 + big32(bytes, at);
    }
    return false;
}

find_jpeg_segment :: (bytes: [] u8, first_marker: u8, last_marker: u8) -> s64, found: bool, scans_before: s64 = 0 {
    at := 2;
    scans := 0;
    while true {
        while at < bytes.count && bytes[at] != 0xff at += 1;
        while at < bytes.count && bytes[at] == 0xff at += 1;
        if at >= bytes.count return 0, false;

        marker := bytes[at];
        at += 1;
        if marker >= first_marker && marker <= last_marker return at, true, scans;
        stands_alone := marker <= 1 || (marker >= 0xd0 && marker <= JPEG_END);
        if stands_alone continue;
        if marker == JPEG_SCAN scans += 1;
        if at + 2 > bytes.count return 0, false;
        at += big16(bytes, at);
    }
    return 0, false;
}
