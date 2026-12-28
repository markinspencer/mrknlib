Native_Win :: #import "Windows";

NATIVE_MESH_SLOT :: 0;

counted_ID3D12Device_CreateCommittedResource :: (device: *ID3D12Device, properties: *D3D12_HEAP_PROPERTIES, flags: D3D12_HEAP_FLAGS,
                                                 desc: *D3D12_RESOURCE_DESC, state: D3D12_RESOURCE_STATES,
                                                 clear: *D3D12_CLEAR_VALUE, iid: *Native_Win.IID, resource: **void) -> s32 {
    hr := ID3D12Device_CreateCommittedResource(device, properties, flags, desc, state, clear, iid, resource);
    if hr < 0 return hr;
    info: D3D12_RESOURCE_ALLOCATION_INFO;
    ID3D12Device_GetResourceAllocationInfo(device, *info, 0, 1, desc);
    entry := native_allocated(cast,no_check(u64) resource.*, xx info.SizeInBytes, xx properties.Type);
    if desc.Dimension == .BUFFER entry.address = ID3D12Resource_GetGPUVirtualAddress(cast(*ID3D12Resource) resource.*);
    return hr;
}

counted_IUnknown_Release :: (object: *Native_Win.IUnknown) -> u32 {
    index := native_index(cast,no_check(u64) object);
    remaining := Native_Win.IUnknown_Release(object);
    if !remaining native_freed(index);
    return remaining;
}

counted_ID3D12Resource_Map :: (resource: *ID3D12Resource, part: u32, range: *D3D12_RANGE, data: **void) -> s32 {
    hr := ID3D12Resource_Map(resource, part, range, data);
    if hr >= 0 native_mapped(native_index(cast,no_check(u64) resource));
    return hr;
}

counted_ID3D12Resource_Unmap :: (resource: *ID3D12Resource, part: u32, range: *D3D12_RANGE) {
    native_unmapped(native_index(cast,no_check(u64) resource));
    ID3D12Resource_Unmap(resource, part, range);
}

counted_ID3D12GraphicsCommandList_CopyBufferRegion :: (commands: *ID3D12GraphicsCommandList, target: *ID3D12Resource, target_offset: u64,
                                                       source: *ID3D12Resource, source_offset: u64, bytes: u64) {
    native.work.copies += 1;
    native.work.copied_buffer_bytes += xx bytes;
    ID3D12GraphicsCommandList_CopyBufferRegion(commands, target, target_offset, source, source_offset, bytes);
}

counted_ID3D12GraphicsCommandList_CopyTextureRegion :: (commands: *ID3D12GraphicsCommandList, target: *D3D12_TEXTURE_COPY_LOCATION,
                                                        x: u32, y: u32, z: u32, source: *D3D12_TEXTURE_COPY_LOCATION, box: *D3D12_BOX) {
    buffer := ifx source.Type == .PLACED_FOOTPRINT then source else target;
    assert(!box && buffer.Type == .PLACED_FOOTPRINT, "only whole footprint copies are counted");
    footprint := buffer.PlacedFootprint.Footprint;
    pixel_bytes := ifx footprint.Format == .R16G16B16A16_FLOAT then 8 else 4;
    native.work.copies += 1;
    native.work.copied_image_bytes += cast(s64) footprint.Width * footprint.Height * footprint.Depth * pixel_bytes;
    ID3D12GraphicsCommandList_CopyTextureRegion(commands, target, x, y, z, source, box);
}

counted_ID3D12Device_CreateGraphicsPipelineState :: (device: *ID3D12Device, desc: *D3D12_GRAPHICS_PIPELINE_STATE_DESC,
                                                     iid: *Native_Win.IID, pipeline: **void) -> s32 {
    native.work.pipelines += 1;
    return ID3D12Device_CreateGraphicsPipelineState(device, desc, iid, pipeline);
}

counted_ID3D12GraphicsCommandList_IASetVertexBuffers :: (commands: *ID3D12GraphicsCommandList, first: u32, count: u32,
                                                         views: *D3D12_VERTEX_BUFFER_VIEW) {
    native.work.vertex_bindings += 1;
    if native.traced_frame && first == NATIVE_MESH_SLOT native.vertices = native_address_index(views[0].BufferLocation);
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, first, count, views);
}

counted_ID3D12GraphicsCommandList_IASetIndexBuffer :: (commands: *ID3D12GraphicsCommandList, view: *D3D12_INDEX_BUFFER_VIEW) {
    native.work.index_bindings += 1;
    if native.traced_frame {
        native.indices = native_address_index(view.BufferLocation);
        if native.indices >= 0 native.index_offset = xx (view.BufferLocation - native.allocations[native.indices].address);
    }
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, view);
}

counted_ID3D12GraphicsCommandList_DrawInstanced :: (commands: *ID3D12GraphicsCommandList, vertices: u32, instances: u32,
                                                    first_vertex: u32, first_instance: u32) {
    native.work.plain_draws += 1;
    ID3D12GraphicsCommandList_DrawInstanced(commands, vertices, instances, first_vertex, first_instance);
}

counted_ID3D12GraphicsCommandList_DrawIndexedInstanced :: (commands: *ID3D12GraphicsCommandList, count: u32, instances: u32,
                                                           first_index: u32, base_vertex: s32, first_instance: u32) {
    native_drawn(count, instances);
    ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, count, instances, first_index, base_vertex, first_instance);
}

native_device_local :: (kind: s64) -> bool {
    return kind == xx D3D12_HEAP_TYPE.DEFAULT;
}

native_address_index :: (address: u64) -> s64 {
    for *entry, index: native.allocations {
        if entry.live && entry.address && entry.address <= address && address < entry.address + cast(u64) entry.bytes return index;
    }
    return -1;
}
