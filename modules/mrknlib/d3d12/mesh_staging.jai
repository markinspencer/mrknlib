#scope_module

STAGE_MESHES :: #run use_mesh_staging(false);

Mesh_Copy :: struct {
    destination: *ID3D12Resource;
    src_offset, dst_offset, bytes: u64;
}

Mesh_Staging :: struct {
    source, readback: *ID3D12Resource;
    mapped: *u8;
    used: s64;
    copies: [256] Mesh_Copy;
    count: s64;
}

mesh_resource :: (size: u64, heap: D3D12_HEAP_TYPE, name: string) -> *ID3D12Resource, string {
    storage, error := create_buffer(size, heap);
    if error return null, tprint("% (% buffer)", error, name);
    return storage, "";
}

create_local_mesh :: (bytes: u64) -> *ID3D12Resource, string {
    using renderer.mesh_staging;
    if !source {
        error: string;
        source, error = mesh_resource(MESH_STAGE_BYTES, .UPLOAD, "mesh staging");
        if error return null, error;
        data:, error = map_mesh(source);
        if error {
            release(source);
            source = null;
            return null, error;
        }
        mapped = xx data;
    }
    return mesh_resource(bytes, .DEFAULT, "device mesh");
}

release_readback :: () {
    release(renderer.mesh_staging.readback);
    renderer.mesh_staging.readback = null;
}

destroy_mesh_staging :: () {
    using renderer.mesh_staging;
    if mapped ID3D12Resource_Unmap(source, 0, null);
    release(source);
    release_readback();
}

discard_mesh_copy :: (buffer: *ID3D12Resource) {
    using renderer.mesh_staging;
    for i: 0..count - 1 {
        if copies[i].destination != buffer continue;
        count -= 1;
        copies[i] = copies[count];
        if !count used = 0;
        return;
    }
}

record_mesh_copies :: (read: *ID3D12Resource = null) {
    using renderer.mesh_staging;
    if !count return;
    barriers: [copies.count] D3D12_RESOURCE_BARRIER;
    DRAW :: D3D12_RESOURCE_STATES.VERTEX_AND_CONSTANT_BUFFER | .INDEX_BUFFER | .NON_PIXEL_SHADER_RESOURCE | .PIXEL_SHADER_RESOURCE;
    for i: 0..count - 1 {
        copy := *copies[i];
        ID3D12GraphicsCommandList_CopyBufferRegion(renderer.commands, copy.destination, copy.dst_offset, source, copy.src_offset, copy.bytes);
        after := ifx copy.destination == read then D3D12_RESOURCE_STATES.COPY_SOURCE else DRAW;
        barriers[i].Type = .TRANSITION;
        barriers[i].Transition = .{copy.destination, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, .COPY_DEST, after};
    }
    ID3D12GraphicsCommandList_ResourceBarrier(renderer.commands, xx count, barriers.data);
    count = 0;
    used = 0;
}

finish_mesh_transfer :: () -> string {
    error := submit_commands();
    if !error error = wait_for_frame();
    return error;
}

mesh_range :: (mesh: *Mesh_Buffer, offset: s64, items: s64, stride: s64) -> *u8, amount: s64, error: string {
    using renderer.mesh_staging;
    if used + stride > MESH_STAGE_BYTES || count == copies.count {
        error := reset_commands();
        if error return null, 0, error;
        record_mesh_copies();
        error = finish_mesh_transfer();
        if error return null, 0, error;
    }
    if !count || copies[count - 1].destination != mesh.storage {
        copies[count] = .{mesh.storage, xx used, xx offset, 0};
        count += 1;
    }
    place := mapped + used;
    amount := min(items, (MESH_STAGE_BYTES - used) / stride);
    bytes := amount * stride;
    copies[count - 1].bytes += xx bytes;
    used += bytes;
    return place, amount, "";
}

read_mesh :: (mesh: *Mesh_Buffer) -> *ID3D12Resource, string {
    using renderer.mesh_staging;
    bytes := cast(u64) mesh.offsets[renderer_types.MeshBuffer.INDICES] + mesh.indices.SizeInBytes;
    error: string;
    readback, error = mesh_resource(bytes, .READBACK, "mesh readback");
    if error return null, error;
    error = reset_commands();
    if !error {
        record_mesh_copies(mesh.storage);
        ID3D12GraphicsCommandList_CopyBufferRegion(renderer.commands, readback, 0, mesh.storage, 0, bytes);
        error = finish_mesh_transfer();
    }
    if error renderer.retiring = true;
    return readback, error;
}

#scope_file

#import "Basic";
#import "d3d12";
renderer_types :: #import "mrknlib/renderer_types";
