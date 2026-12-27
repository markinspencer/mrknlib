Image_Animation :: struct {
    frames: [] Image;
    delays: [] float32;
    allocator: Allocator;
}

load_image :: (path: string) -> Image, error: string {
    bytes, unreadable := read_file(path);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    image, error := decode_image(bytes, extension_of(path));
    if error return .{}, tprint("Could not load %. %", path, error);
    return image, "";
}

load_raw_image :: (path: string, width: s32, height: s32, format: PixelFormat, header_size: s64 = 0) -> Image, error: string {
    size, size_error := pixel_data_size(width, height, format);
    if size_error return .{}, size_error;
    if header_size < 0 return .{}, "The header size must be zero or more.";
    bytes, unreadable := read_file(path);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    if bytes.count - header_size < size {
        return .{}, tprint("Could not load %. It has % bytes and the header and pixels need more.", path, bytes.count);
    }
    image, error := image_from_pixels(width, height, array_view(bytes, header_size, size), format);
    return image, error;
}

decode_image :: (bytes: [] u8, file_type: string = "") -> Image, error: string {
    type, unknown := detect_type(bytes, file_type);
    if unknown return .{}, unknown;
    if type == {
        case .PNG;  return codecs.decode_png(bytes);
        case .JPEG; return codecs.decode_jpeg(bytes);
        case .BMP;  return codecs.decode_bmp(bytes);
        case .QOI;  return codecs.decode_qoi(bytes);
        case .PNM;  return codecs.decode_pnm(bytes);
        case .GIF;  return codecs.decode_gif_image(bytes);
        case .PSD;  return codecs.decode_psd(bytes);
        case .PIC;  return codecs.decode_pic(bytes);
        case .HDR;  return codecs.decode_hdr(bytes);
        case .DDS;  return codecs.decode_dds(bytes);
    }
    return codecs.decode_tga(bytes);
}

load_image_animation :: (path: string) -> Image_Animation, error: string {
    bytes, unreadable := read_file(path);
    if unreadable return .{}, unreadable;
    defer array_free(bytes);

    animation, error := decode_image_animation(bytes, extension_of(path));
    if error return .{}, tprint("Could not load %. %", path, error);
    return animation, "";
}

decode_image_animation :: (bytes: [] u8, file_type: string = "") -> Image_Animation, error: string {
    animation := Image_Animation.{allocator = context.allocator};
    error: string;
    if detect_type(bytes, file_type) == .GIF {
        animation.frames, animation.delays, error = codecs.decode_gif_animation(bytes);
        if error return .{}, error;
        return animation, "";
    }
    still: Image;
    still, error = decode_image(bytes, file_type);
    if error return .{}, error;
    animation.frames = .{1, alloc(size_of(Image))};
    animation.delays = .{1, alloc(size_of(float32))};
    if !animation.frames.data || !animation.delays.data {
        release_image(*still);
        free(animation.frames.data);
        free(animation.delays.data);
        return .{}, codecs.OUT_OF_MEMORY;
    }
    animation.frames[0] = still;
    animation.delays[0] = 0;
    return animation, "";
}

release_image_animation :: (animation: *Image_Animation) {
    for * animation.frames release_image(it);
    if animation.frames.data free(animation.frames.data, animation.allocator);
    if animation.delays.data free(animation.delays.data, animation.allocator);
    animation.* = .{};
}

export_image :: (path: string, image: Image) -> bool, error: string {
    bytes, error := encode_image(image, extension_of(path));
    if error return false, tprint("Could not export %. %", path, error);
    defer array_free(bytes);
    written, unwritable := write_file(path, bytes);
    return written, unwritable;
}

encode_image :: (image: Image, file_type: string) -> [] u8, error: string {
    valid, invalid := image_is_valid(image);
    if !valid return .[], invalid;
    level := image_level(image, 0);

    type := type_named(file_type);
    if type == .RAW {
        raw := codecs.allocate_bytes(level.pixels.count);
        if !raw return .[], codecs.OUT_OF_MEMORY;
        memcpy(raw.data, level.pixels.data, raw.count);
        return raw, "";
    }
    if !array_find(WRITABLE_TYPES, type) return .[], tprint("Cannot write \"%\" files. Use png, bmp, tga, jpg, qoi or raw.", file_type);
    if !bytes_per_pixel(image.format) return .[], "Compressed pixels can only be written as raw bytes.";

    wanted := byte_format(image.format);
    if type == .JPEG && wanted == .UNCOMPRESSED_GRAY_ALPHA wanted = .UNCOMPRESSED_GRAYSCALE;
    if type == .JPEG && wanted == .UNCOMPRESSED_R8G8B8A8 wanted = .UNCOMPRESSED_R8G8B8;
    if wanted == image.format return encode_bytes(level, type);

    converted, copy_error := copy_image(level);
    if copy_error return .[], copy_error;
    defer release_image(*converted);
    changed, convert_error := convert_image(*converted, wanted);
    if !changed return .[], convert_error;
    return encode_bytes(converted, type);
}

#scope_file

#import "Basic";
String :: #import "String";
codecs :: #import "mrknlib/image_codecs"(Image, PixelFormat, create_blank_image, release_image, pixel_data_size);

create_blank_image :: (width: s32, height: s32, format: PixelFormat) -> Image, error: string {
    return create_image(width, height, BLANK, format);
}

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
];

EXTENSIONS :: Extension.[
    .{"png", .PNG}, .{"jpg", .JPEG}, .{"jpeg", .JPEG}, .{"bmp", .BMP}, .{"qoi", .QOI},
    .{"pnm", .PNM}, .{"pgm", .PNM}, .{"ppm", .PNM}, .{"tga", .TGA}, .{"raw", .RAW},
    .{"gif", .GIF}, .{"psd", .PSD}, .{"pic", .PIC}, .{"hdr", .HDR}, .{"dds", .DDS},
];

WRITABLE_TYPES :: File_Type.[.PNG, .BMP, .TGA, .JPEG, .QOI];

extension_of :: (path: string) -> string {
    extension, found := String.path_extension(path);
    return ifx found then extension else "";
}

type_named :: (file_type: string) -> File_Type {
    name := file_type;
    if String.begins_with(name, ".") name = String.slice(name, 1, name.count - 1);
    for EXTENSIONS if String.equal_nocase(it.name, name) return it.type;
    return .UNKNOWN;
}

detect_type :: (bytes: [] u8, file_type: string) -> File_Type, error: string {
    if !bytes return .UNKNOWN, "It has no bytes.";
    for SIGNATURES if String.begins_with(cast(string) bytes, it.start) return it.type, "";
    if type_named(file_type) == .TGA return .TGA, "";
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
    }
    return codecs.encode_jpeg(image);
}
