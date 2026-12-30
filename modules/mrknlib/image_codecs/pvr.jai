decode_pvr :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < PVR_HEADER_SIZE return .{}, cut_short("PVR");
    is_flat := little32(bytes, 32) <= 1 && little32(bytes, 36) <= 1 && little32(bytes, 40) <= 1;
    if !is_flat return .{}, "Only PVR files with a single flat picture are supported.";
    format, known := pvr_format(bytes);
    if !known return .{}, "The PVR data has an unsupported pixel format.";
    stored := Stored_Levels.{
        width = little32(bytes, 28),
        height = little32(bytes, 24),
        levels = max(little32(bytes, 44), 1),
        format = format
    };
    pixels := array_view(bytes, PVR_HEADER_SIZE + little32(bytes, 48));
    image, error, size := copy_levels("PVR", stored, pixels, most_bytes);
    return image, error, size;
}

#scope_file

#import "Basic";
#import "Math";

PVR_HEADER_SIZE :: 52;

Pvr_Blocks :: struct {
    code: s64;
    format: PixelFormat;
}

PVR_BLOCKS :: Pvr_Blocks.[
    .{2, .COMPRESSED_PVRT_RGB}, .{3, .COMPRESSED_PVRT_RGBA}, .{6, .COMPRESSED_ETC1_RGB},
    .{7, .COMPRESSED_DXT1_RGBA}, .{9, .COMPRESSED_DXT3_RGBA}, .{11, .COMPRESSED_DXT5_RGBA},
    .{22, .COMPRESSED_ETC2_RGB}, .{23, .COMPRESSED_ETC2_EAC_RGBA},
    .{27, .COMPRESSED_ASTC_4x4_RGBA}, .{34, .COMPRESSED_ASTC_8x8_RGBA},
];

Pvr_Channels :: struct {
    names: string;
    bits: [4] u8;
    format: PixelFormat;
}

PVR_CHANNELS :: Pvr_Channels.[
    .{"l\0\0\0", .[8, 0, 0, 0], .UNCOMPRESSED_GRAYSCALE},
    .{"la\0\0", .[8, 8, 0, 0], .UNCOMPRESSED_GRAY_ALPHA},
    .{"rgb\0", .[5, 6, 5, 0], .UNCOMPRESSED_R5G6B5},
    .{"rgb\0", .[8, 8, 8, 0], .UNCOMPRESSED_R8G8B8},
    .{"rgba", .[5, 5, 5, 1], .UNCOMPRESSED_R5G5B5A1},
    .{"rgba", .[4, 4, 4, 4], .UNCOMPRESSED_R4G4B4A4},
    .{"rgba", .[8, 8, 8, 8], .UNCOMPRESSED_R8G8B8A8},
];

pvr_format :: (bytes: [] u8) -> PixelFormat, known: bool {
    names_blocks := little32(bytes, 12) == 0;
    if names_blocks {
        for PVR_BLOCKS if it.code == little32(bytes, 8) return it.format, true;
        return .UNCOMPRESSED_GRAYSCALE, false;
    }
    for PVR_CHANNELS {
        bits := it.bits;
        if cast(string) array_view(bytes, 8, 4) == it.names && memcmp(bits.data, bytes.data + 12, 4) == 0 return it.format, true;
    }
    return .UNCOMPRESSED_GRAYSCALE, false;
}
