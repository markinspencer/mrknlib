NATIVE_MESH_BINDING :: 2;

counted_vkAllocateMemory :: (device: VkDevice, info: *VkMemoryAllocateInfo, allocator: *VkAllocationCallbacks,
                             memory: *VkDeviceMemory) -> VkResult {
    result := vkAllocateMemory(device, info, allocator, memory);
    if result == .SUCCESS native_allocated(cast,no_check(u64) memory.*, xx info.allocationSize, info.memoryTypeIndex);
    return result;
}

counted_vkFreeMemory :: (device: VkDevice, memory: VkDeviceMemory, allocator: *VkAllocationCallbacks) {
    native_freed(native_index(cast,no_check(u64) memory));
    vkFreeMemory(device, memory, allocator);
}

counted_vkBindBufferMemory :: (device: VkDevice, buffer: VkBuffer, memory: VkDeviceMemory, offset: VkDeviceSize) -> VkResult {
    index := native_index(cast,no_check(u64) memory);
    if index >= 0 native.allocations[index].buffer = cast,no_check(u64) buffer;
    return vkBindBufferMemory(device, buffer, memory, offset);
}

counted_vkMapMemory :: (device: VkDevice, memory: VkDeviceMemory, offset: VkDeviceSize, size: VkDeviceSize,
                        flags: VkMemoryMapFlags, data: **void) -> VkResult {
    result := vkMapMemory(device, memory, offset, size, flags, data);
    if result == .SUCCESS native_mapped(native_index(cast,no_check(u64) memory));
    return result;
}

counted_vkUnmapMemory :: (device: VkDevice, memory: VkDeviceMemory) {
    native_unmapped(native_index(cast,no_check(u64) memory));
    vkUnmapMemory(device, memory);
}

counted_vkCmdCopyBuffer :: (commands: VkCommandBuffer, source: VkBuffer, target: VkBuffer, count: u32, regions: *VkBufferCopy) {
    native.work.copies += 1;
    for 0..cast(s64) count - 1 native.work.copied_buffer_bytes += xx regions[it].size;
    vkCmdCopyBuffer(commands, source, target, count, regions);
}

counted_vkCmdCopyBufferToImage :: (commands: VkCommandBuffer, source: VkBuffer, target: VkImage, layout: VkImageLayout,
                                   count: u32, regions: *VkBufferImageCopy) {
    native_image_copied(count, regions);
    vkCmdCopyBufferToImage(commands, source, target, layout, count, regions);
}

counted_vkCmdCopyImageToBuffer :: (commands: VkCommandBuffer, source: VkImage, layout: VkImageLayout, target: VkBuffer,
                                   count: u32, regions: *VkBufferImageCopy) {
    native_image_copied(count, regions);
    vkCmdCopyImageToBuffer(commands, source, layout, target, count, regions);
}

counted_vkCreateGraphicsPipelines :: (device: VkDevice, cache: VkPipelineCache, count: u32, infos: *VkGraphicsPipelineCreateInfo,
                                      allocator: *VkAllocationCallbacks, pipelines: *VkPipeline) -> VkResult {
    native.work.pipelines += count;
    return vkCreateGraphicsPipelines(device, cache, count, infos, allocator, pipelines);
}

counted_vkCmdBindVertexBuffers :: (commands: VkCommandBuffer, first: u32, count: u32, buffers: *VkBuffer, offsets: *VkDeviceSize) {
    native.work.vertex_bindings += 1;
    if native.traced_frame && first <= NATIVE_MESH_BINDING && NATIVE_MESH_BINDING < first + count {
        native.vertices = native_buffer_index(buffers[NATIVE_MESH_BINDING - first]);
    }
    vkCmdBindVertexBuffers(commands, first, count, buffers, offsets);
}

counted_vkCmdBindIndexBuffer :: (commands: VkCommandBuffer, buffer: VkBuffer, offset: VkDeviceSize, type: VkIndexType) {
    native.work.index_bindings += 1;
    if native.traced_frame {
        native.indices = native_buffer_index(buffer);
        native.index_offset = xx offset;
    }
    vkCmdBindIndexBuffer(commands, buffer, offset, type);
}

counted_vkCmdDraw :: (commands: VkCommandBuffer, vertices: u32, instances: u32, first_vertex: u32, first_instance: u32) {
    native.work.plain_draws += 1;
    vkCmdDraw(commands, vertices, instances, first_vertex, first_instance);
}

counted_vkCmdDrawIndexed :: (commands: VkCommandBuffer, count: u32, instances: u32, first_index: u32, base_vertex: s32,
                             first_instance: u32) {
    native_drawn(count, instances);
    vkCmdDrawIndexed(commands, count, instances, first_index, base_vertex, first_instance);
}

native_image_copied :: (count: u32, regions: *VkBufferImageCopy) {
    RGBA_BYTES :: 4;
    native.work.copies += 1;
    for 0..cast(s64) count - 1 {
        extent := regions[it].imageExtent;
        layers := regions[it].imageSubresource.layerCount;
        native.work.copied_image_bytes += cast(s64) extent.width * extent.height * extent.depth * layers * RGBA_BYTES;
    }
}

native_memory: VkPhysicalDeviceMemoryProperties;

counted_vkGetPhysicalDeviceMemoryProperties :: (physical: VkPhysicalDevice, properties: *VkPhysicalDeviceMemoryProperties) {
    vkGetPhysicalDeviceMemoryProperties(physical, properties);
    native_memory = properties.*;
}

native_device_local :: (kind: s64) -> bool {
    return (native_memory.memoryTypes[kind].propertyFlags & .DEVICE_LOCAL_BIT) != 0;
}

native_buffer_index :: (buffer: VkBuffer) -> s64 {
    handle := cast,no_check(u64) buffer;
    for *entry, index: native.allocations if entry.live && entry.buffer == handle return index;
    return -1;
}
