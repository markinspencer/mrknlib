Image :: struct {
    data: [] u8;
    width: s32;
    height: s32;
    mipmaps: s32 = 1;
    format: PixelFormat = .UNCOMPRESSED_R8G8B8A8;
    allocator: Allocator;
}

is_image_valid :: (image: Image) -> bool, error: string {
    _, error := picture_size(image);
    return !error, error;
}

unload_image :: (image: Image) {
    owns_data := image.data.data && image.allocator.proc;
    if owns_data free(image.data.data, image.allocator);
}

image_copy :: (image: Image) -> Image, error: string {
    size, invalid := picture_size(image);
    if invalid return .{}, invalid;
    copy, error := allocate_image(image.width, image.height, image.format, image.mipmaps, size);
    if error return .{}, error;
    memcpy(copy.data.data, image.data.data, size);
    return copy, "";
}

image_format :: (image: *Image, new_format: PixelFormat) -> bool, error: string {
    size, invalid := picture_size(image.*);
    if invalid return false, invalid;
    if new_format == image.format return true, "";
    if !bytes_per_pixel(image.format) return false, COMPRESSED;
    converted, error := create_replacement(image.*, image.width, image.height, new_format, image.mipmaps);
    if error return false, error;

    values: [SPAN] Vector4 = ---;
    source, target := array_view(image.data, 0, size), converted.data;
    while source {
        count := min(SPAN, source.count / bytes_per_pixel(image.format));
        read_pixels(source, image.format, array_view(values, 0, count));
        write_pixels(target, new_format, array_view(values, 0, count));
        source = array_view(source, count * bytes_per_pixel(image.format));
        target = array_view(target, count * bytes_per_pixel(new_format));
    }
    unload_image(image.*);
    image.* = converted;
    return true, "";
}

image_from_channel :: (image: Image, selected_channel: int) -> Image, error: string {
    if selected_channel < 0 || selected_channel > 3 return .{}, "Choose channel 0 for red, 1 for green, 2 for blue or 3 for alpha.";
    colors, unreadable := load_image_colors(image);
    if unreadable return .{}, unreadable;
    defer array_free(colors);

    result, error := allocate_image(image.width, image.height, .UNCOMPRESSED_GRAYSCALE, 1, colors.count);
    if error return .{}, error;
    channel := ifx image.format == .UNCOMPRESSED_GRAY_ALPHA && selected_channel then 3 else selected_channel;
    for * colors result.data[it_index] = (cast(*u8) it)[channel];
    return result, "";
}

image_level :: (image: Image, level: int) -> Image, ok: bool {
    if !is_image_valid(image) || level < 0 || level >= image.mipmaps return .{}, false;
    start := 0;
    if level > 0 start = get_pixel_data_size(image.width, image.height, image.format, level);
    width, height := image.width, image.height;
    for 1..level width, height = next_mip_size(width, height);
    size := get_pixel_data_size(width, height, image.format);
    return .{width = width, height = height, format = image.format, data = array_view(image.data, start, size)}, true;
}

image_row :: (image: Image, y: int) -> [] u8, ok: bool {
    row_size := image.width * bytes_per_pixel(image.format);
    if !is_image_valid(image) || !row_size || y < 0 || y >= image.height return .[], false;
    return array_view(image.data, y * row_size, row_size), true;
}

get_image_color :: (image: Image, x: int, y: int) -> Color, error: string {
    valid, invalid := is_image_valid(image);
    if !valid return BLANK, invalid;
    if !bytes_per_pixel(image.format) return BLANK, COMPRESSED;
    if x < 0 || x >= image.width || y < 0 || y >= image.height return BLANK, "The pixel lies outside the image.";

    color, error := get_pixel_color(array_view(image_row(image, y), x * bytes_per_pixel(image.format)), image.format);
    return color, error;
}

load_image_colors :: (image: Image) -> [] Color, error: string {
    valid, invalid := is_image_valid(image);
    if !valid return .[], invalid;
    if !bytes_per_pixel(image.format) return .[], COMPRESSED;
    size, size_error := get_pixel_data_size(image.width, image.height, .UNCOMPRESSED_R8G8B8A8);
    if size_error return .[], size_error;

    memory, error := allocate_bytes(size);
    if error return .[], error;
    colors: [] Color = .{size / size_of(Color), cast(*Color) memory.data};
    read_pixels(image.data, image.format, colors);
    return colors, "";
}

load_image_palette :: (image: Image, max_palette_size: s64) -> [] Color, error: string, complete: bool {
    if max_palette_size < 0 return .[], "The palette size must be zero or more.", false;
    colors, error := load_image_colors(image);
    if error return .[], error, false;
    defer array_free(colors);

    seen: Color_Set;
    defer array_free(seen.keys);
    count := 0;
    complete := true;
    for colors {
        if !it.a continue;
        added, unstored := add_color(*seen, it);
        if unstored return .[], unstored, false;
        if !added continue;
        if count == max_palette_size {
            complete = false;
            break;
        }
        colors[count] = it;
        count += 1;
    }
    if !count return .[], "", complete;

    memory, refused := allocate_bytes(count * size_of(Color));
    if refused return .[], refused, false;
    memcpy(memory.data, colors.data, memory.count);
    return .{count, cast(*Color) memory.data}, "", complete;
}

#scope_module

blank_image :: (width: s64, height: s64, format: PixelFormat = .UNCOMPRESSED_R8G8B8A8, mipmaps: s64 = 1) -> Image, error: string {
    size, size_error := get_pixel_data_size(width, height, format, mipmaps);
    if size_error return .{}, size_error;
    if !bytes_per_pixel(format) return .{}, COMPRESSED;

    image, error := allocate_image(width, height, format, mipmaps, size);
    if error return .{}, error;
    memset(image.data.data, 0, size);
    return image, "";
}

create_replacement :: (image: Image, width: s64, height: s64, format: PixelFormat, mipmaps: s64 = 1) -> Image, error: string {
    valid, invalid := is_image_valid(image);
    if !valid return .{}, invalid;
    if !image.allocator.proc return .{}, "This image borrows its pixels. Edit an image_copy() of it.";
    push_allocator(image.allocator);
    replacement, error := blank_image(width, height, format, mipmaps);
    return replacement, error;
}

fill_pixels :: (image: Image, color: Color) {
    set_pixel_color(image.data, color, image.format);
    filled := bytes_per_pixel(image.format);
    while filled < image.data.count {
        count := min(filled, image.data.count - filled);
        memcpy(image.data.data + filled, image.data.data, count);
        filled += count;
    }
}

allocate_image :: (width: s64, height: s64, format: PixelFormat, mipmaps: s64, size: s64) -> Image, error: string {
    data, error := allocate_bytes(size);
    if error return .{}, error;
    return .{data, to_s32(width), to_s32(height), to_s32(mipmaps), format, context.allocator}, "";
}

allocate_bytes :: (size: s64) -> [] u8, error: string {
    memory := alloc(size);
    if !memory return .[], "Could not allocate memory for the pixels.";
    return .{size, memory}, "";
}

#scope_file

#import "Basic";

SPAN :: 256;
LEAST_SET_KEYS :: 64;
HASH_FACTOR : u64 : 0x9e37_79b9_7f4a_7c15;
COMPRESSED :: "Compressed pixels can be copied and measured but not filled, read or converted. Call image_decompress() first.";

picture_size :: (image: Image) -> s64, error: string {
    size, error := get_pixel_data_size(image.width, image.height, image.format, image.mipmaps);
    if error return 0, error;
    if !image.data.data || image.data.count < size {
        return 0, "The data is too short for the size, format and mipmaps of the image.";
    }
    return size, "";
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
