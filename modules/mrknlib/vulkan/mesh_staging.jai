#scope_module

Mesh_Destination :: VkBuffer;
Mesh_Region :: VkBufferCopy;
begin_mesh_transfer :: begin_commands;

mesh_destination :: inline (mesh: *Mesh_Buffer) -> VkBuffer {
    return mesh.buffer;
}

Mesh_Staging :: struct {
    using source: Host_Buffer;
    used: s64;
    copies: [256] Mesh_Copy;
    count: s64;
}

create_local_mesh :: (storage: *Host_Buffer, bytes: s64) -> string {
    source := *renderer.mesh_staging.source;
    if !source.buffer {
        error := create_host_buffer(source, MESH_STAGE_BYTES, .TRANSFER_SRC_BIT);
        if error {
            destroy_host_buffer(source);
            return error;
        }
    }
    return create_buffer(storage, bytes, .VERTEX_BUFFER_BIT | .INDEX_BUFFER_BIT | .TRANSFER_DST_BIT | .TRANSFER_SRC_BIT,
                         .DEVICE_LOCAL_BIT);
}

record_mesh_copies :: () {
    using renderer.mesh_staging;
    if !count return;
    for i: 0..count - 1 {
        copy := *copies[i];
        vkCmdCopyBuffer(renderer.commands, source.buffer, copy.destination, 1, *copy.region);
    }
    barrier: VkMemoryBarrier = .{
        sType = .MEMORY_BARRIER, srcAccessMask = .TRANSFER_WRITE_BIT,
        dstAccessMask = .VERTEX_ATTRIBUTE_READ_BIT | .INDEX_READ_BIT
    };
    vkCmdPipelineBarrier(renderer.commands, .TRANSFER_BIT, .VERTEX_INPUT_BIT, 0, 1, *barrier, 0, null, 0, null);
    count = 0;
    used = 0;
}

finish_mesh_transfer :: () -> string {
    submit: VkSubmitInfo = .{sType = .SUBMIT_INFO, commandBufferCount = 1, pCommandBuffers = *renderer.commands};
    error := submit_commands(*submit);
    if !error error = recycle_commands();
    return error;
}

read_mesh :: (source: *Mesh_Buffer, target: *Mesh_Buffer) -> string {
    error := begin_commands();
    if error return error;
    record_mesh_copies();
    before: VkMemoryBarrier = .{sType = .MEMORY_BARRIER, srcAccessMask = .TRANSFER_WRITE_BIT, dstAccessMask = .TRANSFER_READ_BIT};
    vkCmdPipelineBarrier(renderer.commands, .TRANSFER_BIT, .TRANSFER_BIT, 0, 1, *before, 0, null, 0, null);
    region: VkBufferCopy = .{size = xx source.capacity};
    vkCmdCopyBuffer(renderer.commands, source.buffer, target.buffer, 1, *region);
    after: VkMemoryBarrier = .{
        sType = .MEMORY_BARRIER, srcAccessMask = .TRANSFER_WRITE_BIT,
        dstAccessMask = .HOST_READ_BIT | .VERTEX_ATTRIBUTE_READ_BIT | .INDEX_READ_BIT
    };
    vkCmdPipelineBarrier(renderer.commands, .TRANSFER_BIT, .HOST_BIT | .VERTEX_INPUT_BIT, 0, 1, *after, 0, null, 0, null);
    return finish_mesh_transfer();
}

#scope_file

#import "Basic";
#import "Vulkan";
