#module_parameters(Color: Type);

#load "dxt.jai";
#load "etc.jai";

can_unpack :: (format: PixelFormat) -> bool {
    return format >= .COMPRESSED_DXT1_RGB && format <= .COMPRESSED_ETC2_EAC_RGBA;
}

unpack_level :: (blocks: *u8, format: PixelFormat, width: s64, height: s64, colors: *Color) {
    block := renderer_types.block_of(format);
    columns := renderer_types.blocks_across(block, width);
    rows := renderer_types.blocks_across(block, height);
    for row: 0..rows-1 for column: 0..columns-1 {
        unpacked := unpack_block(blocks + (row * columns + column) * block.bytes, format);
        left, top := column * EDGE, row * EDGE;
        visible := min(EDGE, width - left);
        for y: 0..min(EDGE, height - top)-1 {
            memcpy(colors + (top + y) * width + left, unpacked.data + y * EDGE, visible * size_of(Color));
        }
    }
}

#scope_module

EDGE :: 4;

to_byte :: (value: s64) -> u8 {
    return cast(u8) clamp(value, 0, 255);
}

#scope_file

unpack_block :: (block: *u8, format: PixelFormat) -> [16] Color {
    if format <= .COMPRESSED_DXT5_RGBA return unpack_dxt_block(block, format);
    return unpack_etc_block(block, format);
}

#import "Basic";
#import "Math";
renderer_types :: #import "mrknlib/renderer_types";
PixelFormat :: renderer_types.PixelFormat;
