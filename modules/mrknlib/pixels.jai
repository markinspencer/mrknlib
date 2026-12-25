Pixel_Format :: enum s32 {
    GRAY8 :: 1;
    GRAY_ALPHA8;
    R5G6B5;
    RGB8;
    R5G5B5A1;
    R4G4B4A4;
    RGBA8;
    GRAY32F;
    RGB32F;
    RGBA32F;
    GRAY16F;
    RGB16F;
    RGBA16F;
    DXT1_RGB;
    DXT1_RGBA;
    DXT3_RGBA;
    DXT5_RGBA;
    ETC1_RGB;
    ETC2_RGB;
    ETC2_EAC_RGBA;
    PVRTC_RGB;
    PVRTC_RGBA;
    ASTC_4X4_RGBA;
    ASTC_8X8_RGBA;
}

MAX_IMAGE_BYTES :: 0x7fff_ffff;

pixel_data_size :: (width: s32, height: s32, format: Pixel_Format, mip_levels: s32 = 1) -> s64, error: string {
    if width < 1 || height < 1 return 0, "An image needs a width and height of at least 1.";
    if !block_of(format).bytes return 0, UNKNOWN_FORMAT;
    if mip_levels < 1 || mip_levels > full_mip_levels(width, height) {
        return 0, "The number of mip levels must be from 1 to the count that ends at 1 by 1 pixel.";
    }

    size: s64;
    level_width, level_height := width, height;
    for 1..mip_levels {
        size += level_size(level_width, level_height, format);
        if size > MAX_IMAGE_BYTES return 0, "The pixels of an image must fit in 2147483647 bytes.";
        level_width, level_height = next_mip_size(level_width, level_height);
    }
    return size, "";
}

full_mip_levels :: (width: s32, height: s32) -> s32 {
    levels: s32;
    edge := max(width, height);
    while edge > 0 {
        levels += 1;
        edge /= 2;
    }
    return levels;
}

next_mip_size :: (width: s32, height: s32) -> width: s32, height: s32 {
    return max(width / 2, cast(s32) 1), max(height / 2, cast(s32) 1);
}

bytes_per_pixel :: (format: Pixel_Format) -> s64 {
    block := block_of(format);
    return ifx block.edge == 1 then block.bytes else 0;
}

read_pixel :: (bytes: [] u8, format: Pixel_Format) -> Color, ok: bool {
    color: [1] Color;
    color[0] = BLANK;
    ok := read_pixels(bytes, format, color);
    return color[0], ok;
}

write_pixel :: (bytes: [] u8, format: Pixel_Format, color: Color) -> bool, error: string {
    return write_pixels(bytes, format, Color.[color]);
}

read_pixels :: (bytes: [] u8, format: Pixel_Format, colors: [] Color) -> bool, error: string {
    error := span_error(bytes, format, colors.count);
    if error return false, error;
    if format == .RGBA8 {
        memcpy(colors.data, bytes.data, colors.count * size_of(Color));
        return true, "";
    }

    values: [SPAN] Vec4 = ---;
    pixel_size := bytes_per_pixel(format);
    first := 0;
    while first < colors.count {
        count := min(SPAN, colors.count - first);
        read_pixels(array_view(bytes, first * pixel_size), format, array_view(values, 0, count));
        for 0..count-1 colors[first + it] = color_from_vec4(values[it]);
        first += count;
    }
    return true, "";
}

write_pixels :: (bytes: [] u8, format: Pixel_Format, colors: [] Color) -> bool, error: string {
    error := span_error(bytes, format, colors.count);
    if error return false, error;
    if format == .RGBA8 {
        memcpy(bytes.data, colors.data, colors.count * size_of(Color));
        return true, "";
    }

    values: [SPAN] Vec4 = ---;
    pixel_size := bytes_per_pixel(format);
    first := 0;
    while first < colors.count {
        count := min(SPAN, colors.count - first);
        for 0..count-1 values[it] = color_to_vec4(colors[first + it]);
        write_pixels(array_view(bytes, first * pixel_size), format, array_view(values, 0, count));
        first += count;
    }
    return true, "";
}

read_pixels :: (bytes: [] u8, format: Pixel_Format, values: [] Vec4) -> bool, error: string {
    error := span_error(bytes, format, values.count);
    if error return false, error;

    if format == {
        case .GRAY8;
            for * values it.* = gray(unit(bytes[it_index], 255));
        case .GRAY_ALPHA8;
            source := cast(*[2] u8) bytes.data;
            for * values it.* = gray(unit(source[it_index][0], 255), unit(source[it_index][1], 255));
        case .RGB8;
            source := cast(*[3] u8) bytes.data;
            for * values {
                pixel := source[it_index];
                it.* = .{unit(pixel[0], 255), unit(pixel[1], 255), unit(pixel[2], 255), 1};
            }
        case .RGBA8;
            source := cast(*Color) bytes.data;
            for * values it.* = color_to_vec4(source[it_index]);
        case .R5G6B5;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 11, 31), unit((bits >> 5) & 63, 63), unit(bits & 31, 31), 1};
            }
        case .R5G5B5A1;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 11, 31), unit((bits >> 6) & 31, 31), unit((bits >> 1) & 31, 31), unit(bits & 1, 1)};
            }
        case .R4G4B4A4;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 12, 15), unit((bits >> 8) & 15, 15), unit((bits >> 4) & 15, 15), unit(bits & 15, 15)};
            }
        case .GRAY32F;
            source := cast(*float32) bytes.data;
            for * values it.* = gray(source[it_index]);
        case .RGB32F;
            source := cast(*Vec3) bytes.data;
            for * values it.* = .{source[it_index].x, source[it_index].y, source[it_index].z, 1};
        case .RGBA32F;
            memcpy(values.data, bytes.data, values.count * size_of(Vec4));
        case .GRAY16F;
            source := cast(*Half.Float16) bytes.data;
            for * values it.* = gray(source[it_index]);
        case .RGB16F;
            source := cast(*[3] Half.Float16) bytes.data;
            for * values it.* = .{source[it_index][0], source[it_index][1], source[it_index][2], 1};
        case .RGBA16F;
            source := cast(*[4] Half.Float16) bytes.data;
            for * values it.* = .{source[it_index][0], source[it_index][1], source[it_index][2], source[it_index][3]};
    }
    return true, "";
}

write_pixels :: (bytes: [] u8, format: Pixel_Format, values: [] Vec4) -> bool, error: string {
    error := span_error(bytes, format, values.count);
    if error return false, error;

    if format == {
        case .GRAY8;
            for values bytes[it_index] = cast(u8) nearest_step(luminance(it), 255);
        case .GRAY_ALPHA8;
            target := cast(*[2] u8) bytes.data;
            for values {
                target[it_index][0] = cast(u8) nearest_step(luminance(it), 255);
                target[it_index][1] = cast(u8) nearest_step(it.w, 255);
            }
        case .RGB8;
            target := cast(*[3] u8) bytes.data;
            for values {
                color := color_from_vec4(it);
                target[it_index][0] = color.red;
                target[it_index][1] = color.green;
                target[it_index][2] = color.blue;
            }
        case .RGBA8;
            target := cast(*Color) bytes.data;
            for values target[it_index] = color_from_vec4(it);
        case .R5G6B5;
            target := cast(*u16) bytes.data;
            for values {
                target[it_index] = (nearest_step(it.x, 31) << 11) | (nearest_step(it.y, 63) << 5) | nearest_step(it.z, 31);
            }
        case .R5G5B5A1;
            target := cast(*u16) bytes.data;
            for values {
                opaque: u16 = ifx it.w > ONE_BIT_ALPHA_THRESHOLD then 1 else 0;
                target[it_index] = (nearest_step(it.x, 31) << 11) | (nearest_step(it.y, 31) << 6) |
                    (nearest_step(it.z, 31) << 1) | opaque;
            }
        case .R4G4B4A4;
            target := cast(*u16) bytes.data;
            for values {
                target[it_index] = (nearest_step(it.x, 15) << 12) | (nearest_step(it.y, 15) << 8) |
                    (nearest_step(it.z, 15) << 4) | nearest_step(it.w, 15);
            }
        case .GRAY32F;
            target := cast(*float32) bytes.data;
            for values target[it_index] = luminance(it);
        case .RGB32F;
            target := cast(*Vec3) bytes.data;
            for values target[it_index] = .{it.x, it.y, it.z};
        case .RGBA32F;
            memcpy(bytes.data, values.data, values.count * size_of(Vec4));
        case .GRAY16F;
            target := cast(*Half.Float16) bytes.data;
            for values target[it_index] = Half.float32_to_float16(luminance(it));
        case .RGB16F;
            target := cast(*[3] Half.Float16) bytes.data;
            for values {
                target[it_index][0] = Half.float32_to_float16(it.x);
                target[it_index][1] = Half.float32_to_float16(it.y);
                target[it_index][2] = Half.float32_to_float16(it.z);
            }
        case .RGBA16F;
            target := cast(*[4] Half.Float16) bytes.data;
            for values {
                target[it_index][0] = Half.float32_to_float16(it.x);
                target[it_index][1] = Half.float32_to_float16(it.y);
                target[it_index][2] = Half.float32_to_float16(it.z);
                target[it_index][3] = Half.float32_to_float16(it.w);
            }
    }
    return true, "";
}

#scope_file

#import "Basic";
Half :: #import "Float16";

SPAN :: 256;
UNKNOWN_FORMAT :: "The pixel format is not one of the Pixel_Format values.";
ONE_BIT_ALPHA_THRESHOLD : float32 : 50.0 / 255.0;

Block :: struct {
    edge: s64;
    bytes: s64;
    least_per_axis: s64 = 1;
}

block_of :: (format: Pixel_Format) -> Block {
    if format == {
        case .GRAY8;          return .{edge = 1, bytes = 1};
        case .GRAY_ALPHA8;    return .{edge = 1, bytes = 2};
        case .R5G6B5;         return .{edge = 1, bytes = 2};
        case .RGB8;           return .{edge = 1, bytes = 3};
        case .R5G5B5A1;       return .{edge = 1, bytes = 2};
        case .R4G4B4A4;       return .{edge = 1, bytes = 2};
        case .RGBA8;          return .{edge = 1, bytes = 4};
        case .GRAY32F;        return .{edge = 1, bytes = 4};
        case .RGB32F;         return .{edge = 1, bytes = 12};
        case .RGBA32F;        return .{edge = 1, bytes = 16};
        case .GRAY16F;        return .{edge = 1, bytes = 2};
        case .RGB16F;         return .{edge = 1, bytes = 6};
        case .RGBA16F;        return .{edge = 1, bytes = 8};
        case .DXT1_RGB;       return .{edge = 4, bytes = 8};
        case .DXT1_RGBA;      return .{edge = 4, bytes = 8};
        case .DXT3_RGBA;      return .{edge = 4, bytes = 16};
        case .DXT5_RGBA;      return .{edge = 4, bytes = 16};
        case .ETC1_RGB;       return .{edge = 4, bytes = 8};
        case .ETC2_RGB;       return .{edge = 4, bytes = 8};
        case .ETC2_EAC_RGBA;  return .{edge = 4, bytes = 16};
        case .PVRTC_RGB;      return .{edge = 4, bytes = 8, least_per_axis = 2};
        case .PVRTC_RGBA;     return .{edge = 4, bytes = 8, least_per_axis = 2};
        case .ASTC_4X4_RGBA;  return .{edge = 4, bytes = 16};
        case .ASTC_8X8_RGBA;  return .{edge = 8, bytes = 16};
    }
    return .{};
}

level_size :: (width: s32, height: s32, format: Pixel_Format) -> s64 {
    block := block_of(format);
    columns := max((width + block.edge - 1) / block.edge, block.least_per_axis);
    rows := max((height + block.edge - 1) / block.edge, block.least_per_axis);
    fits := columns * rows <= MAX_IMAGE_BYTES;
    return ifx fits then columns * rows * block.bytes else MAX_IMAGE_BYTES + 1;
}

span_error :: (bytes: [] u8, format: Pixel_Format, count: s64) -> string {
    pixel_size := bytes_per_pixel(format);
    if !pixel_size {
        return ifx block_of(format).bytes then "Compressed pixels cannot be read or written one by one." else UNKNOWN_FORMAT;
    }
    if bytes.count / pixel_size < count return "There are fewer bytes than the pixels need.";
    return "";
}

gray :: (value: float32, alpha: float32 = 1) -> Vec4 {
    return .{value, value, value, alpha};
}

unit :: (step: u16, highest: float32) -> float32 {
    return step / highest;
}

nearest_step :: (value: float32, highest: float64) -> u16 {
    if !(value > 0) return 0;
    if value >= 1 return cast(u16) highest;
    return cast,trunc(u16) (value * highest + 0.5);
}

luminance :: (value: Vec4) -> float32 {
    red, green, blue: float64 = value.x, value.y, value.z;
    return cast(float32) (red * 0.299 + green * 0.587 + blue * 0.114);
}
