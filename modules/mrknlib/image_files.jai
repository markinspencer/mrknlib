load_image :: (file_name: string) -> Image, error: string {
    bytes, unreadable := load_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    image, error := load_image_from_memory(extension_of(file_name), bytes);
    if error return .{}, reported(tprint("Could not load %. %", file_name, error));
    return image, "";
}

load_image_raw :: (file_name: string, width: int, height: int, format: PixelFormat, header_size: s64 = 0) -> Image, error: string {
    size, size_error := get_pixel_data_size(width, height, format);
    if size_error return .{}, reported(size_error);
    if header_size < 0 return .{}, reported("The header size must be zero or more.");
    bytes, unreadable := load_file_data(file_name);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    if bytes.count - header_size < size {
        return .{}, reported(tprint("Could not load %. It has % bytes and the header and pixels need more.", file_name, bytes.count));
    }
    image, error := image_copy(.{
        data = array_view(bytes, header_size, size),
        width = to_s32(width),
        height = to_s32(height),
        format = format
    });
    if error return .{}, reported(tprint("Could not load %. %", file_name, error));
    return image, "";
}

load_image_from_memory :: (file_type: string, file_data: [] u8) -> Image, error: string {
    image, error := decode_image(file_type, file_data);
    return image, error;
}

load_image_anim :: (file_name: string, delays: *[..] float32 = null) -> Image, frames: s32, error: string {
    bytes, unreadable := load_file_data(file_name);
    if unreadable return .{}, 0, unreadable;
    defer array_free(bytes);

    image, frames, error := load_image_anim_from_memory(extension_of(file_name), bytes, delays);
    if error return .{}, 0, reported(tprint("Could not load %. %", file_name, error));
    return image, frames, "";
}

load_image_anim_from_memory :: (file_type: string, file_data: [] u8, delays: *[..] float32 = null) -> Image, frames: s32, error: string {
    if detect_type(file_data, file_type) == .GIF {
        image, frames, error := codecs.decode_gif_animation(file_data, delays);
        return image, frames, error;
    }
    still, error := load_image_from_memory(file_type, file_data);
    if error return .{}, 0, error;
    if delays {
        if !codecs.has_memory(size_of(float32)) {
            unload_image(still);
            return .{}, 0, codecs.OUT_OF_MEMORY;
        }
        array_resize(delays, 1);
        delays.*[0] = 0;
    }
    return still, 1, "";
}

export_image :: (image: Image, file_name: string) -> bool, error: string {
    bytes, error := export_image_to_memory(image, extension_of(file_name));
    if error return false, reported(tprint("Could not export %. %", file_name, error));
    defer array_free(bytes);
    written, unwritable := save_file_data(file_name, bytes);
    return written, unwritable;
}

export_image_to_memory :: (image: Image, file_type: string) -> [] u8, error: string {
    valid, invalid := is_image_valid(image);
    if !valid return .[], invalid;
    type := type_named(file_type);
    if type == .KTX {
        ktx, ktx_error := codecs.encode_ktx(image);
        return ktx, ktx_error;
    }
    level := image_level(image, 0);
    if type == .RAW {
        raw := codecs.allocate_bytes(level.data.count);
        if !raw return .[], codecs.OUT_OF_MEMORY;
        memcpy(raw.data, level.data.data, raw.count);
        return raw, "";
    }
    if !array_find(WRITABLE_TYPES, type) return .[], tprint("Cannot write \"%\" files. Use png, bmp, tga, jpg, qoi, pep, ktx or raw.", file_type);
    if !bytes_per_pixel(image.format) return .[], "Compressed pixels can only be written as ktx files or raw bytes. Call image_decompress() for the other files.";

    wanted := ifx type == .PEP then PixelFormat.UNCOMPRESSED_R8G8B8A8 else byte_format(image.format);
    if type == .JPEG && wanted == .UNCOMPRESSED_GRAY_ALPHA wanted = .UNCOMPRESSED_GRAYSCALE;
    if type == .JPEG && wanted == .UNCOMPRESSED_R8G8B8A8 wanted = .UNCOMPRESSED_R8G8B8;
    if wanted == image.format return encode_bytes(level, type);

    converted, copy_error := image_copy(level);
    if copy_error return .[], copy_error;
    defer unload_image(converted);
    changed, convert_error := image_format(*converted, wanted);
    if !changed return .[], convert_error;
    return encode_bytes(converted, type);
}

#scope_module

decode_image :: (file_type: string, file_data: [] u8, most_bytes := S64_MAX) -> Image, error: string, decoded_bytes: s64 = 0 {
    type, unknown := detect_type(file_data, file_type);
    if unknown return .{}, unknown;
    if type == {
        case .PNG;  return codecs.decode_png(file_data, most_bytes);
        case .JPEG; return codecs.decode_jpeg(file_data, most_bytes);
        case .BMP;  return codecs.decode_bmp(file_data, most_bytes);
        case .QOI;  return codecs.decode_qoi(file_data, most_bytes);
        case .PNM;  return codecs.decode_pnm(file_data, most_bytes);
        case .GIF;  return codecs.decode_gif_image(file_data, most_bytes);
        case .PSD;  return codecs.decode_psd(file_data, most_bytes);
        case .PIC;  return codecs.decode_pic(file_data, most_bytes);
        case .HDR;  return codecs.decode_hdr(file_data, most_bytes);
        case .DDS;  return codecs.decode_dds(file_data, most_bytes);
        case .KTX;  return codecs.decode_ktx(file_data, most_bytes);
        case .PKM;  return codecs.decode_pkm(file_data, most_bytes);
        case .PVR;  return codecs.decode_pvr(file_data, most_bytes);
        case .ASTC; return codecs.decode_astc(file_data, most_bytes);
        case .PEP;  return codecs.decode_pep(file_data, most_bytes);
    }
    return codecs.decode_tga(file_data, most_bytes);
}

is_picture_file :: (file_name: string, bytes: [] u8) -> bool {
    extension := extension_of(file_name);
    return type_named(extension) != .UNKNOWN || detect_type(bytes, extension) != .UNKNOWN;
}

extension_of :: (path: string) -> string {
    extension, found := String.path_extension(path);
    return ifx found then extension else "";
}

#scope_file

#import "Basic";
String :: #import "String";
codecs :: #import "mrknlib/image_codecs"(Image, PixelFormat, blank_image, unload_image, get_pixel_data_size);

File_Type :: enum {
    UNKNOWN;
    PNG;
    JPEG;
    BMP;
    QOI;
    PNM;
    GIF;
    PSD;
    PIC;
    HDR;
    DDS;
    KTX;
    PKM;
    PVR;
    ASTC;
    PEP;
    TGA;
    RAW;
}

Signature :: struct {
    start: string;
    type: File_Type;
}

Extension :: struct {
    name: string;
    type: File_Type;
}

SIGNATURES :: Signature.[
    .{"\x89PNG\r\n\x1a\n", .PNG}, .{"\xff\xd8\xff", .JPEG}, .{"BM", .BMP}, .{"qoif", .QOI},
    .{"P2", .PNM}, .{"P3", .PNM}, .{"P5", .PNM}, .{"P6", .PNM},
    .{"GIF87a", .GIF}, .{"GIF89a", .GIF}, .{"8BPS", .PSD}, .{"\x53\x80\xf6\x34", .PIC},
    .{"#?RADIANCE\n", .HDR}, .{"#?RGBE\n", .HDR}, .{"DDS ", .DDS},
    .{"\xabKTX 11\xbb\r\n\x1a\n", .KTX}, .{"\xabKTX 20\xbb\r\n\x1a\n", .KTX},
    .{"PKM ", .PKM}, .{"PVR\x03", .PVR}, .{"\x13\xab\xa1\x5c", .ASTC},
];

EXTENSIONS :: Extension.[
    .{"png", .PNG}, .{"jpg", .JPEG}, .{"jpeg", .JPEG}, .{"bmp", .BMP}, .{"qoi", .QOI},
    .{"pnm", .PNM}, .{"pgm", .PNM}, .{"ppm", .PNM}, .{"tga", .TGA}, .{"raw", .RAW},
    .{"gif", .GIF}, .{"psd", .PSD}, .{"pic", .PIC}, .{"hdr", .HDR}, .{"dds", .DDS},
    .{"ktx", .KTX}, .{"pkm", .PKM}, .{"pvr", .PVR}, .{"astc", .ASTC}, .{"pep", .PEP},
];

WRITABLE_TYPES :: File_Type.[.PNG, .BMP, .TGA, .JPEG, .QOI, .PEP];

type_named :: (file_type: string) -> File_Type {
    name := file_type;
    if String.begins_with(name, ".") name = String.slice(name, 1, name.count - 1);
    for EXTENSIONS if String.equal_nocase(it.name, name) return it.type;
    return .UNKNOWN;
}

detect_type :: (bytes: [] u8, file_type: string) -> File_Type, error: string {
    if !bytes return .UNKNOWN, "It has no bytes.";
    for SIGNATURES if String.begins_with(cast(string) bytes, it.start) return it.type, "";
    named := type_named(file_type);
    if named == .TGA || named == .PEP return named, "";
    return .UNKNOWN, "The bytes do not start like a known image file.";
}

byte_format :: (format: PixelFormat) -> PixelFormat {
    if format == {
        case .UNCOMPRESSED_GRAYSCALE;  #through;
        case .UNCOMPRESSED_R16;        #through;
        case .UNCOMPRESSED_R32;        return .UNCOMPRESSED_GRAYSCALE;
        case .UNCOMPRESSED_GRAY_ALPHA; return .UNCOMPRESSED_GRAY_ALPHA;
        case .UNCOMPRESSED_R8G8B8;     #through;
        case .UNCOMPRESSED_R5G6B5;     #through;
        case .UNCOMPRESSED_R16G16B16;  #through;
        case .UNCOMPRESSED_R32G32B32;  return .UNCOMPRESSED_R8G8B8;
    }
    return .UNCOMPRESSED_R8G8B8A8;
}

encode_bytes :: (image: Image, type: File_Type) -> [] u8, error: string {
    if type == {
        case .PNG; return codecs.encode_png(image);
        case .BMP; return codecs.encode_bmp(image);
        case .QOI; return codecs.encode_qoi(image);
        case .TGA; return codecs.encode_tga(image);
        case .PEP; return codecs.encode_pep(image);
    }
    return codecs.encode_jpeg(image);
}
