create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                arrays: Mesh_Arrays, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    interleave_vertices(mapped, arrays, facts.vertex_count);
    return finish_mesh(mesh, mapped, arrays[renderer_types.MeshBuffer.INDICES]), "";
}

create_lit_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                    vertices: [] [8] float32, indices: [] u32, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    copy_lit_vertices(mapped, vertices);
    return finish_mesh(mesh, mapped, .{indices.count * size_of(u32), xx indices.data}), "";
}

mesh_facts :: (id: u64) -> *Mesh_Facts {
    mesh := find_mesh(id);
    return ifx mesh then *mesh.facts else null;
}

queue_mesh :: (id: u64) -> slot: s64 {
    mesh, slot := find_mesh(id);
    if mesh mesh.queued_id = id;
    return slot;
}

release_mesh :: (id: u64, lit := false) -> bool {
    mesh := find_mesh(id);
    if !mesh || mesh.facts.lit != lit return false;
    table_remove(*renderer.mesh_slots, id);
    mesh.id = 0;
    if !mesh.queued_id && renderer.work == .IDLE destroy_mesh(mesh);
    return true;
}

#scope_module

Mesh_Buffer :: struct {
    id, queued_id: u64;
    storage: *ID3D12Resource;
    vertices: D3D12_VERTEX_BUFFER_VIEW;
    indices: D3D12_INDEX_BUFFER_VIEW;
    facts: Mesh_Facts;
}

prepare_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, facts: Mesh_Facts)
                -> *Mesh_Buffer, mapped: *void, error: string {
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return null, null, error;

    stride := ifx facts.lit then LIT_MESH_VERTEX_BYTES else MESH_VERTEX_BYTES;
    vertex_bytes := facts.vertex_count * stride;
    index_bytes := facts.index_count * size_of(u32);
    storage: *ID3D12Resource;
    storage, error = create_buffer(xx (vertex_bytes + index_bytes), .UPLOAD);
    mapped: *void;
    if !error {
        empty: D3D12_RANGE;
        hr := ID3D12Resource_Map(storage, 0, *empty, *mapped);
        if hr < 0 error = failure("Map mesh upload", hr);
    }
    if error {
        release(storage);
        return null, null, ifx renderer.retiring then shutdown_after_error(error) else error;
    }

    mesh := mesh_slot();
    address := ID3D12Resource_GetGPUVirtualAddress(storage);
    mesh.storage = storage;
    mesh.facts = facts;
    mesh.vertices = .{BufferLocation = address, SizeInBytes = xx vertex_bytes, StrideInBytes = xx stride};
    mesh.indices = .{BufferLocation = address + cast(u64) vertex_bytes, SizeInBytes = xx index_bytes, Format = .R32_UINT};
    return mesh, mapped, "";
}

finish_mesh :: (mesh: *Mesh_Buffer, mapped: *void, indices: [] u8) -> id: u64 {
    memcpy(cast(*u8) mapped + mesh.vertices.SizeInBytes, indices.data, indices.count);
    ID3D12Resource_Unmap(mesh.storage, 0, null);
    mesh.id = renderer_types.take_ids();
    if !renderer.mesh_slots.allocator.proc renderer.mesh_slots.allocator = context.default_allocator;
    table_set(*renderer.mesh_slots, mesh.id, mesh - renderer.meshes.data);
    return mesh.id;
}

mesh_slot :: () -> *Mesh_Buffer {
    using renderer;
    for *mesh: meshes if !mesh.storage return mesh;
    if !meshes.data meshes.allocator = context.default_allocator;
    return array_add(*meshes);
}

find_mesh :: (id: u64) -> *Mesh_Buffer, slot: s64 {
    if renderer.retiring return null, 0;
    slot := table_find_pointer(*renderer.mesh_slots, id);
    if !slot return null, 0;
    return *renderer.meshes[slot.*], slot.*;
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
    deinit(*renderer.mesh_slots);
}

lost_meshes :: (draws: [] Mesh_Draw) -> error: string {
    for draws {
        kept := it.slot < renderer.meshes.count && renderer.meshes[it.slot].queued_id == it.mesh_id;
        if !kept return "Renderer reset before presentation. Recreate the meshes.";
    }
    return "";
}

draw_mesh :: (call: *Mesh_Draw, batch: Batch, instance_view: *D3D12_VERTEX_BUFFER_VIEW, square_view: *D3D12_VERTEX_BUFFER_VIEW, native_draws: *s64) {
    INSTANCES_PER_DRAW :: 1024;
    commands := renderer.commands;
    mesh := *renderer.meshes[call.slot];
    if batch.square {
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, square_view);
        square_view.BufferLocation += size_of(Square);
        square_view.SizeInBytes -= size_of(Square);
    } else {
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.vertices);
    }
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);
    if !batch.instanced {
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, VERTEX_DATA, size_of(Mesh_Data) / 4, *call.data, 0);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, 1, 0, 0, 0);
        native_draws.* += 1;
        return;
    }

    remaining := batch.count;
    while remaining {
        count := min(remaining, INSTANCES_PER_DRAW);
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 1, 1, instance_view);
        ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, count, 0, 0, 0);
        native_draws.* += 1;
        bytes := count * instance_view.StrideInBytes;
        instance_view.BufferLocation += bytes;
        instance_view.SizeInBytes -= bytes;
        remaining -= count;
    }
}

#scope_file

#import "Basic";
#import "Hash_Table";
#import "d3d12";
SDL :: #import "Extensions/SDL3";
renderer_types :: #import "mrknlib/renderer_types";
