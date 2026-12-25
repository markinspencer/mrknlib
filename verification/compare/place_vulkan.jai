place_mesh :: (storage: *Host_Buffer) -> string {
    placed: Host_Buffer;
    defer destroy_host_buffer(*placed);
    info: VkBufferCreateInfo = .{
        sType = .BUFFER_CREATE_INFO, size = xx storage.capacity, sharingMode = .EXCLUSIVE,
        usage = .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_DST_BIT
    };
    result := vkCreateBuffer(renderer.device, *info, null, *placed.buffer);
    if result != .SUCCESS return creation_failure("device mesh buffer creation", result, *placed.buffer);
    requirements: VkMemoryRequirements;
    vkGetBufferMemoryRequirements(renderer.device, placed.buffer, *requirements);
    error := allocate_memory(requirements, .DEVICE_LOCAL_BIT, *placed.memory);
    if error return error;
    result = vkBindBufferMemory(renderer.device, placed.buffer, placed.memory, 0);
    if result != .SUCCESS return failure("device mesh memory binding", result);
    placed.capacity = storage.capacity;

    error = begin_commands();
    if error return error;
    region: VkBufferCopy = .{size = xx storage.capacity};
    vkCmdCopyBuffer(renderer.commands, storage.buffer, placed.buffer, 1, *region);
    barrier: VkMemoryBarrier = .{
        sType = .MEMORY_BARRIER, srcAccessMask = .TRANSFER_WRITE_BIT,
        dstAccessMask = .VERTEX_ATTRIBUTE_READ_BIT | .INDEX_READ_BIT
    };
    vkCmdPipelineBarrier(renderer.commands, .TRANSFER_BIT, .VERTEX_INPUT_BIT, 0, 1, *barrier, 0, null, 0, null);
    submit: VkSubmitInfo = .{sType = .SUBMIT_INFO, commandBufferCount = 1, pCommandBuffers = *renderer.commands};
    error = submit_commands(*submit);
    if error return error;
    error = recycle_commands();
    if error return error;
    uploaded := storage.*;
    storage.* = placed;
    placed = uploaded;
    return "";
}
