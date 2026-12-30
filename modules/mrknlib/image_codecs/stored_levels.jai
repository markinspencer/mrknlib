Stored_Levels :: struct {
    width, height: s64;
    levels: s64 = 1;
    format: PixelFormat;
}

copy_levels :: (kind: string, stored: Stored_Levels, bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    image, error, size := allocate_levels(kind, stored, bytes.count, most_bytes);
    if error return .{}, error, size;
    memcpy(image.data.data, bytes.data, size);
    return image, "", size;
}

allocate_levels :: (kind: string, using stored: Stored_Levels, stored_bytes: s64, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if max(width, height, levels) > MOST_EDGE return .{}, tprint("The % data has an impossible size.", kind);
    size, size_error := get_pixel_data_size(xx width, xx height, format, xx levels);
    if size_error return .{}, size_error;
    if stored_bytes < size return .{}, cut_short(kind);
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;

    pixels := allocate_bytes(size);
    if !pixels return .{}, OUT_OF_MEMORY;
    return .{
        width = xx width,
        height = xx height,
        format = format,
        mipmaps = xx levels,
        data = pixels,
        allocator = context.allocator
    }, "", size;
}

cut_short :: (kind: string) -> string {
    return tprint("The % data is cut short.", kind);
}

#scope_file

#import "Basic";
#import "Math";

MOST_EDGE :: 0x7fff_ffff;
