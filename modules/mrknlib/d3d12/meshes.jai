create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                vertices: [] [5] float32, indices: [] u32, bounds: [3] float32) -> u64, string {
    if last_mesh_id == 0xffffffffffffffff return 0, "No more mesh IDs are available.";
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return 0, error;

    vertex_bytes := vertices.count * size_of([5] float32);
    index_bytes := indices.count * size_of(u32);
    storage: *ID3D12Resource;
    storage, error = create_buffer(xx (vertex_bytes + index_bytes), .UPLOAD);
    if !error {
        mapped: *void;
        empty: D3D12_RANGE;
        hr := ID3D12Resource_Map(storage, 0, *empty, *mapped);
        if hr < 0 {
            error = failure("Map mesh upload", hr);
        } else {
            memcpy(mapped, vertices.data, vertex_bytes);
            memcpy(cast(*u8) mapped + vertex_bytes, indices.data, index_bytes);
            ID3D12Resource_Unmap(storage, 0, null);
        }
    }
    if error {
        release(storage);
        if renderer.retiring return 0, shutdown_after_error(error);
        return 0, error;
    }

    mesh := mesh_slot();
    address := ID3D12Resource_GetGPUVirtualAddress(storage);
    mesh.storage = storage;
    mesh.vertices = .{BufferLocation = address, SizeInBytes = xx vertex_bytes, StrideInBytes = size_of([5] float32)};
    mesh.indices = .{BufferLocation = address + cast(u64) vertex_bytes, SizeInBytes = xx index_bytes, Format = .R32_UINT};
    mesh.bounds = bounds;
    last_mesh_id += 1;
    mesh.id = last_mesh_id;
    return mesh.id, "";
}

mesh_bounds :: (id: u64) -> [3] float32, bool {
    mesh := find_mesh(id);
    if !mesh return .{}, false;
    return mesh.bounds, true;
}

queue_mesh :: (id: u64) {
    mesh := find_mesh(id);
    if mesh mesh.queued_id = id;
}

release_mesh :: (id: u64) -> bool {
    mesh := find_mesh(id);
    if !mesh return false;
    mesh.id = 0;
    if !mesh.queued_id && renderer.work == .IDLE destroy_mesh(mesh);
    return true;
}

#scope_file

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";

Mesh_Buffer :: struct {
    id, queued_id: u64;
    storage: *ID3D12Resource;
    vertices: D3D12_VERTEX_BUFFER_VIEW;
    indices: D3D12_INDEX_BUFFER_VIEW;
    bounds: [3] float32;
}

last_mesh_id: u64;

mesh_slot :: () -> *Mesh_Buffer {
    using renderer;
    for *mesh: meshes if !mesh.storage return mesh;
    if !meshes.data meshes.allocator = context.default_allocator;
    return array_add(*meshes);
}

find_mesh :: (id: u64, queued := false) -> *Mesh_Buffer {
    if !id || renderer.retiring return null;
    for *mesh: renderer.meshes {
        key := ifx queued then mesh.queued_id else mesh.id;
        if key == id return mesh;
    }
    return null;
}

destroy_mesh :: (mesh: *Mesh_Buffer) {
    release(mesh.storage);
    mesh.* = .{};
}

discard_meshes :: () {
    for *mesh: renderer.meshes {
        if !mesh.queued_id continue;
        mesh.queued_id = 0;
        if !mesh.id && renderer.work == .IDLE destroy_mesh(mesh);
    }
}

collect_meshes :: () {
    for *mesh: renderer.meshes if mesh.storage && !mesh.id && !mesh.queued_id destroy_mesh(mesh);
}

destroy_meshes :: () {
    for *mesh: renderer.meshes destroy_mesh(mesh);
    array_free(renderer.meshes);
}

draw_mesh :: (call: *Mesh_Draw, batch: Batch, instance_view: *D3D12_VERTEX_BUFFER_VIEW, native_draws: *s64) {
    INSTANCES_PER_DRAW :: 1024;
    commands := renderer.commands;
    mesh := find_mesh(call.mesh_id, queued = true);
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.vertices);
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);
    index_count := mesh.indices.SizeInBytes / size_of(u32);
    if !batch.instanced {
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, VERTEX_DATA, size_of(Mesh_Data) / 4, *call.data, 0);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, 1, 0, 0, 0);
        native_draws.* += 1;
        return;
    }

    remaining := batch.count;
    while remaining {
        count := min(remaining, INSTANCES_PER_DRAW);
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 1, 1, instance_view);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, index_count, count, 0, 0, 0);
        native_draws.* += 1;
        bytes := count * instance_view.StrideInBytes;
        instance_view.BufferLocation += bytes;
        instance_view.SizeInBytes -= bytes;
        remaining -= count;
    }
}
