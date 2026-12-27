image_from_image :: (image: Image, rec: Rectangle) -> Image, error: string {
    unreadable := pixel_error(image);
    if unreadable return .{}, unreadable;
    whole := Rectangle.{Math.floor(rec.x), Math.floor(rec.y), Math.floor(rec.width), Math.floor(rec.height)};
    area, outside := pixel_area(image, whole);
    if outside return .{}, outside;
    if area.width < whole.width || area.height < whole.height {
        return .{}, "The rectangle reaches outside the image. Use image_crop() to clip it.";
    }

    region, error := blank_image(area.width, area.height, image.format);
    if error return .{}, error;
    copy_pixels(image, area, region, 0, 0);
    return region, "";
}

image_crop :: (image: *Image, crop: Rectangle) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    area, outside := pixel_area(image.*, crop);
    if outside return false, outside;
    return crop_to(image, area);
}

image_resize_canvas :: (image: *Image, new_width: int, new_height: int, offset_x: int = 0, offset_y: int = 0,
                        fill: Color = BLANK) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    canvas, error := create_replacement(image.*, new_width, new_height, image.format);
    if error return false, error;

    fill_pixels(canvas, fill);
    x, y: s64 = to_s32(offset_x), to_s32(offset_y);
    left, top := max(x, 0), max(y, 0);
    right, bottom := min(x + image.width, new_width), min(y + image.height, new_height);
    if left < right && top < bottom copy_pixels(image.*, .{left - x, top - y, right - left, bottom - top}, canvas, left, top);
    replace_image(image, canvas);
    return true, "";
}

image_to_pot :: (image: *Image, fill: Color = BLANK) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    width, height := next_power_of_two(image.width), next_power_of_two(image.height);
    if !width || !height return false, "The next power of two is too large for the size of an image.";
    return image_resize_canvas(image, width, height, fill = fill);
}

image_alpha_crop :: (image: *Image, threshold: float32 = 0) -> bool, error: string {
    area, error := visible_area(image.*, threshold);
    if error return false, error;
    if !area.width return true, "";
    return crop_to(image, area);
}

get_image_alpha_border :: (image: Image, threshold: float32 = 0) -> Rectangle, error: string {
    area, error := visible_area(image, threshold);
    if error return .{}, error;
    return .{cast(float32) area.x, cast(float32) area.y, cast(float32) area.width, cast(float32) area.height}, "";
}

image_flip_vertical :: (image: *Image) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    keep_largest_level(image);
    row_size := image.width * bytes_per_pixel(image.format);
    for 0..image.height / 2 - 1 {
        swap_bytes(*image.data[it * row_size], *image.data[(image.height - 1 - it) * row_size], row_size);
    }
    return true, "";
}

image_flip_horizontal :: (image: *Image) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    keep_largest_level(image);
    pixel_size := bytes_per_pixel(image.format);
    for y: 0..image.height - 1 {
        row := image.data.data + y * image.width * pixel_size;
        for 0..image.width / 2 - 1 swap_bytes(row + it * pixel_size, row + (image.width - 1 - it) * pixel_size, pixel_size);
    }
    return true, "";
}

image_rotate_cw :: (image: *Image) -> bool, error: string {
    return turn(image, .CLOCKWISE);
}

image_rotate_ccw :: (image: *Image) -> bool, error: string {
    return turn(image, .COUNTERCLOCKWISE);
}

image_rotate :: (image: *Image, degrees: int) -> bool, error: string {
    if degrees % 360 == {
        case 0;
            unreadable := pixel_error(image.*);
            if unreadable return false, unreadable;
            keep_largest_level(image);
            return true, "";
        case 90;  #through;
        case -270;
            return image_rotate_cw(image);
        case 180; #through;
        case -180;
            image_flip_horizontal(image);
            return image_flip_vertical(image);
        case 270; #through;
        case -90;
            return image_rotate_ccw(image);
    }

    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    angle := (degrees % 360) * Math.PI64 / 180;
    sine, cosine := Math.sin(angle), Math.cos(angle);
    width := Math.abs(image.width * cosine) + Math.abs(image.height * sine);
    height := Math.abs(image.height * cosine) + Math.abs(image.width * sine);
    if max(width, height) >= Math.S32_MAX return false, "The rotated image is too large.";
    rotated, error := create_replacement(image.*, cast,trunc(s64) width, cast,trunc(s64) height, image.format);
    if error return false, error;
    failure := draw_rotated(image.*, rotated, sine, cosine);
    if failure {
        unload_image(rotated);
        return false, failure;
    }
    replace_image(image, rotated);
    return true, "";
}

image_resize :: (image: *Image, new_width: int, new_height: int) -> bool, error: string {
    return resize(image, new_width, new_height, resample);
}

image_resize_nn :: (image: *Image, new_width: int, new_height: int) -> bool, error: string {
    return resize(image, new_width, new_height, pick_nearest);
}

image_mipmaps :: (image: *Image) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    levels := full_mip_levels(image.width, image.height);
    layered, error := create_replacement(image.*, image.width, image.height, image.format, levels);
    if error return false, error;

    push_allocator(image.allocator);
    larger := image_level(image.*, 0);
    defer unload_image(larger);
    memcpy(layered.data.data, larger.data.data, larger.data.count);
    for 1..levels - 1 {
        level := image_level(layered, it);
        smaller, failure := blank_image(level.width, level.height, .UNCOMPRESSED_R32G32B32A32);
        if !failure failure = resample(larger, smaller);
        if failure {
            unload_image(smaller);
            unload_image(layered);
            return false, failure;
        }
        write_pixels(level.data, level.format, vec4_pixels(smaller));
        unload_image(larger);
        larger = smaller;
    }
    replace_image(image, layered);
    return true, "";
}

#scope_module

Scaled_View :: struct {
    left, top: float64;
    full_width, full_height: float64;
}

resample :: (source: Image, target: Image) -> error: string {
    return resample(source, target, .{full_width = target.width, full_height = target.height});
}

resample :: (source: Image, target: Image, view: Scaled_View) -> error: string {
    push_allocator(target.allocator);
    columns, no_columns := make_filter(source.width, view.full_width, view.left, target.width);
    defer release_filter(columns);
    if no_columns return no_columns;
    rows, no_rows := make_filter(source.height, view.full_height, view.top, target.height);
    defer release_filter(rows);
    if no_rows return no_rows;

    held_rows := 0;
    for rows.ranges held_rows = max(held_rows, it.count);
    memory, no_memory := allocate(Vector4, source.width + target.width * (held_rows + 1));
    if no_memory return no_memory;
    defer array_free(memory);
    line := array_view(memory, 0, source.width);
    sums := array_view(memory, source.width, target.width);
    narrowed := array_view(memory, source.width + target.width);

    next_row := rows.ranges[0].first;
    for y: 0..target.height - 1 {
        range := rows.ranges[y];
        while next_row < range.first + range.count {
            read_pixels(image_row(source, next_row), source.format, line);
            for * line it.* = premultiplied(it.*);
            filter_line(line, columns, array_view(narrowed, (next_row % held_rows) * target.width, target.width));
            next_row += 1;
        }
        memset(sums.data, 0, sums.count * size_of(Vector4));
        for tap: 0..range.count - 1 {
            weight := cast(float32) rows.weights[y * rows.taps_per_pixel + tap];
            if !weight continue;
            held := array_view(narrowed, ((range.first + tap) % held_rows) * target.width, target.width);
            for * sums it.* += held[it_index] * weight;
        }
        for * sums it.* = straight_alpha(it.*);
        write_pixels(image_row(target, y), target.format, sums);
    }
    return "";
}

#scope_file

#import "Basic";
Math :: #import "Math";

SPAN :: 256;
NO_MEMORY :: "Could not allocate working memory for the image.";

Pixel_Area :: struct {
    x, y, width, height: s64;
}

Direction :: enum {
    CLOCKWISE;
    COUNTERCLOCKWISE;
}

Tap_Range :: struct {
    first: s64;
    count: s64;
}

Axis_Filter :: struct {
    ranges: [] Tap_Range;
    weights: [] float64;
    taps_per_pixel: s64;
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

replace_image :: (image: *Image, replacement: Image) {
    unload_image(image.*);
    image.* = replacement;
}

resize :: (image: *Image, width: s64, height: s64, $scale: (source: Image, target: Image) -> error: string) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    if width == image.width && height == image.height {
        keep_largest_level(image);
        return true, "";
    }
    resized, error := create_replacement(image.*, width, height, image.format);
    if error return false, error;
    failure := scale(image.*, resized);
    if failure {
        unload_image(resized);
        return false, failure;
    }
    replace_image(image, resized);
    return true, "";
}

turn :: (image: *Image, direction: Direction) -> bool, error: string {
    unreadable := pixel_error(image.*);
    if unreadable return false, unreadable;
    turned, error := create_replacement(image.*, image.height, image.width, image.format);
    if error return false, error;
    pixel_size := bytes_per_pixel(image.format);
    source := image.data.data;
    for y: 0..cast(s64) image.height - 1 for x: 0..cast(s64) image.width - 1 {
        target_x := ifx direction == .CLOCKWISE then turned.width - 1 - y else y;
        target_y := ifx direction == .CLOCKWISE then x else turned.height - 1 - x;
        memcpy(turned.data.data + (target_y * turned.width + target_x) * pixel_size, source, pixel_size);
        source += pixel_size;
    }
    replace_image(image, turned);
    return true, "";
}

vec4_pixels :: (image: Image) -> [] Vector4 {
    return .{image.data.count / size_of(Vector4), cast(*Vector4) image.data.data};
}

allocate :: ($T: Type, count: s64) -> [] T, error: string {
    if count > Math.S64_MAX / size_of(T) return .[], NO_MEMORY;
    memory := cast(*T) alloc(count * size_of(T));
    if !memory return .[], NO_MEMORY;
    return .{count, memory}, "";
}

pixel_area :: (image: Image, rectangle: Rectangle) -> Pixel_Area, error: string {
    finite := Math.is_finite(rectangle.x) && Math.is_finite(rectangle.y) &&
        Math.is_finite(rectangle.width) && Math.is_finite(rectangle.height);
    if !finite return .{}, "The rectangle must have finite values.";
    x, width := clip_span(rectangle.x, rectangle.width, image.width);
    y, height := clip_span(rectangle.y, rectangle.height, image.height);
    if width < 1 || height < 1 return .{}, "The rectangle must cover at least 1 by 1 pixel of the image.";
    return .{x, y, width, height}, "";
}

clip_span :: (start: float64, length: float64, limit: s32) -> first: s64, count: s64 {
    first := max(start, 0.0);
    available := min(length + min(start, 0.0), limit - first);
    if available < 1 return 0, 0;
    return cast,trunc(s64) first, cast,trunc(s64) available;
}

copy_pixels :: (source: Image, area: Pixel_Area, target: Image, target_x: s64, target_y: s64) {
    pixel_size := bytes_per_pixel(source.format);
    for y: 0..area.height - 1 {
        from := source.data.data + ((area.y + y) * source.width + area.x) * pixel_size;
        to := target.data.data + ((target_y + y) * target.width + target_x) * pixel_size;
        memcpy(to, from, area.width * pixel_size);
    }
}

crop_to :: (image: *Image, area: Pixel_Area) -> bool, error: string {
    if area.width == image.width && area.height == image.height {
        keep_largest_level(image);
        return true, "";
    }
    cropped, error := create_replacement(image.*, area.width, area.height, image.format);
    if error return false, error;
    copy_pixels(image.*, area, cropped, 0, 0);
    replace_image(image, cropped);
    return true, "";
}

next_power_of_two :: (size: s32) -> s32 {
    power: s64 = 1;
    while power < size power *= 2;
    return ifx power <= Math.S32_MAX then cast(s32) power else 0;
}

visible_area :: (image: Image, threshold: float32) -> Pixel_Area, error: string {
    unreadable := pixel_error(image);
    if unreadable return .{}, unreadable;
    if Math.isnan(threshold) return .{}, "The alpha threshold must be a number.";

    left, top: s64 = image.width, image.height;
    right, bottom: s64 = -1, -1;
    values: [SPAN] Vector4 = ---;
    for y: 0..cast(s64) image.height - 1 {
        row := image_row(image, y);
        first := 0;
        while first < image.width {
            span := array_view(values, 0, min(SPAN, image.width - first));
            read_pixels(array_view(row, first * bytes_per_pixel(image.format)), image.format, span);
            for span if it.w > threshold {
                left = min(left, first + it_index);
                right = max(right, first + it_index);
                top = min(top, y);
                bottom = y;
            }
            first += span.count;
        }
    }
    if right < 0 return .{}, "";
    return .{left, top, right - left + 1, bottom - top + 1}, "";
}

swap_bytes :: (a: *u8, b: *u8, count: s64) {
    held: [4096] u8 = ---;
    done := 0;
    while done < count {
        size := min(held.count, count - done);
        memcpy(held.data, a + done, size);
        memcpy(a + done, b + done, size);
        memcpy(b + done, held.data, size);
        done += size;
    }
}

draw_rotated :: (source: Image, target: Image, sine: float64, cosine: float64) -> error: string {
    push_allocator(target.allocator);
    colors, too_large := blank_image(source.width, source.height, .UNCOMPRESSED_R32G32B32A32);
    if too_large return too_large;
    defer unload_image(colors);
    row, no_row := allocate(Vector4, target.width);
    if no_row return no_row;
    defer array_free(row);

    texels := vec4_pixels(colors);
    read_pixels(source.data, source.format, texels);
    for * texels it.* = premultiplied(it.*);
    for y: 0..target.height - 1 {
        down := cast(float64) y + 0.5 - cast(float64) target.height / 2;
        for * row {
            across := cast(float64) it_index + 0.5 - cast(float64) target.width / 2;
            source_x := across * cosine + down * sine + cast(float64) source.width / 2;
            source_y := down * cosine - across * sine + cast(float64) source.height / 2;
            inside := source_x >= 0 && source_x < source.width && source_y >= 0 && source_y < source.height;
            it.* = ifx inside then straight_alpha(blend_texels(colors, source_x - 0.5, source_y - 0.5)) else .{0, 0, 0, 0};
        }
        write_pixels(image_row(target, y), target.format, row);
    }
    return "";
}

blend_texels :: (colors: Image, x: float64, y: float64) -> Vector4 {
    left, top := Math.floor(x), Math.floor(y);
    right_share, bottom_share := cast(float32) (x - left), cast(float32) (y - top);
    x0, y0 := max(cast(s64) left, 0), max(cast(s64) top, 0);
    x1, y1 := min(cast(s64) left + 1, colors.width - 1), min(cast(s64) top + 1, colors.height - 1);
    texels := cast(*Vector4) colors.data.data;
    upper := weighted(texels[y0 * colors.width + x0], 1 - right_share) + weighted(texels[y0 * colors.width + x1], right_share);
    lower := weighted(texels[y1 * colors.width + x0], 1 - right_share) + weighted(texels[y1 * colors.width + x1], right_share);
    return weighted(upper, 1 - bottom_share) + weighted(lower, bottom_share);
}

weighted :: (value: Vector4, weight: float32) -> Vector4 {
    return ifx weight then value * weight else .{0, 0, 0, 0};
}

premultiplied :: (color: Vector4) -> Vector4 {
    if color.w == 1 return color;
    if color.w == 0 return .{0, 0, 0, 0};
    return .{color.x * color.w, color.y * color.w, color.z * color.w, color.w};
}

straight_alpha :: (color: Vector4) -> Vector4 {
    if color.w == 1 return color;
    if !(color.w > 0) return .{0, 0, 0, 0};
    return .{color.x / color.w, color.y / color.w, color.z / color.w, color.w};
}

pick_nearest :: (source: Image, target: Image) -> error: string {
    pixel_size := bytes_per_pixel(source.format);
    to := target.data.data;
    for y: 0..cast(s64) target.height - 1 {
        from := source.data.data + ((y * source.height) / target.height) * source.width * pixel_size;
        for x: 0..cast(s64) target.width - 1 {
            memcpy(to, from + ((x * source.width) / target.width) * pixel_size, pixel_size);
            to += pixel_size;
        }
    }
    return "";
}

filter_line :: (line: [] Vector4, filter: Axis_Filter, result: [] Vector4) {
    for * result {
        range := filter.ranges[it_index];
        weights := filter.weights.data + it_index * filter.taps_per_pixel;
        sum: Vector4 = .{0, 0, 0, 0};
        for tap: 0..range.count - 1 {
            weight := cast(float32) weights[tap];
            if weight sum += line[range.first + tap] * weight;
        }
        it.* = sum;
    }
}

make_filter :: (source: s64, full_size: float64, start: float64, count: s64) -> Axis_Filter, error: string {
    scale := full_size / source;
    shrinks := full_size < source;
    reach := ifx shrinks then 2 / scale else 2.0;
    filter: Axis_Filter;
    filter.taps_per_pixel = min(source, cast,trunc(s64) (2 * reach) + 3);
    ranges, no_ranges := allocate(Tap_Range, count);
    if no_ranges return filter, no_ranges;
    filter.ranges = ranges;
    weights, no_weights := allocate(float64, count * filter.taps_per_pixel);
    if no_weights return filter, no_weights;
    filter.weights = weights;
    memset(weights.data, 0, weights.count * size_of(float64));

    for * ranges {
        center := (start + it_index + 0.5) / scale - 0.5;
        lowest := cast(s64) Math.ceil(center - reach);
        highest := cast(s64) Math.floor(center + reach);
        first := clamp(lowest, 0, source - 1);
        taps := array_view(weights, it_index * filter.taps_per_pixel, filter.taps_per_pixel);
        total: float64;
        for position: lowest..highest {
            distance := Math.abs(position - center);
            weight := ifx shrinks then mitchell(distance * scale) else catmull_rom(distance);
            taps[clamp(position, 0, source - 1) - first] += weight;
            total += weight;
        }
        used := min(highest, source - 1) - first + 1;
        for * array_view(taps, 0, used) it.* /= total;
        it.* = .{first, used};
    }
    return filter, "";
}

release_filter :: (filter: Axis_Filter) {
    array_free(filter.ranges);
    array_free(filter.weights);
}

catmull_rom :: (distance: float64) -> float64 {
    if distance >= 2 return 0;
    if distance >= 1 return 2 - distance * (4 + distance * (0.5 * distance - 2.5));
    return 1 - distance * distance * (2.5 - 1.5 * distance);
}

mitchell :: (distance: float64) -> float64 {
    if distance >= 2 return 0;
    if distance >= 1 return (32 + distance * (-60 + distance * (36 - 7 * distance))) / 18;
    return (16 + distance * distance * (21 * distance - 36)) / 18;
}
