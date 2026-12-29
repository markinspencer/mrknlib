decode_dds :: (bytes: [] u8, most_bytes: s64) -> Image, error: string, decoded_bytes: s64 = 0 {
    if bytes.count < DDS_HEADER_SIZE return .{}, DDS_CUT_SHORT;
    if little32(bytes, 4) != 124 || little32(bytes, 76) != 32 return .{}, "The DDS data has an unknown header.";
    if little32(bytes, 112) & DDS_VOLUME return .{}, "DDS volume textures are not supported.";

    layout, unknown := read_dds_layout(bytes);
    if unknown return .{}, unknown;
    height, width := little32(bytes, 12), little32(bytes, 16);
    levels := max(little32(bytes, 28), 1);
    if max(width, height, levels) > MOST_DDS_EDGE return .{}, "The DDS data has an impossible size.";
    size, size_error := get_pixel_data_size(xx width, xx height, layout.format, xx levels);
    if size_error return .{}, size_error;
    if bytes.count - DDS_HEADER_SIZE < size return .{}, DDS_CUT_SHORT;
    if size > most_bytes return .{}, TOO_MANY_BYTES, size;

    pixels := allocate_bytes(size);
    if !pixels return .{}, OUT_OF_MEMORY;
    memcpy(pixels.data, bytes.data + DDS_HEADER_SIZE, size);
    rearrange_dds_pixels(pixels, layout);
    return .{
        width = xx width,
        height = xx height,
        format = layout.format,
        mipmaps = xx levels,
        data = pixels,
        allocator = context.allocator
    }, "", size;
}

#scope_file

#import "Basic";
#import "Math";

DDS_HEADER_SIZE :: 128;
DDS_HAS_ALPHA :: 0x1;
DDS_HAS_CODE :: 0x4;
DDS_HAS_COLOR :: 0x40;
DDS_VOLUME :: 0x200000;
MOST_DDS_EDGE :: 0x7fff_ffff;
DDS_CUT_SHORT :: "The DDS data is cut short.";

Dds_Masks :: struct {
    bits: s64;
    red: s64;
    green: s64;
    blue: s64;
    alpha: s64;
}

Dds_Layout :: struct {
    masks: Dds_Masks;
    format: PixelFormat;
    is_opaque: bool;
}

DDS_LAYOUTS :: Dds_Layout.[
    .{.{16, 0xf800, 0x07e0, 0x001f, 0}, .UNCOMPRESSED_R5G6B5, false},
    .{.{16, 0x7c00, 0x03e0, 0x001f, 0x8000}, .UNCOMPRESSED_R5G5B5A1, false},
    .{.{16, 0x0f00, 0x00f0, 0x000f, 0xf000}, .UNCOMPRESSED_R4G4B4A4, false},
    .{.{24, 0xff0000, 0xff00, 0xff, 0}, .UNCOMPRESSED_R8G8B8, false},
    .{.{24, 0xff, 0xff00, 0xff0000, 0}, .UNCOMPRESSED_R8G8B8, false},
    .{.{32, 0xff0000, 0xff00, 0xff, 0xff000000}, .UNCOMPRESSED_R8G8B8A8, false},
    .{.{32, 0xff, 0xff00, 0xff0000, 0xff000000}, .UNCOMPRESSED_R8G8B8A8, false},
];

read_dds_layout :: (bytes: [] u8) -> Dds_Layout, error: string {
    flags := little32(bytes, 80);
    has_alpha := (flags & DDS_HAS_ALPHA) != 0;
    if flags & DDS_HAS_CODE {
        code := cast(string) array_view(bytes, 84, 4);
        if code == {
            case "DXT1"; return .{format = ifx has_alpha then PixelFormat.COMPRESSED_DXT1_RGBA else .COMPRESSED_DXT1_RGB}, "";
            case "DXT3"; return .{format = .COMPRESSED_DXT3_RGBA}, "";
            case "DXT5"; return .{format = .COMPRESSED_DXT5_RGBA}, "";
        }
        return .{}, "Only DDS blocks named DXT1, DXT3 or DXT5 are supported.";
    }
    masks := Dds_Masks.{little32(bytes, 88), little32(bytes, 92), little32(bytes, 96), little32(bytes, 100), little32(bytes, 104)};
    if flags & DDS_HAS_COLOR for DDS_LAYOUTS {
        has_same_colors := masks.bits == it.masks.bits && masks.red == it.masks.red && masks.green == it.masks.green
            && masks.blue == it.masks.blue;
        if !has_same_colors || (has_alpha && masks.alpha != it.masks.alpha) continue;
        layout := it;
        layout.is_opaque = !has_alpha && it.masks.alpha != 0;
        return layout, "";
    }
    return .{}, "The DDS data has an unsupported pixel layout.";
}

rearrange_dds_pixels :: (pixels: [] u8, layout: Dds_Layout) {
    using layout;
    if masks.bits == 16 && masks.alpha {
        alpha_bits := ifx format == .UNCOMPRESSED_R5G5B5A1 then cast(u16) 1 else 4;
        values: [] u16 = .{pixels.count / 2, cast(*u16) pixels.data};
        for * values {
            value := ifx is_opaque then it.* | cast(u16) masks.alpha else it.*;
            it.* = (value << alpha_bits) | (value >> (16 - alpha_bits));
        }
        return;
    }
    channels := masks.bits / 8;
    is_blue_first := masks.blue == 0xff;
    if channels >= 3 && is_blue_first swap_red_and_blue(pixels, channels);
    if !is_opaque return;
    at := 3;
    while at < pixels.count {
        pixels[at] = 255;
        at += 4;
    }
}
