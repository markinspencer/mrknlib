decode_png :: (bytes: [] u8) -> Image, error: string {
    return decode(bytes, .PNG);
}

decode_jpeg :: (bytes: [] u8) -> Image, error: string {
    if !jpeg_reaches_end(bytes) return .{}, "The JPEG data is cut short.";
    info := Codec.read_image_info(bytes, .{format = .JPEG, max_pixels = ANY_SIZE});
    if cast(s64) info.width * info.height > bytes.count * MOST_JPEG_PIXELS_PER_BYTE {
        return .{}, "The JPEG data is too short for the size of the image.";
    }
    return decode(bytes, .JPEG);
}

decode_qoi :: (bytes: [] u8) -> Image, error: string {
    return decode(bytes, .QOI);
}

decode_pnm :: (bytes: [] u8) -> Image, error: string {
    return decode(bytes, .PNM);
}

decode_bmp :: (bytes: [] u8) -> Image, error: string {
    if bytes.count < BMP_HEADERS_SIZE || little32(bytes, 14) == BMP_CORE_HEADER_SIZE return decode(bytes, .BMP);

    bits_per_pixel := little16(bytes, 28);
    compression := little32(bytes, 30);
    run_length_encoded := compression == 1 || compression == 2;
    if run_length_encoded return .{}, "Run-length encoded BMP data is not supported.";
    has_fourth_byte := bits_per_pixel == 32 && compression == 0;
    return decode(bytes, .BMP, add_alpha = has_fourth_byte);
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
MOST_JPEG_PIXELS_PER_BYTE :: 1024;
MOST_EDGE_PADDING :: 64;
MOST_WORKING_BYTES_PER_PIXEL :: 9;

decode :: (bytes: [] u8, file_format: Codec.Image_File_Format, add_alpha := false) -> Image, error: string {
    options := Codec.Decode_Options.{format = file_format, max_pixels = ANY_SIZE};
    info, header_failure := Codec.read_image_info(bytes, options);
    if header_failure.kind != .NONE return .{}, describe(file_format, header_failure);
    size, size_error := pixel_data_size(info.width, info.height, decoded_format(bytes, info));
    if size_error return .{}, size_error;
    padded_pixels := (cast(s64) info.width + MOST_EDGE_PADDING) * (info.height + MOST_EDGE_PADDING);
    working_memory := size + MOST_WORKING_BYTES_PER_PIXEL * padded_pixels + 4 * bytes.count;
    if !has_memory(working_memory + SMALL_ALLOCATIONS) return .{}, OUT_OF_MEMORY;

    picture: Codec.Image;
    failure: Codec.Image_Error;
    if add_alpha {
        picture, failure = Codec.decode_image_as(bytes, .RGBA8, options);
    } else {
        picture, failure = Codec.decode_image(bytes, options);
    }
    if failure.kind != .NONE return .{}, describe(file_format, failure);
    return .{
        width = picture.width,
        height = picture.height,
        format = library_format(picture.format),
        pixels = picture.pixels,
        allocator = context.allocator
    }, "";
}

encode :: (image: Image, file_format: Codec.Image_File_Format) -> [] u8, error: string {
    size := image.pixels.count;
    pixel_count := cast(s64) image.width * image.height;
    working_memory := ifx file_format == .PNG then 5 * size + image.height else size + 10 * pixel_count;
    if !has_memory(working_memory + SMALL_ALLOCATIONS) return .[], OUT_OF_MEMORY;

    picture := Codec.Image.{image.width, image.height, codec_format(image.format), image.pixels};
    bytes, failure := Codec.encode_image(picture, file_format);
    if failure.kind != .NONE return .[], tprint("Could not encode % data: %.", file_format, failure.message);
    if !bytes return .[], tprint("The image is too large for a % file.", file_format);
    return bytes, "";
}

describe :: (file_format: Codec.Image_File_Format, failure: Codec.Image_Error) -> string {
    return tprint("Could not decode the % data: %.", file_format, failure.message);
}

library_format :: (format: Codec.Pixel_Format) -> Pixel_Format {
    if format == {
        case .GRAY8;       return .GRAY8;
        case .GRAY_ALPHA8; return .GRAY_ALPHA8;
        case .RGB8;        return .RGB8;
    }
    return .RGBA8;
}

codec_format :: (format: Pixel_Format) -> Codec.Pixel_Format {
    if format == {
        case .GRAY8;       return .GRAY8;
        case .GRAY_ALPHA8; return .GRAY_ALPHA8;
        case .RGB8;        return .RGB8;
    }
    return .RGBA8;
}

decoded_format :: (bytes: [] u8, info: Codec.Image_Info) -> Pixel_Format {
    if info.format == .PNG return png_format(bytes);
    if info.channels == 1 return .GRAY8;
    return ifx info.channels == 4 && info.format != .JPEG then Pixel_Format.RGBA8 else .RGB8;
}

png_format :: (bytes: [] u8) -> Pixel_Format {
    color_type := bytes[25];
    if color_type == {
        case 0; return ifx png_has_transparency(bytes) then Pixel_Format.GRAY_ALPHA8 else .GRAY8;
        case 4; return .GRAY_ALPHA8;
        case 6; return .RGBA8;
    }
    return ifx png_has_transparency(bytes) then Pixel_Format.RGBA8 else .RGB8;
}

png_has_transparency :: (bytes: [] u8) -> bool {
    at := PNG_HEADER_END;
    while at + 8 <= bytes.count {
        if memcmp(bytes.data + at + 4, "tRNS".data, 4) == 0 return true;
        at += 12 + big32(bytes, at);
    }
    return false;
}

jpeg_reaches_end :: (bytes: [] u8) -> bool {
    END :: 0xd9;
    at := 2;
    while true {
        while at < bytes.count && bytes[at] != 0xff at += 1;
        while at < bytes.count && bytes[at] == 0xff at += 1;
        if at >= bytes.count return false;

        marker := bytes[at];
        at += 1;
        if marker == END return true;
        stands_alone := marker <= 1 || (marker >= 0xd0 && marker <= 0xd8);
        if stands_alone continue;
        if at + 2 > bytes.count return false;
        at += big16(bytes, at);
    }
    return false;
}
