encode_tga :: (image: Image) -> [] u8, error: string {
    if image.width > MOST_TGA_EDGE || image.height > MOST_TGA_EDGE {
        return .[], "A TGA image can have at most 65535 pixels on each edge.";
    }
    has_alpha := image.format == .GRAY_ALPHA8 || image.format == .RGBA8;
    is_gray := image.format == .GRAY8 || image.format == .GRAY_ALPHA8;
    channels := image.pixels.count / (cast(s64) image.width * image.height);

    bytes := NewArray(TGA_HEADER_SIZE + image.pixels.count, u8);
    bytes[2] = cast(u8) ifx is_gray then TGA_GRAY else TGA_COLOR;
    put_little16(bytes, 12, image.width);
    put_little16(bytes, 14, image.height);
    bytes[16] = cast(u8) (channels * 8);
    bytes[17] = cast(u8) (TGA_TOP_ROW_FIRST | ifx has_alpha then 8 else 0);

    pixels := array_view(bytes, TGA_HEADER_SIZE);
    memcpy(pixels.data, image.pixels.data, pixels.count);
    if !is_gray swap_red_and_blue(pixels, channels);
    return bytes, "";
}

swap_red_and_blue :: (pixels: [] u8, channels: s64) {
    at := 0;
    while at < pixels.count {
        pixels[at], pixels[at + 2] = pixels[at + 2], pixels[at];
        at += channels;
    }
}

#scope_file

#import "Basic";

TGA_HEADER_SIZE :: 18;
TGA_COLOR :: 2;
TGA_GRAY :: 3;
TGA_TOP_ROW_FIRST :: 0x20;
MOST_TGA_EDGE :: 65535;
