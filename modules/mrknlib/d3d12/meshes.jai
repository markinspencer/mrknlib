create_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                arrays: Mesh_Arrays, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    if !mapped return stage_mesh(mesh, arrays);
    interleave_vertices(mapped, arrays, facts.vertex_count);
    for SEPARATE_ARRAYS write_array(mapped, mesh, it, 0, arrays[it]);
    return finish_mesh(mesh, mapped, arrays[renderer_types.MeshBuffer.INDICES]), "";
}

create_lit_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                    vertices: [] [8] float32, indices: [] u32, facts: Mesh_Facts) -> u64, string {
    mesh, mapped, error := prepare_mesh(window, drawable_width, drawable_height, facts);
    if error return 0, error;
    if !mapped {
        arrays: Mesh_Arrays;
        arrays[renderer_types.MeshBuffer.INDICES] = .{indices.count * size_of(u32), xx indices.data};
        return stage_mesh(mesh, arrays, vertices);
    }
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

update_mesh :: (id: u64, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8, facts: Mesh_Facts) -> error: string {
    error := wait_for_frame();
    if error return shutdown_after_error(error);
    mesh := find_mesh(id);
    fits := facts.array_bytes[buffer] == mesh.facts.array_bytes[buffer];
    if fits && !mesh.queued_id && !mesh.local error = change_mesh(mesh, buffer, offset, data, facts);
    else                                      error = change_a_new_version(id, buffer, offset, data, facts);
    return ifx error && renderer.retiring then shutdown_after_error(error) else error;
}

add_mesh_array :: (id: u64, buffer: renderer_types.MeshBuffer, data: [] u8) -> error: string {
    facts := find_mesh(id).facts;
    facts.array_bytes[buffer] = data.count;
    return update_mesh(id, buffer, 0, data, facts);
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
    local: bool;
    offsets: [renderer_types.MESH_BUFFERS] s64;
    arrays: [MESH_VIEWS] D3D12_VERTEX_BUFFER_VIEW;
    indices: D3D12_INDEX_BUFFER_VIEW;
    facts: Mesh_Facts;
}

MESH_VIEWS :: 1 + SEPARATE_ARRAYS.count;
POSITIONS_VIEW :: 0;
COLORS_VIEW :: 2;
#assert SEPARATE_ARRAYS[COLORS_VIEW - 1] == .COLOR;

prepare_mesh :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32, facts: Mesh_Facts)
                -> *Mesh_Buffer, mapped: *void, error: string {
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return null, null, error;
    mesh:, mapped:, error = new_mesh(facts, STAGE_MESHES && !facts.dynamic);
    if error && renderer.retiring error = shutdown_after_error(error);
    return mesh, mapped, error;
}

new_mesh :: (facts: Mesh_Facts, local: bool, id: u64 = 0) -> *Mesh_Buffer, mapped: *void, error: string {
    stride := ifx facts.lit then LIT_MESH_VERTEX_BYTES else MESH_VERTEX_BYTES;
    vertex_bytes := facts.vertex_count * stride;
    index_bytes := facts.index_count * size_of(u32);
    using renderer_types.MeshBuffer;
    offsets: [renderer_types.MESH_BUFFERS] s64;
    bytes := vertex_bytes;
    for SEPARATE_ARRAYS {
        offsets[it] = bytes;
        bytes += stored_bytes(it, facts.array_bytes[it]);
    }
    offsets[INDICES] = bytes;
    size := cast(u64) (bytes + index_bytes);
    storage: *ID3D12Resource;
    mapped: *void;
    error: string;
    if local {
        storage, error = create_local_mesh(size);
        if error && renderer.retiring return null, null, error;
    }
    if !storage {
        storage, error = mesh_resource(size, .UPLOAD, "writable mesh");
        if !error mapped, error = map_mesh(storage);
    }
    if error {
        release(storage);
        return null, null, error;
    }

    mesh := mesh_slot();
    address := ID3D12Resource_GetGPUVirtualAddress(storage);
    mesh.id = ifx id then id else renderer_types.take_ids();
    mesh.storage = storage;
    mesh.local = !mapped;
    mesh.offsets = offsets;
    mesh.facts = facts;
    mesh.arrays[POSITIONS_VIEW] = .{BufferLocation = address, SizeInBytes = xx vertex_bytes, StrideInBytes = xx stride};
    for SEPARATE_ARRAYS if facts.array_bytes[it] {
        array_bytes := stored_bytes(it, facts.array_bytes[it]);
        mesh.arrays[1 + it_index] = .{
            BufferLocation = address + cast(u64) offsets[it], SizeInBytes = xx array_bytes, StrideInBytes = xx (array_bytes / facts.vertex_count)
        };
    }
    mesh.indices = .{BufferLocation = address + cast(u64) offsets[INDICES], SizeInBytes = xx index_bytes, Format = .R32_UINT};
    return mesh, mapped, "";
}

map_mesh :: (storage: *ID3D12Resource, reads := false) -> mapped: *void, error: string {
    nothing: D3D12_RANGE;
    mapped: *void;
    hr := ID3D12Resource_Map(storage, 0, ifx reads then null else *nothing, *mapped);
    if hr >= 0 return mapped, "";
    if storage == renderer.mesh_staging.source return null, failure("Map mesh staging buffer", hr);
    if storage == renderer.mesh_staging.readback return null, failure("Map mesh readback buffer", hr);
    return null, failure("Map writable mesh buffer", hr);
}

write_array :: (mapped: *void, mesh: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8) {
    if !data.count return;
    using renderer_types.MeshBuffer;
    first_value := offset / size_of(float32);
    place := cast(*u8) mapped + mesh.offsets[buffer] + stored_bytes(buffer, offset);
    if buffer == {
        case .POSITION;
            write_values(mapped, MESH_VERTEX_BYTES, 3, first_value, data);
        case .TEXCOORD;
            write_values(cast(*u8) mapped + size_of([3] float32), MESH_VERTEX_BYTES, 2, first_value, data);
        case;
            put_array(place, buffer, data);
    }
}

change_mesh :: (mesh: *Mesh_Buffer, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8, facts: Mesh_Facts) -> error: string {
    mapped, error := map_mesh(mesh.storage);
    if error return error;
    defer ID3D12Resource_Unmap(mesh.storage, 0, null);
    write_array(mapped, mesh, buffer, offset, data);
    mesh.facts = facts;
    return "";
}

change_a_new_version :: (id: u64, buffer: renderer_types.MeshBuffer, offset: s64, data: [] u8, facts: Mesh_Facts) -> error: string {
    version, target, error := new_mesh(facts, false, id);
    if error return error;
    current := find_mesh(id);
    from := current.storage;
    if current.local {
        from, error = read_mesh(current);
        if error {
            destroy_mesh(version);
            return error;
        }
    }
    defer if from == renderer.mesh_staging.readback release_readback();
    source:, error = map_mesh(from, reads = true);
    if error {
        destroy_mesh(version);
        return error;
    }
    memcpy(target, source, current.arrays[POSITIONS_VIEW].SizeInBytes);
    for SEPARATE_ARRAYS copy_array(it, stored_bytes(it, current.facts.array_bytes[it]));
    copy_array(.INDICES, current.indices.SizeInBytes);
    write_array(target, version, buffer, offset, data);
    ID3D12Resource_Unmap(from, 0, null);
    ID3D12Resource_Unmap(version.storage, 0, null);
    current.id = 0;
    if !current.queued_id destroy_mesh(current);
    place_mesh(version);
    return "";

    copy_array :: (array: renderer_types.MeshBuffer, bytes: s64) #expand {
        memcpy(cast(*u8) `target + `version.offsets[array], cast(*u8) `source + `current.offsets[array], bytes);
    }
}

finish_mesh :: (mesh: *Mesh_Buffer, mapped: *void, indices: [] u8) -> id: u64 {
    memcpy(cast(*u8) mapped + mesh.offsets[renderer_types.MeshBuffer.INDICES], indices.data, indices.count);
    ID3D12Resource_Unmap(mesh.storage, 0, null);
    return number_mesh(mesh);
}

number_mesh :: (mesh: *Mesh_Buffer) -> u64 {
    place_mesh(mesh);
    return mesh.id;
}

place_mesh :: (mesh: *Mesh_Buffer) {
    if !renderer.mesh_slots.allocator.proc renderer.mesh_slots.allocator = context.default_allocator;
    table_set(*renderer.mesh_slots, mesh.id, mesh - renderer.meshes.data);
}

mesh_slot :: () -> *Mesh_Buffer {
    using renderer;
    for *mesh: meshes if !mesh.storage return mesh;
    if !meshes.data meshes.allocator = context.default_allocator;
    return array_add(*meshes);
}

find_mesh :: (id: u64) -> *Mesh_Buffer, slot: s64 {
    if renderer.retiring return null, 0;
    last := renderer.last_mesh;
    if id && last < renderer.meshes.count && renderer.meshes[last].id == id return *renderer.meshes[last], last;
    slot := table_find_pointer(*renderer.mesh_slots, id);
    if !slot return null, 0;
    renderer.last_mesh = slot.*;
    return *renderer.meshes[slot.*], slot.*;
}

destroy_mesh :: (mesh: *Mesh_Buffer) {
    if mesh.local discard_mesh_copy(mesh.storage);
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
    destroy_mesh_staging();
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
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *mesh.arrays[POSITIONS_VIEW]);
    }
    if batch.colored ID3D12GraphicsCommandList_IASetVertexBuffers(commands, VERTEX_COLORS, 1, *mesh.arrays[COLORS_VIEW]);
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

draw_shaded_mesh :: (call: Mesh_Draw, batch: Batch, copies: *D3D12_VERTEX_BUFFER_VIEW) {
    commands := renderer.commands;
    mesh := *renderer.meshes[call.slot];
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, SHADER_MESH, MESH_VIEWS, mesh.arrays.data);
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, *mesh.indices);
    if batch.instanced {
        ID3D12GraphicsCommandList_IASetVertexBuffers(commands, SHADER_COPIES, 1, copies);
        bytes := batch.count * copies.StrideInBytes;
        copies.BufferLocation += bytes;
        copies.SizeInBytes -= bytes;
    }
    ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, call.index_count, batch.count, 0, 0, 0);
}

#scope_file

#import "Basic";
#import "Hash_Table";
#import "d3d12";
SDL :: #import "Extensions/SDL3";
renderer_types :: #import "mrknlib/renderer_types";
