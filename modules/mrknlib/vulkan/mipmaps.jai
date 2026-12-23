#scope_module

MAX_MIP_LEVELS :: 31;

mip_level_count :: (extent: VkExtent3D) -> u32 {
    longest := max(extent.width, extent.height);
    levels: u32 = 1;
    while longest > 1 {
        longest >>= 1;
        levels += 1;
    }
    return levels;
}

texture_copies :: (extent: VkExtent3D, levels: u32, copies: *VkBufferImageCopy) -> s64 {
    extent := extent;
    offset: u64;
    for level: 0..levels - 1 {
        copies[level] = .{bufferOffset = offset, imageExtent = extent,
                          imageSubresource = .{aspectMask = .COLOR_BIT, mipLevel = level, layerCount = 1}};
        bytes := cast(u64) extent.width * extent.height * 4;
        if bytes > 0x7fffffffffffffff - offset return 0;
        offset += bytes;
        extent.width = max(1, extent.width >> 1);
        extent.height = max(1, extent.height >> 1);
    }
    return xx offset;
}

build_mip_level :: (data: *u8, source: *VkBufferImageCopy, target: *VkBufferImageCopy) {
    source_pixels := data + cast(s64) source.bufferOffset;
    target_pixels := data + cast(s64) target.bufferOffset;
    sw, sh := cast(s64) source.imageExtent.width, cast(s64) source.imageExtent.height;
    tw, th := cast(s64) target.imageExtent.width, cast(s64) target.imageExtent.height;
    for y: 0..th - 1 {
        top, bottom := y * sh / th, (y + 1) * sh / th;
        for x: 0..tw - 1 {
            left, right := x * sw / tw, (x + 1) * sw / tw;
            count := (right - left) * (bottom - top);
            sum: [4] u32;
            for sy: top..bottom - 1 {
                for sx: left..right - 1 {
                    pixel := source_pixels + (sy * sw + sx) * 4;
                    for *channel, c: sum channel.* += pixel[c];
                }
            }
            output := target_pixels + (y * tw + x) * 4;
            for channel, c: sum output[c] = cast(u8) ((channel + count / 2) / count);
        }
    }
}

#scope_file

#import "Basic";
#import "Vulkan";
