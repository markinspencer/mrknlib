#load "../mipmaps.jai";

#scope_module

MAX_MIP_LEVELS :: 31;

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

packed_level :: (data: *void, copy: VkBufferImageCopy) -> Mip_Level {
    width := cast(s64) copy.imageExtent.width;
    return .{cast(*u8) data + cast(s64) copy.bufferOffset, width, copy.imageExtent.height, width * 4};
}

#scope_file

#import "Basic";
#import "Vulkan";
