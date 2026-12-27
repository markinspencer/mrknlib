image_alpha_clear :: (image: *Image, color: Color = BLANK, threshold: float32 = 0) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    if Math.isnan(threshold) return false, "The alpha threshold must be a number.";
    keep_largest_level(image);

    pixel_size := bytes_per_pixel(image.format);
    cleared: [size_of(Vector4)] u8;
    set_pixel_color(cleared, color, image.format);
    values: [SPAN] Vector4 = ---;
    rest := image.data;
    while rest {
        span := next_values(rest, image.format, *values);
        for span if it.w <= threshold memcpy(*rest[it_index * pixel_size], cleared.data, pixel_size);
        rest = array_view(rest, span.count * pixel_size);
    }
    return true, "";
}

image_alpha_mask :: (image: *Image, alpha_mask: Image) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    unreadable = pixel_error(alpha_mask);
    if unreadable return false, unreadable;
    if alpha_mask.width != image.width || alpha_mask.height != image.height return false, "The mask must have the size of the image.";

    format := format_with_alpha(image.format);
    masked := image.*;
    pixel_count := cast(s64) image.width * image.height;
    source := image_level(alpha_mask, 0);
    if format != image.format {
        replacement, error := create_replacement(image.*, image.width, image.height, format);
        if error return false, error;
        masked = replacement;
    } else if pixel_count > SPAN && share_memory(source.data, image_level(image.*, 0).data) {
        push_allocator(scratch_allocator(image.*));
        copy, error := image_copy(source);
        if error return false, error;
        source = copy;
    }
    defer unload_image(source);

    colors, opacities: [SPAN] Vector4 = ---, ---;
    first := 0;
    while first < pixel_count {
        count := min(SPAN, pixel_count - first);
        span := array_view(colors, 0, count);
        read_pixels(array_view(image.data, first * bytes_per_pixel(image.format)), image.format, span);
        read_pixels(array_view(source.data, first * bytes_per_pixel(source.format)), source.format, array_view(opacities, 0, count));
        for * span it.w = luminance(opacities[it_index]);
        write_pixels(array_view(masked.data, first * bytes_per_pixel(format)), format, span);
        first += count;
    }
    if format != image.format {
        unload_image(image.*);
        image.* = masked;
    }
    keep_largest_level(image);
    return true, "";
}

image_alpha_premultiply :: (image: *Image) -> bool, error: string {
    return change_values(image, (value: Vector4, _: Vector4, _: Vector4) -> Vector4 {
        if value.w == 1 return value;
        if value.w == 0 return .{0, 0, 0, 0};
        return .{value.x * value.w, value.y * value.w, value.z * value.w, value.w};
    });
}

image_color_tint :: (image: *Image, color: Color) -> bool, error: string {
    return change_values(image, scale_and_shift, color_normalize(color), .{0, 0, 0, 0});
}

image_color_invert :: (image: *Image) -> bool, error: string {
    return change_values(image, scale_and_shift, .{-1, -1, -1, 1}, .{1, 1, 1, 0});
}

image_color_grayscale :: (image: *Image) -> bool, error: string {
    return image_format(image, .UNCOMPRESSED_GRAYSCALE);
}

image_color_contrast :: (image: *Image, contrast: int) -> bool, error: string {
    amount := clamp(contrast, -100, 100) / 100.0;
    if has_byte_channels(image.format) return change_colors(image, color_contrast, amount);
    gain := (1 + amount) * (1 + amount);
    shift := 0.5 - 0.5 * gain;
    return change_values(image, scale_and_shift, .{gain, gain, gain, 1}, .{shift, shift, shift, 0});
}

image_color_brightness :: (image: *Image, brightness: int) -> bool, error: string {
    shift := clamp(brightness, -255, 255) / 255.0;
    return change_values(image, (value: Vector4, _: Vector4, shift: Vector4) -> Vector4 {
        return .{max(value.x + shift.x, 0), max(value.y + shift.y, 0), max(value.z + shift.z, 0), value.w};
    }, shift = .{shift, shift, shift, 0});
}

image_color_replace :: (image: *Image, color: Color, replace: Color) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    keep_largest_level(image);

    pixel_size := bytes_per_pixel(image.format);
    replaced: [size_of(Vector4)] u8;
    set_pixel_color(replaced, replace, image.format);
    colors: [SPAN] Color = ---;
    rest := image.data;
    while rest {
        count := min(SPAN, rest.count / pixel_size);
        read_pixels(rest, image.format, array_view(colors, 0, count));
        for 0..count - 1 if colors[it] == color memcpy(*rest[it * pixel_size], replaced.data, pixel_size);
        rest = array_view(rest, count * pixel_size);
    }
    return true, "";
}

image_dither :: (image: *Image, r_bpp: int, g_bpp: int, b_bpp: int, a_bpp: int) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    format, steps, supported := dithered_format(r_bpp, g_bpp, b_bpp, a_bpp);
    if !supported return false, "Images can be dithered to 5 6 5 0, 5 5 5 1 or 4 4 4 4 bits.";
    dithered, error := create_replacement(image.*, image.width, image.height, format);
    if error return false, error;

    push_allocator(image.allocator);
    memory, no_memory := allocate(Vector4, cast(s64) image.width * 3);
    if no_memory {
        unload_image(dithered);
        return false, no_memory;
    }
    defer array_free(memory);
    memset(memory.data, 0, memory.count * size_of(Vector4));
    row := array_view(memory, 0, image.width);
    carried := array_view(memory, image.width, image.width);
    passed_down := array_view(memory, cast(s64) image.width * 2, image.width);

    for y: 0..image.height - 1 {
        read_pixels(image_row(image.*, y), image.format, row);
        for * row {
            wanted := within_unit(it.* + carried[it_index]);
            stored := nearest_steps(wanted, steps);
            missed := wanted - stored;
            it.* = .{stored.x, stored.y, stored.z, it.w};
            if it_index + 1 < row.count carried[it_index + 1] += missed * (7.0 / 16);
            if it_index > 0 passed_down[it_index - 1] += missed * (3.0 / 16);
            passed_down[it_index] += missed * (5.0 / 16);
            if it_index + 1 < row.count passed_down[it_index + 1] += missed * (1.0 / 16);
        }
        write_pixels(image_row(dithered, y), format, row);
        swap(*carried, *passed_down);
        memset(passed_down.data, 0, passed_down.count * size_of(Vector4));
    }
    unload_image(image.*);
    image.* = dithered;
    return true, "";
}

image_blur_gaussian :: (image: *Image, blur_size: int) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    if blur_size < 0 return false, "The blur size must be zero or more.";
    if blur_size > 0 {
        failure := blur_pixels(image.*, blur_size);
        if failure return false, failure;
    }
    keep_largest_level(image);
    return true, "";
}

image_kernel_convolution :: (image: *Image, kernel: [] float32) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    kernel_width := cast,trunc(s64) Math.sqrt(cast(float64) kernel.count);
    if !kernel.count || kernel_width * kernel_width != kernel.count {
        return false, "A kernel must have as many rows as columns, such as 9 or 25 values.";
    }
    for kernel if !Math.is_finite(it) return false, "A kernel must have finite values.";
    failure := convolve_pixels(image.*, kernel, kernel_width);
    if failure return false, failure;
    keep_largest_level(image);
    return true, "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

SPAN :: 256;
BLUR_PASSES :: 4;

Channel_Sums :: struct {
    x, y, z, w: float64;
}

operator + :: (a: Channel_Sums, b: Channel_Sums) -> Channel_Sums {
    return .{a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w};
}

pixel_error :: (image: Image) -> string {
    valid, error := is_image_valid(image);
    if !valid return error;
    return ifx bytes_per_pixel(image.format) then "" else "Compressed pixels cannot be edited.";
}

keep_largest_level :: (image: *Image) {
    largest := image_level(image.*, 0);
    image.data = largest.data;
    image.mipmaps = 1;
}

allocate :: ($T: Type, count: s64) -> [] T, error: string {
    memory := cast(*T) alloc(count * size_of(T));
    if !memory return .[], "Could not allocate working memory for the image.";
    return .{count, memory}, "";
}

share_memory :: (a: [] u8, b: [] u8) -> bool {
    return a.data < b.data + b.count && b.data < a.data + a.count;
}

scratch_allocator :: (image: Image) -> Allocator {
    return ifx image.allocator.proc then image.allocator else context.allocator;
}

next_values :: (bytes: [] u8, format: PixelFormat, values: *[SPAN] Vector4) -> [] Vector4 {
    span := array_view(values.*, 0, min(SPAN, bytes.count / bytes_per_pixel(format)));
    read_pixels(bytes, format, span);
    return span;
}

change_values :: (image: *Image, $change: (value: Vector4, gain: Vector4, shift: Vector4) -> Vector4,
                  gain: Vector4 = .{1, 1, 1, 1}, shift: Vector4 = .{0, 0, 0, 0}) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    keep_largest_level(image);
    values: [SPAN] Vector4 = ---;
    rest := image.data;
    while rest {
        span := next_values(rest, image.format, *values);
        for * span it.* = change(it.*, gain, shift);
        write_pixels(rest, image.format, span);
        rest = array_view(rest, span.count * bytes_per_pixel(image.format));
    }
    return true, "";
}

change_colors :: (image: *Image, $change: (color: Color, amount: float32) -> Color, amount: float32) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    keep_largest_level(image);
    colors: [SPAN] Color = ---;
    rest := image.data;
    while rest {
        span := array_view(colors, 0, min(SPAN, rest.count / bytes_per_pixel(image.format)));
        read_pixels(rest, image.format, span);
        for * span it.* = change(it.*, amount);
        write_pixels(rest, image.format, span);
        rest = array_view(rest, span.count * bytes_per_pixel(image.format));
    }
    return true, "";
}

scale_and_shift :: (value: Vector4, gain: Vector4, shift: Vector4) -> Vector4 {
    return .{
        ifx gain.x then value.x * gain.x + shift.x else shift.x,
        ifx gain.y then value.y * gain.y + shift.y else shift.y,
        ifx gain.z then value.z * gain.z + shift.z else shift.z,
        ifx gain.w then value.w * gain.w + shift.w else shift.w
    };
}

has_byte_channels :: (format: PixelFormat) -> bool {
    return format == .UNCOMPRESSED_GRAYSCALE || format == .UNCOMPRESSED_GRAY_ALPHA || format == .UNCOMPRESSED_R8G8B8 || format == .UNCOMPRESSED_R8G8B8A8;
}

format_with_alpha :: (format: PixelFormat) -> PixelFormat {
    if format == {
        case .UNCOMPRESSED_GRAYSCALE;    return .UNCOMPRESSED_GRAY_ALPHA;
        case .UNCOMPRESSED_GRAY_ALPHA;   return .UNCOMPRESSED_GRAY_ALPHA;
        case .UNCOMPRESSED_R32;          return .UNCOMPRESSED_R32G32B32A32;
        case .UNCOMPRESSED_R32G32B32;    return .UNCOMPRESSED_R32G32B32A32;
        case .UNCOMPRESSED_R32G32B32A32; return .UNCOMPRESSED_R32G32B32A32;
        case .UNCOMPRESSED_R16;          return .UNCOMPRESSED_R16G16B16A16;
        case .UNCOMPRESSED_R16G16B16;    return .UNCOMPRESSED_R16G16B16A16;
        case .UNCOMPRESSED_R16G16B16A16; return .UNCOMPRESSED_R16G16B16A16;
    }
    return .UNCOMPRESSED_R8G8B8A8;
}

luminance :: (value: Vector4) -> float32 {
    red, green, blue: float64 = value.x, value.y, value.z;
    return cast(float32) (red * 0.299 + green * 0.587 + blue * 0.114);
}

dithered_format :: (r: s64, g: s64, b: s64, a: s64) -> format: PixelFormat, steps: Vector4, supported: bool {
    if r == 5 && g == 6 && b == 5 && a == 0 return .UNCOMPRESSED_R5G6B5, .{31, 63, 31, 1}, true;
    if r == 5 && g == 5 && b == 5 && a == 1 return .UNCOMPRESSED_R5G5B5A1, .{31, 31, 31, 1}, true;
    if r == 4 && g == 4 && b == 4 && a == 4 return .UNCOMPRESSED_R4G4B4A4, .{15, 15, 15, 1}, true;
    return .UNCOMPRESSED_R8G8B8A8, .{1, 1, 1, 1}, false;
}

within_unit :: (value: Vector4) -> Vector4 {
    bounded :: (channel: float32) -> float32 {
        if !(channel > 0) return 0;
        return min(channel, 1.0);
    }
    return .{bounded(value.x), bounded(value.y), bounded(value.z), bounded(value.w)};
}

nearest_steps :: (value: Vector4, steps: Vector4) -> Vector4 {
    return .{
        Math.floor(value.x * steps.x + 0.5) / steps.x,
        Math.floor(value.y * steps.y + 0.5) / steps.y,
        Math.floor(value.z * steps.z + 0.5) / steps.z,
        value.w
    };
}

straight_alpha :: (color: Vector4) -> Vector4 {
    if color.w == 1 return color;
    if !(color.w > 0) return .{0, 0, 0, 0};
    return .{color.x / color.w, color.y / color.w, color.z / color.w, color.w};
}

blur_pixels :: (image: Image, radius: s64) -> error: string {
    push_allocator(scratch_allocator(image));
    work, too_large := blank_image(image.width, image.height, .UNCOMPRESSED_R32G32B32A32);
    if too_large return too_large;
    defer unload_image(work);
    longest := cast(s64) max(image.width, image.height);
    line, no_line := allocate(Vector4, longest);
    if no_line return no_line;
    defer array_free(line);
    sums, no_sums := allocate(Channel_Sums, longest * 2);
    if no_sums return no_sums;
    defer array_free(sums);

    pixels: [] Vector4 = .{cast(s64) image.width * image.height, cast(*Vector4) work.data.data};
    read_pixels(image.data, image.format, pixels);
    image_alpha_premultiply(*work);
    for y: 0..cast(s64) image.height - 1 blur_line(pixels.data + y * image.width, 1, image.width, radius, line, sums);
    for x: 0..cast(s64) image.width - 1 blur_line(pixels.data + x, image.width, image.height, radius, line, sums);
    for * pixels it.* = straight_alpha(it.*);
    write_pixels(image.data, image.format, pixels);
    return "";
}

blur_line :: (first: *Vector4, stride: s64, count: s64, radius: s64, line: [] Vector4, sums: [] Channel_Sums) {
    held := array_view(line, 0, count);
    for * held it.* = first[it_index * stride];
    for 1..BLUR_PASSES average_neighbors(held, min(radius, count), array_view(sums, 0, count), array_view(sums, count, count));
    for held first[it_index * stride] = it;
}

average_neighbors :: (line: [] Vector4, radius: s64, up_to: [] Channel_Sums, from: [] Channel_Sums) {
    window := 2 * radius + 1;
    for line {
        up_to[it_index] = .{it.x, it.y, it.z, it.w};
        if it_index % window up_to[it_index] = up_to[it_index] + up_to[it_index - 1];
    }
    for < line {
        from[it_index] = .{it.x, it.y, it.z, it.w};
        ends_block := it_index + 1 == line.count || (it_index + 1) % window == 0;
        if !ends_block from[it_index] = from[it_index] + from[it_index + 1];
    }
    for * line {
        low, high := max(it_index - radius, 0), min(it_index + radius, line.count - 1);
        sum := ifx low % window then from[low] else up_to[high];
        if low % window && low / window != high / window sum = sum + up_to[high];
        count := high - low + 1;
        it.* = .{cast(float32) (sum.x / count), cast(float32) (sum.y / count), cast(float32) (sum.z / count), cast(float32) (sum.w / count)};
    }
}

convolve_pixels :: (image: Image, kernel: [] float32, kernel_width: s64) -> error: string {
    push_allocator(scratch_allocator(image));
    width, height: s64 = image.width, image.height;
    held_rows := min(kernel_width, height);
    memory, no_memory := allocate(Vector4, width * (held_rows + 1));
    if no_memory return no_memory;
    defer array_free(memory);
    sums := array_view(memory, 0, width);
    held := array_view(memory, width);

    before := kernel_width / 2;
    next_row := 0;
    for y: 0..height - 1 {
        while next_row < height && next_row <= y - before + kernel_width - 1 {
            read_pixels(image_row(image, next_row), image.format, array_view(held, (next_row % held_rows) * width, width));
            next_row += 1;
        }
        memset(sums.data, 0, sums.count * size_of(Vector4));
        for weight: kernel {
            if !weight continue;
            row := clamp(y - before + it_index / kernel_width, 0, height - 1);
            source := array_view(held, (row % held_rows) * width, width);
            across := it_index % kernel_width - before;
            for * sums it.* += source[clamp(it_index + across, 0, width - 1)] * weight;
        }
        write_pixels(image_row(image, y), image.format, sums);
    }
    return "";
}
