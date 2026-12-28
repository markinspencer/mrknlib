SIDE :: 16;

Corner :: struct {
    position: Vector3;
    texcoord: Vector2;
    normal := Vector3.{0, 0, 1};
    color := u8.[255, 255, 255, 255];
    tangent := Vector4.{1, 0, 0, 1};
    texcoord2: Vector2;
    bones, weights: Vector4;
    transform := Vector4.[.{1, 0, 0, 0}, .{0, 1, 0, 0}, .{0, 0, 1, 0}, .{0, 0, 0, 1}];
    tint := u8.[255, 255, 255, 255];
}

Picture :: [SIDE] [SIDE] [4] u8;

Translated :: struct {
    program: *programs.Program;
    code: translator.Shader_Code;
}

open_device :: (software: bool) {
    debug: *ID3D12Debug;
    accept(D3D12GetDebugInterface(#run guid_from_text(ID3D12Debug_UUID), xx *debug), "the debug layer of Windows");
    ID3D12Debug_EnableDebugLayer(debug);
    IUnknown_Release(debug);
    adapter: *IDXGIAdapter1;
    if software {
        factory: *IDXGIFactory4;
        accept(CreateDXGIFactory2(0, #run guid_from_text(IDXGIFactory4_UUID), xx *factory), "CreateDXGIFactory2");
        iid := #run guid_from_text(IDXGIAdapter1_UUID);
        accept(IDXGIFactory4_EnumWarpAdapter(factory, *iid, xx *adapter), "EnumWarpAdapter");
    }
    accept(D3D12CreateDevice(xx adapter, D3D_FEATURE_LEVEL._11_0, #run guid_from_text(ID3D12Device_UUID), xx *device), "D3D12CreateDevice");
    iid := #run guid_from_text(ID3D12InfoQueue_UUID);
    accept(IUnknown_QueryInterface(device, *iid, xx *messages), "ID3D12InfoQueue");
    queue_desc := D3D12_COMMAND_QUEUE_DESC.{Type = .DIRECT};
    make(ID3D12Device_CreateCommandQueue, *queue_desc, ID3D12CommandQueue_UUID, *queue);
    iid = #run guid_from_text(ID3D12CommandAllocator_UUID);
    accept(ID3D12Device_CreateCommandAllocator(device, .DIRECT, *iid, xx *allocator), "CreateCommandAllocator");
    iid = #run guid_from_text(ID3D12GraphicsCommandList_UUID);
    accept(ID3D12Device_CreateCommandList(device, 0, .DIRECT, allocator, null, *iid, xx *commands), "CreateCommandList");
    iid = #run guid_from_text(ID3D12Fence_UUID);
    accept(ID3D12Device_CreateFence(device, 0, .NONE, *iid, xx *fence), "CreateFence");
    heap := D3D12_DESCRIPTOR_HEAP_DESC.{Type = .RTV, NumDescriptors = 1};
    make(ID3D12Device_CreateDescriptorHeap, *heap, ID3D12DescriptorHeap_UUID, *views);
    create_root();
}

make_pipeline :: (using translated: Translated) -> *ID3D12PipelineState {
    elements: [..] D3D12_INPUT_ELEMENT_DESC;
    elements.allocator = temp;
    for input: program.inputs for ATTRIBUTES if it.name == input.name for row: 0..it.rows - 1 {
        array_add(*elements, .{SemanticName = temp_c_string(translator.INPUT_SEMANTIC), SemanticIndex = xx (input.place + row), Format = it.format,
                               AlignedByteOffset = xx (it.offset + row * size_of(Vector4))});
    }
    desc := D3D12_GRAPHICS_PIPELINE_STATE_DESC.{pRootSignature = root, SampleMask = 0xffff_ffff, PrimitiveTopologyType = .TRIANGLE, NumRenderTargets = 1};
    desc.VS = .{code.stages[0].data, xx code.stages[0].count};
    desc.PS = .{code.stages[1].data, xx code.stages[1].count};
    desc.BlendState.RenderTarget[0].RenderTargetWriteMask = xx D3D12_COLOR_WRITE_ENABLE.ALL;
    desc.RasterizerState = .{FillMode = .SOLID, CullMode = .NONE, DepthClipEnable = 1};
    desc.InputLayout = .{elements.data, xx elements.count};
    desc.RTVFormats[0] = .R8G8B8A8_UNORM;
    desc.SampleDesc.Count = 1;
    pipeline: *ID3D12PipelineState;
    make(ID3D12Device_CreateGraphicsPipelineState, *desc, ID3D12PipelineState_UUID, *pipeline);
    return pipeline;
}

draw :: (using translated: Translated, corners: [] Corner, start := translator.Draw_Start.{}, copies := 1) -> Picture {
    pipeline := make_pipeline(translated);
    clear := D3D12_CLEAR_VALUE.{Format = .R8G8B8A8_UNORM};
    clear.Color = .[0, 0, 0, 1];
    target := make_resource(.DEFAULT, .{Dimension = .TEXTURE2D, Width = SIDE, Height = SIDE, DepthOrArraySize = 1, MipLevels = 1,
                                        Format = .R8G8B8A8_UNORM, SampleDesc = .{Count = 1}, Flags = .ALLOW_RENDER_TARGET}, .RENDER_TARGET, *clear);
    view: D3D12_CPU_DESCRIPTOR_HANDLE;
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(views, *view);
    ID3D12Device_CreateRenderTargetView(device, target, null, view);
    all_corners := make_buffer(.UPLOAD, .{corners.count * size_of(Corner), xx corners.data});
    values := make_buffer(.UPLOAD, program.values);
    read_back := make_buffer(.READBACK, NewArray(ROW_BYTES * SIDE, u8,, temp));

    ID3D12GraphicsCommandList_SetGraphicsRootSignature(commands, root);
    ID3D12GraphicsCommandList_SetPipelineState(commands, pipeline);
    for program.block_starts ID3D12GraphicsCommandList_SetGraphicsRootConstantBufferView(commands, xx it_index, address_of(values) + cast(u64) it);
    if code.reads_draw_start ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, DRAW_START, size_of(translator.Draw_Start) / 4, *start, 0);
    ID3D12GraphicsCommandList_OMSetRenderTargets(commands, 1, *view, 0, null);
    ID3D12GraphicsCommandList_ClearRenderTargetView(commands, view, *clear.Color, 0, null);
    viewport := D3D12_VIEWPORT.{Width = SIDE, Height = SIDE, MaxDepth = 1};
    whole := D3D12_RECT.{right = SIDE, bottom = SIDE};
    ID3D12GraphicsCommandList_RSSetViewports(commands, 1, *viewport);
    ID3D12GraphicsCommandList_RSSetScissorRects(commands, 1, *whole);
    buffer := D3D12_VERTEX_BUFFER_VIEW.{address_of(all_corners), xx (corners.count * size_of(Corner)), size_of(Corner)};
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, 0, 1, *buffer);
    ID3D12GraphicsCommandList_IASetPrimitiveTopology(commands, .TRIANGLELIST);
    ID3D12GraphicsCommandList_DrawInstanced(commands, xx (corners.count - start.first_vertex), xx copies, xx start.first_vertex, xx start.first_instance);

    barrier := D3D12_RESOURCE_BARRIER.{Type = .TRANSITION};
    barrier.Transition = .{target, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, .RENDER_TARGET, .COPY_SOURCE};
    ID3D12GraphicsCommandList_ResourceBarrier(commands, 1, *barrier);
    from := D3D12_TEXTURE_COPY_LOCATION.{pResource = target, Type = .SUBRESOURCE_INDEX};
    to := D3D12_TEXTURE_COPY_LOCATION.{pResource = read_back, Type = .PLACED_FOOTPRINT};
    to.PlacedFootprint.Footprint = .{.R8G8B8A8_UNORM, SIDE, SIDE, 1, ROW_BYTES};
    ID3D12GraphicsCommandList_CopyTextureRegion(commands, *to, 0, 0, 0, *from, null);
    finish_commands();

    picture: Picture;
    rows: *u8;
    accept(ID3D12Resource_Map(read_back, 0, null, xx *rows), "Map");
    for * picture memcpy(it, rows + it_index * ROW_BYTES, size_of([SIDE] [4] u8));
    ID3D12Resource_Unmap(read_back, 0, null);
    for Object.[pipeline, target, all_corners, values, read_back] IUnknown_Release(it);
    refuse_messages();
    return picture;
}

try_pipeline :: (translated: Translated) {
    IUnknown_Release(make_pipeline(translated));
    refuse_messages();
}

guid_from_text :: (text: string) -> IID {
    bytes := parse_uuid(text).bytes;
    guid: IID;
    for 0..3 guid.Data1 = guid.Data1 << 8 | bytes[it];
    for 4..5 guid.Data2 = guid.Data2 << 8 | bytes[it];
    for 6..7 guid.Data3 = guid.Data3 << 8 | bytes[it];
    for * guid.Data4 it.* = bytes[8 + it_index];
    return guid;
}

refuse_messages :: () {
    SECOND_OUTPUT_IS_NOT_KEPT :: 679;
    DEPTH_IS_NOT_KEPT         :: 680;
    COLOR_HAS_THREE_PARTS     :: 974;
    HARMLESS :: s64.[SECOND_OUTPUT_IS_NOT_KEPT, DEPTH_IS_NOT_KEPT, COLOR_HAS_THREE_PARTS];
    count := cast(s64) ID3D12InfoQueue_GetNumStoredMessages(messages);
    for 0..count - 1 {
        bytes: u64;
        accept(ID3D12InfoQueue_GetMessageA(messages, xx it, null, *bytes), "GetMessage");
        message := cast(*D3D12_MESSAGE) talloc(xx bytes);
        accept(ID3D12InfoQueue_GetMessageA(messages, xx it, message, *bytes), "GetMessage");
        id := cast(s64) message.ID;
        if message.Severity > .WARNING || array_find(HARMLESS, id) continue;
        require(false, "Direct3D 12 says: % (%)", to_string(message.pDescription), id);
    }
    ID3D12InfoQueue_ClearStoredMessages(messages);
}

#scope_file

#import "d3d12"()(INCLUDE_DEBUG_BINDINGS = true);
#import "dxgi";
#import "Windows";
#import "Extensions/Uuid";

Object :: *IUnknown;

ROW_BYTES :: D3D12_TEXTURE_DATA_PITCH_ALIGNMENT;
DRAW_START :: programs.STAGES;

Attribute :: struct {
    name: string;
    format: DXGI_FORMAT;
    offset: s64;
    rows: s64;
}

ATTRIBUTES :: Attribute.[
    .{"vertexPosition", .R32G32B32_FLOAT, offset_of(Corner, "position"), 1},
    .{"vertexTexCoord", .R32G32_FLOAT, offset_of(Corner, "texcoord"), 1},
    .{"vertexNormal", .R32G32B32_FLOAT, offset_of(Corner, "normal"), 1},
    .{"vertexColor", .R8G8B8A8_UNORM, offset_of(Corner, "color"), 1},
    .{"vertexTangent", .R32G32B32A32_FLOAT, offset_of(Corner, "tangent"), 1},
    .{"vertexTexCoord2", .R32G32_FLOAT, offset_of(Corner, "texcoord2"), 1},
    .{"vertexBoneIndices", .R32G32B32A32_FLOAT, offset_of(Corner, "bones"), 1},
    .{"vertexBoneWeights", .R32G32B32A32_FLOAT, offset_of(Corner, "weights"), 1},
    .{"instanceTransform", .R32G32B32A32_FLOAT, offset_of(Corner, "transform"), 4},
    .{"instanceTint", .R8G8B8A8_UNORM, offset_of(Corner, "tint"), 1},
];

device: *ID3D12Device;
messages: *ID3D12InfoQueue;
queue: *ID3D12CommandQueue;
allocator: *ID3D12CommandAllocator;
commands: *ID3D12GraphicsCommandList;
fence: *ID3D12Fence;
finished: u64;
views: *ID3D12DescriptorHeap;
root: *ID3D12RootSignature;

accept :: (hr: s32, what: string) {
    if hr >= 0 return;
    require(false, "% failed (HRESULT 0x%)", what, formatInt(cast,trunc(u32) hr, base = 16));
}

make :: (create: $C, desc: *$D, $uuid: string, object: **$T) {
    iid := #run guid_from_text(uuid);
    hr := create(device, desc, *iid, xx object);
    if hr < 0 refuse_messages();
    accept(hr, uuid);
}

create_root :: () {
    parameters: [programs.STAGES + 3] D3D12_ROOT_PARAMETER;
    for translator.VALUE_REGISTERS {
        parameters[it_index] = .{ParameterType = .CBV, ShaderVisibility = ifx it_index then .PIXEL else .VERTEX};
        parameters[it_index].Descriptor = .{ShaderRegister = it};
    }
    parameters[DRAW_START] = .{ParameterType = ._32BIT_CONSTANTS, ShaderVisibility = .VERTEX};
    parameters[DRAW_START].Constants = .{ShaderRegister = translator.DRAW_START_REGISTER, Num32BitValues = size_of(translator.Draw_Start) / 4};
    ranges: [2] D3D12_DESCRIPTOR_RANGE;
    for * ranges {
        it.* = .{ifx it_index then .SAMPLER else .SRV, programs.MAX_TEXTURES, 0, translator.TEXTURE_SPACE, 0};
        parameters[DRAW_START + 1 + it_index] = .{ParameterType = .DESCRIPTOR_TABLE};
        parameters[DRAW_START + 1 + it_index].DescriptorTable = .{1, it};
    }
    desc := D3D12_ROOT_SIGNATURE_DESC.{NumParameters = parameters.count, pParameters = parameters.data, Flags = .ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT};
    blob: *ID3DBlob;
    accept(D3D12SerializeRootSignature(*desc, ._1, *blob, null), "D3D12SerializeRootSignature");
    iid := #run guid_from_text(ID3D12RootSignature_UUID);
    accept(ID3D12Device_CreateRootSignature(device, 0, ID3D10Blob_GetBufferPointer(blob), ID3D10Blob_GetBufferSize(blob), *iid, xx *root), "CreateRootSignature");
    IUnknown_Release(blob);
}

make_resource :: (heap: D3D12_HEAP_TYPE, given: D3D12_RESOURCE_DESC, state: D3D12_RESOURCE_STATES,
                  clear: *D3D12_CLEAR_VALUE = null) -> *ID3D12Resource {
    desc := given;
    properties := D3D12_HEAP_PROPERTIES.{Type = heap};
    resource: *ID3D12Resource;
    iid := #run guid_from_text(ID3D12Resource_UUID);
    accept(ID3D12Device_CreateCommittedResource(device, *properties, .NONE, *desc, state, clear, *iid, xx *resource), "CreateCommittedResource");
    return resource;
}

make_buffer :: (heap: D3D12_HEAP_TYPE, content: [] u8) -> *ID3D12Resource {
    buffer := make_resource(heap, .{Dimension = .BUFFER, Width = xx content.count, Height = 1, DepthOrArraySize = 1, MipLevels = 1,
                                    SampleDesc = .{Count = 1}, Layout = .ROW_MAJOR}, ifx heap == .UPLOAD then .GENERIC_READ else .COPY_DEST);
    if heap == .UPLOAD {
        bytes: *u8;
        accept(ID3D12Resource_Map(buffer, 0, null, xx *bytes), "Map");
        memcpy(bytes, content.data, content.count);
        ID3D12Resource_Unmap(buffer, 0, null);
    }
    return buffer;
}

address_of :: (buffer: *ID3D12Resource) -> u64 {
    return ID3D12Resource_GetGPUVirtualAddress(buffer);
}

finish_commands :: () {
    accept(ID3D12GraphicsCommandList_Close(commands), "Close");
    list: *ID3D12CommandList = commands;
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, *list);
    finished += 1;
    accept(ID3D12CommandQueue_Signal(queue, fence, finished), "Signal");
    accept(ID3D12Fence_SetEventOnCompletion(fence, finished, null), "SetEventOnCompletion");
    accept(ID3D12Device_GetDeviceRemovedReason(device), "drawing");
    accept(ID3D12CommandAllocator_Reset(allocator), "Reset");
    accept(ID3D12GraphicsCommandList_Reset(commands, allocator, null), "Reset");
}
