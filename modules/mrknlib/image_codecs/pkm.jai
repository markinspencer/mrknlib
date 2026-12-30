decode_pkm :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < PKM_HEADER_SIZE return .{}, cut_short("PKM");
    format, known := pkm_format(big16(bytes, 6));
    if !known return .{}, "Only PKM files with ETC1, ETC2 RGB or ETC2 RGBA blocks are supported.";
    stored := Stored_Levels.{width = big16(bytes, 12), height = big16(bytes, 14), format = format};
    fits_blocks := big16(bytes, 8) == divide_up(stored.width, 4) * 4 && big16(bytes, 10) == divide_up(stored.height, 4) * 4;
    if !fits_blocks return .{}, "The PKM data has two sizes that do not fit together.";
    image, error, size := copy_levels("PKM", stored, array_view(bytes, PKM_HEADER_SIZE), most_bytes);
    return image, error, size;
}

#scope_file

#import "Basic";

PKM_HEADER_SIZE :: 16;

pkm_format :: (code: s64) -> PixelFormat, known: bool {
    if code == {
        case 0; return .COMPRESSED_ETC1_RGB, true;
        case 1; return .COMPRESSED_ETC2_RGB, true;
        case 3; return .COMPRESSED_ETC2_EAC_RGBA, true;
    }
    return .UNCOMPRESSED_GRAYSCALE, false;
}
