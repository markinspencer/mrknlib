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

MAX_IMAGE_BYTES :: 0x7fff_ffff;

get_pixel_data_size :: (width: int, height: int, format: PixelFormat, mipmaps: int = 1) -> s64, error: string {
    if width < 1 || height < 1 return 0, "An image needs a width and height of at least 1.";
    if !block_of(format).bytes return 0, UNKNOWN_FORMAT;
    if mipmaps < 1 || mipmaps > full_mip_levels(width, height) {
        return 0, "The number of mip levels must be from 1 to the count that ends at 1 by 1 pixel.";
    }

    size: s64;
    level_width, level_height := width, height;
    for 1..mipmaps {
        size += level_size(level_width, level_height, format);
        if size > MAX_IMAGE_BYTES return 0, "The pixels of an image must fit in 2147483647 bytes.";
        level_width, level_height = next_mip_size(level_width, level_height);
    }
    return size, "";
}

full_mip_levels :: (width: int, height: int) -> s32 {
    levels: s32;
    edge := max(width, height);
    while edge > 0 {
        levels += 1;
        edge /= 2;
    }
    return levels;
}

next_mip_size :: (width: int, height: int) -> width: s32, height: s32 {
    return to_s32(max(width / 2, 1)), to_s32(max(height / 2, 1));
}

bytes_per_pixel :: (format: PixelFormat) -> s64 {
    block := block_of(format);
    return ifx block.edge == 1 then block.bytes else 0;
}

get_pixel_color :: (bytes: [] u8, format: PixelFormat) -> Color, error: string {
    color: [1] Color;
    color[0] = BLANK;
    _, error := read_pixels(bytes, format, color);
    return color[0], error;
}

set_pixel_color :: (bytes: [] u8, color: Color, format: PixelFormat) -> bool, error: string {
    return write_pixels(bytes, format, Color.[color]);
}

read_pixels :: (bytes: [] u8, format: PixelFormat, colors: [] Color) -> bool, error: string {
    error := span_error(bytes, format, colors.count);
    if error return false, error;
    if format == .UNCOMPRESSED_R8G8B8A8 {
        memcpy(colors.data, bytes.data, colors.count * size_of(Color));
        return true, "";
    }

    values: [SPAN] Vector4 = ---;
    pixel_size := bytes_per_pixel(format);
    first := 0;
    while first < colors.count {
        count := min(SPAN, colors.count - first);
        read_pixels(array_view(bytes, first * pixel_size), format, array_view(values, 0, count));
        for 0..count-1 colors[first + it] = color_from_normalized(values[it]);
        first += count;
    }
    return true, "";
}

write_pixels :: (bytes: [] u8, format: PixelFormat, colors: [] Color) -> bool, error: string {
    error := span_error(bytes, format, colors.count);
    if error return false, error;
    if format == .UNCOMPRESSED_R8G8B8A8 {
        memcpy(bytes.data, colors.data, colors.count * size_of(Color));
        return true, "";
    }

    values: [SPAN] Vector4 = ---;
    pixel_size := bytes_per_pixel(format);
    first := 0;
    while first < colors.count {
        count := min(SPAN, colors.count - first);
        for 0..count-1 values[it] = color_normalize(colors[first + it]);
        write_pixels(array_view(bytes, first * pixel_size), format, array_view(values, 0, count));
        first += count;
    }
    return true, "";
}

read_pixels :: (bytes: [] u8, format: PixelFormat, values: [] Vector4) -> bool, error: string {
    error := span_error(bytes, format, values.count);
    if error return false, error;

    if format == {
        case .UNCOMPRESSED_GRAYSCALE;
            for * values it.* = gray(unit(bytes[it_index], 255));
        case .UNCOMPRESSED_GRAY_ALPHA;
            source := cast(*[2] u8) bytes.data;
            for * values it.* = gray(unit(source[it_index][0], 255), unit(source[it_index][1], 255));
        case .UNCOMPRESSED_R8G8B8;
            source := cast(*[3] u8) bytes.data;
            for * values {
                pixel := source[it_index];
                it.* = .{unit(pixel[0], 255), unit(pixel[1], 255), unit(pixel[2], 255), 1};
            }
        case .UNCOMPRESSED_R8G8B8A8;
            source := cast(*Color) bytes.data;
            for * values it.* = color_normalize(source[it_index]);
        case .UNCOMPRESSED_R5G6B5;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 11, 31), unit((bits >> 5) & 63, 63), unit(bits & 31, 31), 1};
            }
        case .UNCOMPRESSED_R5G5B5A1;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 11, 31), unit((bits >> 6) & 31, 31), unit((bits >> 1) & 31, 31), unit(bits & 1, 1)};
            }
        case .UNCOMPRESSED_R4G4B4A4;
            source := cast(*u16) bytes.data;
            for * values {
                bits := source[it_index];
                it.* = .{unit(bits >> 12, 15), unit((bits >> 8) & 15, 15), unit((bits >> 4) & 15, 15), unit(bits & 15, 15)};
            }
        case .UNCOMPRESSED_R32;
            source := cast(*float32) bytes.data;
            for * values it.* = gray(source[it_index]);
        case .UNCOMPRESSED_R32G32B32;
            source := cast(*Vector3) bytes.data;
            for * values it.* = .{source[it_index].x, source[it_index].y, source[it_index].z, 1};
        case .UNCOMPRESSED_R32G32B32A32;
            memcpy(values.data, bytes.data, values.count * size_of(Vector4));
        case .UNCOMPRESSED_R16;
            source := cast(*Half.Float16) bytes.data;
            for * values it.* = gray(source[it_index]);
        case .UNCOMPRESSED_R16G16B16;
            source := cast(*[3] Half.Float16) bytes.data;
            for * values it.* = .{source[it_index][0], source[it_index][1], source[it_index][2], 1};
        case .UNCOMPRESSED_R16G16B16A16;
            source := cast(*[4] Half.Float16) bytes.data;
            for * values it.* = .{source[it_index][0], source[it_index][1], source[it_index][2], source[it_index][3]};
    }
    return true, "";
}

write_pixels :: (bytes: [] u8, format: PixelFormat, values: [] Vector4) -> bool, error: string {
    error := span_error(bytes, format, values.count);
    if error return false, error;

    if format == {
        case .UNCOMPRESSED_GRAYSCALE;
            for values bytes[it_index] = cast(u8) nearest_step(luminance(it), 255);
        case .UNCOMPRESSED_GRAY_ALPHA;
            target := cast(*[2] u8) bytes.data;
            for values {
                target[it_index][0] = cast(u8) nearest_step(luminance(it), 255);
                target[it_index][1] = cast(u8) nearest_step(it.w, 255);
            }
        case .UNCOMPRESSED_R8G8B8;
            target := cast(*[3] u8) bytes.data;
            for values {
                color := color_from_normalized(it);
                target[it_index][0] = color.r;
                target[it_index][1] = color.g;
                target[it_index][2] = color.b;
            }
        case .UNCOMPRESSED_R8G8B8A8;
            target := cast(*Color) bytes.data;
            for values target[it_index] = color_from_normalized(it);
        case .UNCOMPRESSED_R5G6B5;
            target := cast(*u16) bytes.data;
            for values {
                target[it_index] = (nearest_step(it.x, 31) << 11) | (nearest_step(it.y, 63) << 5) | nearest_step(it.z, 31);
            }
        case .UNCOMPRESSED_R5G5B5A1;
            target := cast(*u16) bytes.data;
            for values {
                opaque: u16 = ifx it.w > ONE_BIT_ALPHA_THRESHOLD then 1 else 0;
                target[it_index] = (nearest_step(it.x, 31) << 11) | (nearest_step(it.y, 31) << 6) |
                    (nearest_step(it.z, 31) << 1) | opaque;
            }
        case .UNCOMPRESSED_R4G4B4A4;
            target := cast(*u16) bytes.data;
            for values {
                target[it_index] = (nearest_step(it.x, 15) << 12) | (nearest_step(it.y, 15) << 8) |
                    (nearest_step(it.z, 15) << 4) | nearest_step(it.w, 15);
            }
        case .UNCOMPRESSED_R32;
            target := cast(*float32) bytes.data;
            for values target[it_index] = luminance(it);
        case .UNCOMPRESSED_R32G32B32;
            target := cast(*Vector3) bytes.data;
            for values target[it_index] = .{it.x, it.y, it.z};
        case .UNCOMPRESSED_R32G32B32A32;
            memcpy(bytes.data, values.data, values.count * size_of(Vector4));
        case .UNCOMPRESSED_R16;
            target := cast(*Half.Float16) bytes.data;
            for values target[it_index] = Half.float32_to_float16(luminance(it));
        case .UNCOMPRESSED_R16G16B16;
            target := cast(*[3] Half.Float16) bytes.data;
            for values {
                target[it_index][0] = Half.float32_to_float16(it.x);
                target[it_index][1] = Half.float32_to_float16(it.y);
                target[it_index][2] = Half.float32_to_float16(it.z);
            }
        case .UNCOMPRESSED_R16G16B16A16;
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
UNKNOWN_FORMAT :: "The pixel format is not one of the PixelFormat values.";
ONE_BIT_ALPHA_THRESHOLD : float32 : 50.0 / 255.0;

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

level_size :: (width: s64, height: s64, format: PixelFormat) -> s64 {
    if max(width, height) > MAX_IMAGE_BYTES return MAX_IMAGE_BYTES + 1;
    block := block_of(format);
    columns := max((width + block.edge - 1) / block.edge, block.least_per_axis);
    rows := max((height + block.edge - 1) / block.edge, block.least_per_axis);
    fits := columns * rows <= MAX_IMAGE_BYTES;
    return ifx fits then columns * rows * block.bytes else MAX_IMAGE_BYTES + 1;
}

span_error :: (bytes: [] u8, format: PixelFormat, count: s64) -> string {
    pixel_size := bytes_per_pixel(format);
    if !pixel_size {
        return ifx block_of(format).bytes then "Compressed pixels cannot be read or written one by one." else UNKNOWN_FORMAT;
    }
    if bytes.count / pixel_size < count return "There are fewer bytes than the pixels need.";
    return "";
}

gray :: (value: float32, alpha: float32 = 1) -> Vector4 {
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

luminance :: (value: Vector4) -> float32 {
    red, green, blue: float64 = value.x, value.y, value.z;
    return cast(float32) (red * 0.299 + green * 0.587 + blue * 0.114);
}
