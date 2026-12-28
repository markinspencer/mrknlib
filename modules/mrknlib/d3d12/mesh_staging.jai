#scope_module

Mesh_Destination :: *ID3D12Resource;
Mesh_Region :: struct {
    srcOffset, dstOffset, size: u64;
}

begin_mesh_transfer :: reset_commands;

mesh_destination :: inline (mesh: *Mesh_Buffer) -> *ID3D12Resource {
    return mesh.storage;
}

Mesh_Staging :: struct {
    source, readback: *ID3D12Resource;
    mapped: *u8;
    capacity :: MESH_STAGE_BYTES;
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

record_mesh_copies :: (read: *ID3D12Resource = null) {
    using renderer.mesh_staging;
    if !count return;
    barriers: [copies.count] D3D12_RESOURCE_BARRIER;
    DRAW :: D3D12_RESOURCE_STATES.VERTEX_AND_CONSTANT_BUFFER | .INDEX_BUFFER | .NON_PIXEL_SHADER_RESOURCE | .PIXEL_SHADER_RESOURCE;
    for i: 0..count - 1 {
        copy := *copies[i];
        ID3D12GraphicsCommandList_CopyBufferRegion(renderer.commands, copy.destination, copy.region.dstOffset, source, copy.region.srcOffset, copy.region.size);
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
