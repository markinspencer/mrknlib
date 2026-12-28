#scope_module

STAGE_MESHES :: #run use_mesh_staging();

use_mesh_staging :: () -> bool {
    Compiler :: #import "Compiler";
    stage := true;
    for arg: Compiler.get_build_options().compile_time_command_line {
        if arg == "force_mesh_staging" return true;
        if arg == "host_mesh_storage" stage = false;
    }
    return stage;
}

MESH_STAGE_BYTES :: 16 * 1024 * 1024;

Mesh_Copy :: struct {
    destination: VkBuffer;
    region: VkBufferCopy;
}

Mesh_Staging :: struct {
    source: Host_Buffer;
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

discard_mesh_copy :: (buffer: VkBuffer) {
    using renderer.mesh_staging;
    for i: 0..count - 1 {
        if copies[i].destination != buffer continue;
        count -= 1;
        copies[i] = copies[count];
        if !count used = 0;
        return;
    }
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

mesh_range :: (mesh: *Mesh_Buffer, offset: s64, items: s64, stride: s64) -> *u8, amount: s64, error: string {
    using renderer.mesh_staging;
    if used + stride > source.capacity || count == copies.count {
        error := begin_commands();
        if error return null, 0, error;
        record_mesh_copies();
        error = finish_mesh_transfer();
        if error return null, 0, error;
    }
    if !count || copies[count - 1].destination != mesh.buffer {
        copies[count] = .{mesh.buffer, .{srcOffset = xx used, dstOffset = xx offset}};
        count += 1;
    }
    place := cast(*u8) source.mapped + used;
    amount := min(items, (source.capacity - used) / stride);
    bytes := amount * stride;
    copies[count - 1].region.size += xx bytes;
    used += bytes;
    return place, amount, "";
}

stage_mesh :: (mesh: *Mesh_Buffer, arrays: Mesh_Arrays, vertices: [] [8] float32 = .{}) -> u64, string {
    using renderer_types.MeshBuffer;
    stride := ifx mesh.facts.lit then LIT_MESH_VERTEX_BYTES else MESH_VERTEX_BYTES;
    first: s64;
    while first < mesh.facts.vertex_count {
        place, amount, error := mesh_range(mesh, first * stride, mesh.facts.vertex_count - first, stride);
        if error return 0, shutdown_after_error(error);
        if mesh.facts.lit copy_lit_vertices(place, .{amount, vertices.data + first});
        else interleave_vertices(place, arrays, amount, first);
        first += amount;
    }
    for SEPARATE_ARRAYS {
        error := stage_array(mesh, it, arrays[it]);
        if error return 0, shutdown_after_error(error);
    }
    error := stage_array(mesh, .INDICES, arrays[INDICES]);
    if error return 0, shutdown_after_error(error);
    return number_mesh(mesh), "";
}

stage_array :: (mesh: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, data: [] u8) -> string {
    if !data.count return "";
    step: s64 = ifx buffer == .BONEINDICES then 1 else 4;
    first: s64;
    while first < data.count {
        offset := mesh.offsets[buffer] + stored_bytes(buffer, first);
        place, amount, error := mesh_range(mesh, offset, (data.count - first) / step, 4);
        if error return error;
        put_array(place, buffer, .{amount * step, data.data + first});
        first += amount * step;
    }
    return "";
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
renderer_types :: #import "mrknlib/renderer_types";
