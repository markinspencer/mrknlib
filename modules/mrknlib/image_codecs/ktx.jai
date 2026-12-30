decode_ktx :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    is_newer := bytes[5] == #char "2";
    if is_newer return .{}, "KTX 2 files are not supported. Save the texture as a KTX 1 file.";
    if bytes.count < KTX_HEADER_SIZE return .{}, cut_short("KTX");
    byte_order := little32(bytes, 12);
    is_from_raylib := byte_order == 0;
    if byte_order != KTX_LITTLE_ENDIAN && !is_from_raylib return .{}, "The KTX data does not store the lowest byte first.";
    is_flat := little32(bytes, 44) <= 1 && little32(bytes, 48) <= 1 && little32(bytes, 52) == 1;
    if !is_flat return .{}, "Only KTX files with a single flat picture are supported.";
    format, known := ktx_format(little32(bytes, 16), little32(bytes, 24), little32(bytes, 28));
    if !known return .{}, "The KTX data has an unsupported pixel format.";

    start := KTX_HEADER_SIZE + little32(bytes, 60);
    stored := Stored_Levels.{
        width = little32(bytes, 36),
        height = little32(bytes, 40),
        levels = ifx is_from_raylib then 1 else max(little32(bytes, 56), 1),
        format = format
    };
    image, error, size := allocate_levels("KTX", stored, bytes.count - start, most_bytes);
    if error return .{}, error, size;
    if is_from_raylib {
        error = copy_raylib_level(array_view(bytes, start), image.data);
    } else {
        error = copy_ktx_levels(array_view(bytes, start), image);
    }
    if error {
        unload_image(image);
        return .{}, error, size;
    }
    return image, "", size;
}

encode_ktx :: (image: Image) -> [] u8, error: string {
    size := KTX_HEADER_SIZE;
    for 0..image.mipmaps-1 size += size_of(u32) + ktx_rows(image, it).padded_size;
    bytes := allocate_bytes(size);
    if !bytes return .[], OUT_OF_MEMORY;
    memset(bytes.data, 0, size);

    layout: Ktx_Format;
    for KTX_FORMATS if it.format == image.format {
        layout = it;
        break;
    }
    memcpy(bytes.data, KTX_SIGNATURE.data, KTX_SIGNATURE.count);
    put_little32(bytes, 12, KTX_LITTLE_ENDIAN);
    put_little32(bytes, 16, layout.type);
    put_little32(bytes, 20, layout.type_size);
    put_little32(bytes, 24, ifx layout.type then layout.channels else 0);
    put_little32(bytes, 28, layout.internal);
    put_little32(bytes, 32, layout.channels);
    put_little32(bytes, 36, image.width);
    put_little32(bytes, 40, image.height);
    put_little32(bytes, 52, 1);
    put_little32(bytes, 56, image.mipmaps);

    pixels := image.data.data;
    at := KTX_HEADER_SIZE;
    for 0..image.mipmaps-1 {
        rows := ktx_rows(image, it);
        put_little32(bytes, at, rows.padded_size);
        at += size_of(u32);
        for 0..rows.count-1 memcpy(bytes.data + at + it * rows.padded, pixels + it * rows.size, rows.size);
        at += rows.padded_size;
        pixels += rows.count * rows.size;
    }
    return bytes, "";
}

#scope_file

#import "Basic";
#import "Math";
renderer_types :: #import "mrknlib/renderer_types";

KTX_SIGNATURE :: "\xabKTX 11\xbb\r\n\x1a\n";
KTX_HEADER_SIZE :: 64;
KTX_LITTLE_ENDIAN :: 0x04030201;
BYTES_MISSING_FROM_RAYLIB :: 4;

GL_UNSIGNED_BYTE :: 0x1401;
GL_FLOAT :: 0x1406;
GL_HALF_FLOAT :: 0x140b;
GL_RED :: 0x1903;
GL_RGB :: 0x1907;
GL_RGBA :: 0x1908;
GL_LUMINANCE :: 0x1909;
GL_LUMINANCE_ALPHA :: 0x190a;
GL_RG :: 0x8227;

Ktx_Format :: struct {
    format: PixelFormat;
    type: s64;
    type_size: s64;
    channels: s64;
    internal: s64;
}

KTX_FORMATS :: Ktx_Format.[
    .{.UNCOMPRESSED_GRAYSCALE, GL_UNSIGNED_BYTE, 1, GL_RED, 0x8229},
    .{.UNCOMPRESSED_GRAY_ALPHA, GL_UNSIGNED_BYTE, 1, GL_RG, 0x822b},
    .{.UNCOMPRESSED_R5G6B5, 0x8363, 2, GL_RGB, 0x8d62},
    .{.UNCOMPRESSED_R8G8B8, GL_UNSIGNED_BYTE, 1, GL_RGB, 0x8051},
    .{.UNCOMPRESSED_R5G5B5A1, 0x8034, 2, GL_RGBA, 0x8057},
    .{.UNCOMPRESSED_R4G4B4A4, 0x8033, 2, GL_RGBA, 0x8056},
    .{.UNCOMPRESSED_R8G8B8A8, GL_UNSIGNED_BYTE, 1, GL_RGBA, 0x8058},
    .{.UNCOMPRESSED_R32, GL_FLOAT, 4, GL_RED, 0x822e},
    .{.UNCOMPRESSED_R32G32B32, GL_FLOAT, 4, GL_RGB, 0x8815},
    .{.UNCOMPRESSED_R32G32B32A32, GL_FLOAT, 4, GL_RGBA, 0x8814},
    .{.UNCOMPRESSED_R16, GL_HALF_FLOAT, 2, GL_RED, 0x822d},
    .{.UNCOMPRESSED_R16G16B16, GL_HALF_FLOAT, 2, GL_RGB, 0x881b},
    .{.UNCOMPRESSED_R16G16B16A16, GL_HALF_FLOAT, 2, GL_RGBA, 0x881a},
    .{.COMPRESSED_DXT1_RGB, 0, 1, GL_RGB, 0x83f0},
    .{.COMPRESSED_DXT1_RGBA, 0, 1, GL_RGBA, 0x83f1},
    .{.COMPRESSED_DXT3_RGBA, 0, 1, GL_RGBA, 0x83f2},
    .{.COMPRESSED_DXT5_RGBA, 0, 1, GL_RGBA, 0x83f3},
    .{.COMPRESSED_ETC1_RGB, 0, 1, GL_RGB, 0x8d64},
    .{.COMPRESSED_ETC2_RGB, 0, 1, GL_RGB, 0x9274},
    .{.COMPRESSED_ETC2_EAC_RGBA, 0, 1, GL_RGBA, 0x9278},
    .{.COMPRESSED_PVRT_RGB, 0, 1, GL_RGB, 0x8c00},
    .{.COMPRESSED_PVRT_RGBA, 0, 1, GL_RGBA, 0x8c02},
    .{.COMPRESSED_ASTC_4x4_RGBA, 0, 1, GL_RGBA, 0x93b0},
    .{.COMPRESSED_ASTC_8x8_RGBA, 0, 1, GL_RGBA, 0x93b7},

    .{.UNCOMPRESSED_GRAYSCALE, GL_UNSIGNED_BYTE, 1, GL_LUMINANCE, GL_LUMINANCE},
    .{.UNCOMPRESSED_GRAY_ALPHA, GL_UNSIGNED_BYTE, 1, GL_LUMINANCE_ALPHA, GL_LUMINANCE_ALPHA},
    .{.COMPRESSED_DXT1_RGB, 0, 1, GL_RGB, 0x8c4c},
    .{.COMPRESSED_DXT1_RGBA, 0, 1, GL_RGBA, 0x8c4d},
    .{.COMPRESSED_DXT3_RGBA, 0, 1, GL_RGBA, 0x8c4e},
    .{.COMPRESSED_DXT5_RGBA, 0, 1, GL_RGBA, 0x8c4f},
    .{.COMPRESSED_ETC2_RGB, 0, 1, GL_RGB, 0x9275},
    .{.COMPRESSED_ETC2_EAC_RGBA, 0, 1, GL_RGBA, 0x9279},
    .{.COMPRESSED_ASTC_4x4_RGBA, 0, 1, GL_RGBA, 0x93d0},
    .{.COMPRESSED_ASTC_8x8_RGBA, 0, 1, GL_RGBA, 0x93d7},
];

ktx_format :: (type: s64, channels: s64, internal: s64) -> PixelFormat, known: bool {
    for KTX_FORMATS {
        fits := ifx type then it.channels == channels else it.internal == internal;
        if it.type == type && fits return it.format, true;
    }
    return .UNCOMPRESSED_GRAYSCALE, false;
}

Ktx_Rows :: struct {
    count: s64;
    size: s64;
    padded: s64;
    padded_size: s64;
}

ktx_rows :: (image: Image, level: s64) -> Ktx_Rows {
    block := renderer_types.block_of(image.format);
    size := renderer_types.blocks_across(block, max(image.width >> level, 1)) * block.bytes;
    count := renderer_types.blocks_across(block, max(image.height >> level, 1));
    padded := divide_up(size, size_of(u32)) * size_of(u32);
    return .{count, size, padded, count * padded};
}

copy_ktx_levels :: (bytes: [] u8, image: Image) -> error: string {
    at := 0;
    pixels := image.data.data;
    for 0..image.mipmaps-1 {
        if bytes.count - at < size_of(u32) return cut_short("KTX");
        stored_size := little32(bytes, at);
        at += size_of(u32);
        rows := ktx_rows(image, it);
        stride := rows.padded;
        if stored_size != rows.padded_size {
            if stored_size != rows.count * rows.size return "The KTX data has a level with a wrong size.";
            stride = rows.size;
        }
        if bytes.count - at < stored_size return cut_short("KTX");
        for 0..rows.count-1 memcpy(pixels + it * rows.size, bytes.data + at + it * stride, rows.size);
        at += divide_up(stored_size, size_of(u32)) * size_of(u32);
        pixels += rows.count * rows.size;
    }
    return "";
}

copy_raylib_level :: (bytes: [] u8, pixels: [] u8) -> error: string {
    if bytes.count < size_of(u32) return cut_short("KTX");
    if little32(bytes, 0) != pixels.count return "The KTX data has a level with a wrong size.";
    stored := array_view(bytes, size_of(u32), pixels.count);
    if pixels.count - stored.count > BYTES_MISSING_FROM_RAYLIB return cut_short("KTX");
    memcpy(pixels.data, stored.data, stored.count);
    memset(pixels.data + stored.count, 0, pixels.count - stored.count);
    return "";
}
