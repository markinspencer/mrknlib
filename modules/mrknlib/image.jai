Image :: struct {
    width: s32;
    height: s32;
    format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
    mip_levels: s32 = 1;
    pixels: [] u8;
    allocator: Allocator;
}

Color_Channel :: enum {
    RED;
    GREEN;
    BLUE;
    ALPHA;
}

create_image :: (width: s32, height: s32, color: Color = BLANK, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8,
                 mip_levels: s32 = 1) -> Image, error: string {
    size, size_error := pixel_data_size(width, height, format, mip_levels);
    if size_error return .{}, size_error;
    pixel_size := bytes_per_pixel(format);
    if !pixel_size return .{}, COMPRESSED;

    image, error := allocate_image(width, height, format, mip_levels, size);
    if error return .{}, error;
    write_pixel(image.pixels, format, color);
    filled := pixel_size;
    while filled < size {
        count := min(filled, size - filled);
        memcpy(image.pixels.data + filled, image.pixels.data, count);
        filled += count;
    }
    return image, "";
}

image_from_pixels :: (width: s32, height: s32, pixels: [] u8, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8,
                      mip_levels: s32 = 1) -> Image, error: string {
    source := Image.{width = width, height = height, format = format, mip_levels = mip_levels, pixels = pixels};
    return copy_image(source);
}

create_replacement :: (image: Image, width: s32, height: s32, format: PixelFormat,
                       mip_levels: s32 = 1) -> Image, error: string {
    valid, error := image_is_valid(image);
    if !valid return .{}, error;
    if !image.allocator.proc return .{}, "This image borrows its pixels. Edit a copy_image() of it.";
    push_allocator(image.allocator);
    return create_image(width, height, BLANK, format, mip_levels);
}

copy_image :: (image: Image) -> Image, error: string {
    valid, invalid := image_is_valid(image);
    if !valid return .{}, invalid;
    copy, error := allocate_image(image.width, image.height, image.format, image.mip_levels, image.pixels.count);
    if error return .{}, error;
    memcpy(copy.pixels.data, image.pixels.data, image.pixels.count);
    return copy, "";
}

release_image :: (image: *Image) {
    owns_pixels := image.pixels.data && image.allocator.proc;
    if owns_pixels free(image.pixels.data, image.allocator);
    image.* = .{};
}

image_is_valid :: (image: Image) -> bool, error: string {
    size, error := pixel_data_size(image.width, image.height, image.format, image.mip_levels);
    if error return false, error;
    if !image.pixels.data || image.pixels.count != size {
        return false, "The pixels do not match the size, format and mip levels of the image.";
    }
    return true, "";
}

convert_image :: (image: *Image, format: PixelFormat) -> bool, error: string {
    valid, invalid := image_is_valid(image.*);
    if !valid return false, invalid;
    if format == image.format return true, "";
    if !bytes_per_pixel(image.format) return false, COMPRESSED;
    converted, error := create_replacement(image.*, image.width, image.height, format, image.mip_levels);
    if error return false, error;

    values: [SPAN] Vector4 = ---;
    source, target := image.pixels, converted.pixels;
    while source {
        count := min(SPAN, source.count / bytes_per_pixel(image.format));
        read_pixels(source, image.format, array_view(values, 0, count));
        write_pixels(target, format, array_view(values, 0, count));
        source = array_view(source, count * bytes_per_pixel(image.format));
        target = array_view(target, count * bytes_per_pixel(format));
    }
    release_image(image);
    image.* = converted;
    return true, "";
}

image_from_channel :: (image: Image, channel: Color_Channel) -> Image, error: string {
    colors, unreadable := image_colors(image);
    if unreadable return .{}, unreadable;
    defer array_free(colors);

    result, error := allocate_image(image.width, image.height, .UNCOMPRESSED_GRAYSCALE, 1, colors.count);
    if error return .{}, error;
    for colors result.pixels[it_index] = channel_of(it, channel);
    return result, "";
}

image_level :: (image: Image, level: s32) -> Image, ok: bool {
    if !image_is_valid(image) || level < 0 || level >= image.mip_levels return .{}, false;
    start := 0;
    if level > 0 start = pixel_data_size(image.width, image.height, image.format, level);
    width, height := image.width, image.height;
    for 1..level width, height = next_mip_size(width, height);
    size := pixel_data_size(width, height, image.format);
    return .{width = width, height = height, format = image.format, pixels = array_view(image.pixels, start, size)}, true;
}

image_row :: (image: Image, y: s32) -> [] u8, ok: bool {
    row_size := image.width * bytes_per_pixel(image.format);
    if !image_is_valid(image) || !row_size || y < 0 || y >= image.height return .[], false;
    return array_view(image.pixels, y * row_size, row_size), true;
}

read_pixel :: (image: Image, x: s32, y: s32) -> Color, ok: bool {
    row, row_ok := image_row(image, y);
    if !row_ok || x < 0 || x >= image.width return BLANK, false;
    return read_pixel(array_view(row, x * bytes_per_pixel(image.format)), image.format);
}

image_colors :: (image: Image) -> [] Color, error: string {
    valid, invalid := image_is_valid(image);
    if !valid return .[], invalid;
    if !bytes_per_pixel(image.format) return .[], COMPRESSED;
    size, size_error := pixel_data_size(image.width, image.height, .UNCOMPRESSED_R8G8B8A8);
    if size_error return .[], size_error;

    memory, error := allocate_bytes(size);
    if error return .[], error;
    colors: [] Color = .{size / size_of(Color), cast(*Color) memory.data};
    read_pixels(image.pixels, image.format, colors);
    return colors, "";
}

image_palette :: (image: Image, limit: s64) -> [] Color, complete: bool, error: string {
    if limit < 0 return .[], false, "The palette limit must be zero or more.";
    colors, error := image_colors(image);
    if error return .[], false, error;
    defer array_free(colors);

    seen: Color_Set;
    defer array_free(seen.keys);
    count := 0;
    complete := true;
    for colors {
        if !it.a continue;
        added, unstored := add_color(*seen, it);
        if unstored return .[], false, unstored;
        if !added continue;
        if count == limit {
            complete = false;
            break;
        }
        colors[count] = it;
        count += 1;
    }
    if !count return .[], complete, "";

    memory, refused := allocate_bytes(count * size_of(Color));
    if refused return .[], false, refused;
    memcpy(memory.data, colors.data, memory.count);
    return .{count, cast(*Color) memory.data}, complete, "";
}

#scope_file

#import "Basic";

SPAN :: 256;
LEAST_SET_KEYS :: 64;
HASH_FACTOR : u64 : 0x9e37_79b9_7f4a_7c15;
COMPRESSED :: "Compressed pixels can be copied and measured but not filled, read or converted.";

allocate_bytes :: (size: s64) -> [] u8, error: string {
    memory := alloc(size);
    if !memory return .[], "Could not allocate memory for the pixels.";
    return .{size, memory}, "";
}

allocate_image :: (width: s32, height: s32, format: PixelFormat, mip_levels: s32, size: s64) -> Image, error: string {
    pixels, error := allocate_bytes(size);
    if error return .{}, error;
    return .{width, height, format, mip_levels, pixels, context.allocator}, "";
}

Color_Set :: struct {
    keys: [] u32;
    count: s64;
}

add_color :: (set: *Color_Set, visible: Color) -> added: bool, error: string {
    if 2 * set.count >= set.keys.count {
        error := grow(set);
        if error return false, error;
    }
    key := color_to_int(visible);
    slot := slot_of(set.keys, key);
    if slot.* return false, "";
    slot.* = key;
    set.count += 1;
    return true, "";
}

grow :: (set: *Color_Set) -> error: string {
    smaller := set.keys;
    count := max(2 * smaller.count, LEAST_SET_KEYS);
    memory, error := allocate_bytes(count * size_of(u32));
    if error return error;
    memset(memory.data, 0, memory.count);
    set.keys = .{count, cast(*u32) memory.data};
    for smaller if it slot_of(set.keys, it).* = it;
    array_free(smaller);
    return "";
}

slot_of :: (keys: [] u32, key: u32) -> *u32 {
    mask := keys.count - 1;
    index := (cast(s64) ((key * HASH_FACTOR) >> 32)) & mask;
    while keys[index] && keys[index] != key index = (index + 1) & mask;
    return *keys[index];
}

channel_of :: (color: Color, channel: Color_Channel) -> u8 {
    if channel == {
        case .RED;   return color.r;
        case .GREEN; return color.g;
        case .BLUE;  return color.b;
    }
    return color.a;
}
