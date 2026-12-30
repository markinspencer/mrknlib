PixelFormat :: enum s32 {
    UNCOMPRESSED_GRAYSCALE :: 1;
    UNCOMPRESSED_GRAY_ALPHA;
    UNCOMPRESSED_R5G6B5;
    UNCOMPRESSED_R8G8B8;
    UNCOMPRESSED_R5G5B5A1;
    UNCOMPRESSED_R4G4B4A4;
    UNCOMPRESSED_R8G8B8A8;
    UNCOMPRESSED_R32;
    UNCOMPRESSED_R32G32B32;
    UNCOMPRESSED_R32G32B32A32;
    UNCOMPRESSED_R16;
    UNCOMPRESSED_R16G16B16;
    UNCOMPRESSED_R16G16B16A16;
    COMPRESSED_DXT1_RGB;
    COMPRESSED_DXT1_RGBA;
    COMPRESSED_DXT3_RGBA;
    COMPRESSED_DXT5_RGBA;
    COMPRESSED_ETC1_RGB;
    COMPRESSED_ETC2_RGB;
    COMPRESSED_ETC2_EAC_RGBA;
    COMPRESSED_PVRT_RGB;
    COMPRESSED_PVRT_RGBA;
    COMPRESSED_ASTC_4x4_RGBA;
    COMPRESSED_ASTC_8x8_RGBA;
}

Block :: struct {
    edge: s64;
    bytes: s64;
    least_per_axis: s64 = 1;
}

block_of :: (format: PixelFormat) -> Block {
    if format == {
        case .UNCOMPRESSED_GRAYSCALE;    return .{edge = 1, bytes = 1};
        case .UNCOMPRESSED_GRAY_ALPHA;   return .{edge = 1, bytes = 2};
        case .UNCOMPRESSED_R5G6B5;       return .{edge = 1, bytes = 2};
        case .UNCOMPRESSED_R8G8B8;       return .{edge = 1, bytes = 3};
        case .UNCOMPRESSED_R5G5B5A1;     return .{edge = 1, bytes = 2};
        case .UNCOMPRESSED_R4G4B4A4;     return .{edge = 1, bytes = 2};
        case .UNCOMPRESSED_R8G8B8A8;     return .{edge = 1, bytes = 4};
        case .UNCOMPRESSED_R32;          return .{edge = 1, bytes = 4};
        case .UNCOMPRESSED_R32G32B32;    return .{edge = 1, bytes = 12};
        case .UNCOMPRESSED_R32G32B32A32; return .{edge = 1, bytes = 16};
        case .UNCOMPRESSED_R16;          return .{edge = 1, bytes = 2};
        case .UNCOMPRESSED_R16G16B16;    return .{edge = 1, bytes = 6};
        case .UNCOMPRESSED_R16G16B16A16; return .{edge = 1, bytes = 8};
        case .COMPRESSED_DXT1_RGB;       return .{edge = 4, bytes = 8};
        case .COMPRESSED_DXT1_RGBA;      return .{edge = 4, bytes = 8};
        case .COMPRESSED_DXT3_RGBA;      return .{edge = 4, bytes = 16};
        case .COMPRESSED_DXT5_RGBA;      return .{edge = 4, bytes = 16};
        case .COMPRESSED_ETC1_RGB;       return .{edge = 4, bytes = 8};
        case .COMPRESSED_ETC2_RGB;       return .{edge = 4, bytes = 8};
        case .COMPRESSED_ETC2_EAC_RGBA;  return .{edge = 4, bytes = 16};
        case .COMPRESSED_PVRT_RGB;       return .{edge = 4, bytes = 8, least_per_axis = 2};
        case .COMPRESSED_PVRT_RGBA;      return .{edge = 4, bytes = 8, least_per_axis = 2};
        case .COMPRESSED_ASTC_4x4_RGBA;  return .{edge = 4, bytes = 16};
        case .COMPRESSED_ASTC_8x8_RGBA;  return .{edge = 8, bytes = 16};
    }
    return .{};
}

blocks_across :: (block: Block, pixels: s64) -> s64 {
    return max((pixels + block.edge - 1) / block.edge, block.least_per_axis);
}
