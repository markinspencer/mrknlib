trace_mesh_source :: inline () -> *void {
    return renderer.mesh_staging.source;
}

traced_ID3D12GraphicsCommandList_CopyBufferRegion :: (commands: *ID3D12GraphicsCommandList, target: *ID3D12Resource,
                                                      destination: u64, source: *ID3D12Resource, start: u64, size: u64) {
    print("TRACE mesh_copy % % % % % %\n", commands, source, target, start, destination, size);
    ID3D12GraphicsCommandList_CopyBufferRegion(commands, target, destination, source, start, size);
}


traced_ID3D12Device_CreateGraphicsPipelineState :: (device: *ID3D12Device, desc: *D3D12_GRAPHICS_PIPELINE_STATE_DESC,
                                                    iid: *Win.IID, pipeline: **void) -> s32 {
    hr := ID3D12Device_CreateGraphicsPipelineState(device, desc, iid, pipeline);
    if hr < 0 return hr;
    print("TRACE pipeline %", pipeline.*);
    for index: 0..cast(s64) desc.InputLayout.NumElements - 1 {
        element := *desc.InputLayout.pInputElementDescs[index];
        print(" %:%", element.InputSlot, cast(s32) element.InputSlotClass);
    }
    print("\n");
    return hr;
}

traced_ID3D12GraphicsCommandList_Reset :: (commands: *ID3D12GraphicsCommandList, allocator: *ID3D12CommandAllocator,
                                           pipeline: *ID3D12PipelineState) -> s32 {
    hr := ID3D12GraphicsCommandList_Reset(commands, allocator, pipeline);
    print("TRACE begin % % %\n", commands, hr, pipeline);
    return hr;
}

traced_ID3D12GraphicsCommandList_Close :: (commands: *ID3D12GraphicsCommandList) -> s32 {
    hr := ID3D12GraphicsCommandList_Close(commands);
    print("TRACE close % %\n", commands, hr);
    return hr;
}

traced_ID3D12CommandQueue_ExecuteCommandLists :: (queue: *ID3D12CommandQueue, count: u32, lists: **ID3D12CommandList) {
    print("TRACE execute");
    for index: 0..cast(s64) count - 1 print(" %", lists[index]);
    print("\n");
    ID3D12CommandQueue_ExecuteCommandLists(queue, count, lists);
}

traced_ID3D12GraphicsCommandList_SetPipelineState :: (commands: *ID3D12GraphicsCommandList, pipeline: *ID3D12PipelineState) {
    print("TRACE select % %\n", commands, pipeline);
    ID3D12GraphicsCommandList_SetPipelineState(commands, pipeline);
}

traced_ID3D12GraphicsCommandList_IASetVertexBuffers :: (commands: *ID3D12GraphicsCommandList, first: u32, count: u32,
                                                        views: *D3D12_VERTEX_BUFFER_VIEW) {
    print("TRACE vertex_buffers % %", commands, first);
    for index: 0..cast(s64) count - 1 print(" %", ifx views then views[index].BufferLocation else 0);
    print("\n");
    if views for index: 0..cast(s64) count - 1
        if views[index].BufferLocation && !views[index].StrideInBytes print("TRACE repeated % %\n", commands, first + xx index);
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, first, count, views);
}

traced_ID3D12GraphicsCommandList_IASetIndexBuffer :: (commands: *ID3D12GraphicsCommandList, view: *D3D12_INDEX_BUFFER_VIEW) {
    print("TRACE index_buffer % %\n", commands, ifx view then view.BufferLocation else 0);
    ID3D12GraphicsCommandList_IASetIndexBuffer(commands, view);
}

traced_ID3D12GraphicsCommandList_DrawInstanced :: (commands: *ID3D12GraphicsCommandList, vertices: u32, instances: u32,
                                                   first_vertex: u32, first_instance: u32) {
    print("TRACE vertices % % % % %\n", commands, vertices, instances, first_vertex, first_instance);
    ID3D12GraphicsCommandList_DrawInstanced(commands, vertices, instances, first_vertex, first_instance);
}

traced_ID3D12GraphicsCommandList_DrawIndexedInstanced :: (commands: *ID3D12GraphicsCommandList, indices: u32, instances: u32,
                                                          first_index: u32, base_vertex: s32, first_instance: u32) {
    print("TRACE indexed % % % % % %\n", commands, indices, instances, first_index, base_vertex, first_instance);
    ID3D12GraphicsCommandList_DrawIndexedInstanced(commands, indices, instances, first_index, base_vertex, first_instance);
}
