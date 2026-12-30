decode_astc :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < ASTC_HEADER_SIZE return .{}, cut_short("ASTC");
    format: PixelFormat = .COMPRESSED_ASTC_4x4_RGBA;
    is_large := bytes[4] == 8 && bytes[5] == 8;
    if is_large format = .COMPRESSED_ASTC_8x8_RGBA;
    is_small := bytes[4] == 4 && bytes[5] == 4;
    if (!is_small && !is_large) || bytes[6] != 1 {
        return .{}, tprint("ASTC blocks of % by % by % pixels are not supported. Use 4 by 4 or 8 by 8.", bytes[4], bytes[5], bytes[6]);
    }
    if little24(bytes, 13) != 1 return .{}, "ASTC volume textures are not supported.";
    stored := Stored_Levels.{width = little24(bytes, 7), height = little24(bytes, 10), format = format};
    image, error, size := copy_levels("ASTC", stored, array_view(bytes, ASTC_HEADER_SIZE), most_bytes);
    return image, error, size;
}

#scope_file

#import "Basic";

ASTC_HEADER_SIZE :: 16;

little24 :: (bytes: [] u8, at: s64) -> s64 {
    return little16(bytes, at) | ((cast(s64) bytes[at + 2]) << 16);
}
