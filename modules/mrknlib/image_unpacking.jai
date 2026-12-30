image_decompress :: (image: *Image) -> bool, error: string {
    valid, invalid := is_image_valid(image.*);
    if !valid return false, invalid;
    if bytes_per_pixel(image.format) return true, "";
    if !blocks.can_unpack(image.format) return false, cannot_unpack(image.format);
    unpacked, error := create_replacement(image.*, image.width, image.height, .UNCOMPRESSED_R8G8B8A8, image.mipmaps);
    if error return false, error;
    unpack_levels(image.*, unpacked);
    unload_image(image.*);
    image.* = unpacked;
    return true, "";
}

#scope_module

unpacked_copy :: (image: Image) -> Image, error: string {
    if !blocks.can_unpack(image.format) return .{}, cannot_unpack(image.format);
    copy, error := blank_image(image.width, image.height, .UNCOMPRESSED_R8G8B8A8, image.mipmaps);
    if error return .{}, error;
    unpack_levels(image, copy);
    return copy, "";
}

cannot_unpack :: (format: PixelFormat) -> error: string {
    return tprint("The library cannot unpack the format %.", format);
}

#scope_file

#import "Basic";
blocks :: #import "mrknlib/image_blocks"(Color);

unpack_levels :: (source: Image, target: Image) {
    for 0..source.mipmaps-1 {
        level, unpacked := image_level(source, it), image_level(target, it);
        blocks.unpack_level(level.data.data, source.format, level.width, level.height, cast(*Color) unpacked.data.data);
    }
}
