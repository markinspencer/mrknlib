#load "../mipmaps.jai";

#scope_module

MAX_MIP_LEVELS :: 31;

texture_copies :: (texture: *Texture_Image, levels: u32, copies: *VkBufferImageCopy) -> s64 {
    extent := texture.extent;
    offset: u64;
    block := renderer_types.block_of(texture.pixel_format);
    for level: 0..levels - 1 {
        copies[level] = .{bufferOffset = offset, imageExtent = extent,
                          imageSubresource = .{aspectMask = .COLOR_BIT, mipLevel = level, layerCount = texture.layers}};
        blocks := renderer_types.blocks_across(block, extent.width) * renderer_types.blocks_across(block, extent.height);
        bytes := cast(u64) (blocks * block.bytes) * texture.layers;
        if bytes > 0x7fffffffffffffff - offset return 0;
        offset += bytes;
        extent.width = max(1, extent.width >> 1);
        extent.height = max(1, extent.height >> 1);
    }
    return xx offset;
}

packed_level :: (data: *void, copy: VkBufferImageCopy, channels: s64) -> Mip_Level {
    width := cast(s64) copy.imageExtent.width;
    return .{cast(*u8) data + cast(s64) copy.bufferOffset, width, copy.imageExtent.height, width * channels};
}

build_float_mip_level :: (data: *void, source: VkBufferImageCopy, target: VkBufferImageCopy) {
    Pixel :: [4] Half.Float16;
    source_pixels := cast(*Pixel) (cast(*u8) data + cast(s64) source.bufferOffset);
    target_pixels := cast(*Pixel) (cast(*u8) data + cast(s64) target.bufferOffset);
    source_width, source_height: s64 = source.imageExtent.width, source.imageExtent.height;
    width, height: s64 = target.imageExtent.width, target.imageExtent.height;
    for y: 0..height - 1 {
        top, bottom := y * source_height / height, (y + 1) * source_height / height;
        for x: 0..width - 1 {
            left, right := x * source_width / width, (x + 1) * source_width / width;
            sum: [4] float64;
            for sy: top..bottom - 1 for sx: left..right - 1 {
                color := *source_pixels[sy * source_width + sx];
                for *channel, c: sum channel.* += ifx c == 3 then min(color.*[c], 1) else color.*[c];
            }
            count := cast(float64) ((right - left) * (bottom - top));
            for channel, c: sum target_pixels[y * width + x][c] = Half.float32_to_float16(cast(float32) (channel / count));
        }
    }
}

#scope_file

#import "Basic";
Half :: #import "Float16";
renderer_types :: #import "mrknlib/renderer_types";
#import "Vulkan";
