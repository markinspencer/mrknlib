create_shader :: (window: *SDL.SDL_Window, drawable_width: s32, drawable_height: s32,
                  stages: [SHADER_STAGES] Shader_Stage, facts: Shader_Facts) -> u64, string {
    error := prepare_resources(window, drawable_width, drawable_height);
    if error return 0, error;
    push_allocator(context.default_allocator);
    code:, error = translator.translate(.[.{stages[0].words, stages[0].name}, .{stages[1].words, stages[1].name}]);
    if error return 0, error;
    shader := shader_slot();
    shader.* = .{id = renderer_types.take_ids(), code = code, facts = facts};
    return shader.id, "";
}

is_live_shader :: (id: u64) -> bool {
    return find_shader(id) != null;
}

queue_shader :: (id: u64) {
    shader := find_shader(id);
    if shader shader.queued_id = id;
}

release_shader :: (id: u64) -> bool {
    shader := find_shader(id);
    if !shader return false;
    shader.id = 0;
    if !shader.queued_id && renderer.work == .IDLE destroy_shader(shader);
    return true;
}

picture_size :: (picture_id: u64) -> width: float32, height: float32 {
    texture := find_texture(picture_id, queued = true);
    if !texture return 1, 1;
    return xx texture.width, xx texture.height;
}

#scope_module

Native_Shader :: struct {
    id, queued_id: u64;
    code: translator.Shader_Code;
    facts: Shader_Facts;
    pipelines: [..] Shader_Pipeline;
}

Shader_Resources :: struct {
    loaded: [..] Native_Shader;
    root: *ID3D12RootSignature;
    storage: *ID3D12Resource;
    capacity: s64;
    values: D3D12_GPU_VIRTUAL_ADDRESS;
    streams: [2] D3D12_VERTEX_BUFFER_VIEW;
    copies: D3D12_VERTEX_BUFFER_VIEW;
}

SHADER_VERTICES :: 3;
SHADER_CONSTANTS :: SHADER_VERTICES + 1;
SHADER_MESH :: SHADER_CONSTANTS + 1;
SHADER_COPIES :: SHADER_MESH + MESH_VIEWS;

destroy_shaders :: () {
    using renderer.shaders;
    for * loaded destroy_shader(it);
    array_free(loaded);
    release(root);
    release(storage);
}

discard_shaders :: () {
    for * renderer.shaders.loaded {
        if !it.queued_id continue;
        it.queued_id = 0;
        if !it.id && renderer.work == .IDLE destroy_shader(it);
    }
}

collect_shaders :: () {
    for * renderer.shaders.loaded if !it.id && !it.queued_id destroy_shader(it);
}

lost_shaders :: (batches: [] Batch, draws: Shader_Draws) -> error: string {
    for batches if it.shader_setup {
        if !shader_of(it, draws) return "Renderer reset before presentation. Load the shaders again.";
        for textures_of_setup(draws, it.shader_setup) {
            if it.picture_id && !find_texture(it.picture_id, queued = true) return "Renderer reset before presentation. Recreate the textures.";
        }
    }
    return "";
}

is_read_by_shader :: (texture: *Texture_Image, batch: Batch, draws: Shader_Draws) -> bool {
    for textures_of_setup(draws, batch.shader_setup) if it.picture_id == texture.queued_id return true;
    return false;
}

prepare_shaders :: (batches: [] Batch, draws: Shader_Draws) -> error: string, harmless: bool {
    if !draws.setups.count return "", false;
    using renderer;
    error: string;
    if !shaders.root error = create_shader_root_signature();
    if !error && !images.solid_texture.image error = prepare_solid_texture();
    if error return error, false;
    for batch: batches if batch.shader_setup {
        shader := shader_of(batch, draws);
        for textures_of_setup(draws, batch.shader_setup) {
            if !shader.facts.cubes[it_index] || it.picture_id || images.black_cube.image continue;
            error = prepare_black_cube();
            if error return error, false;
        }
        pipeline := shader_pipeline(batch, draws);
        if pipeline.* continue;
        error = create_shader_pipeline(pipeline, shader, batch);
        if error return error, ID3D12Device_GetDeviceRemovedReason(device) >= 0;
    }
    return upload_shader_data(draws), false;
}

shader_pipeline :: (batch: Batch, draws: Shader_Draws) -> **ID3D12PipelineState {
    shader := shader_of(batch, draws);
    key := Shader_Pipeline_Key.{
        blend = batch.blend, depth = batch.depth, lines = batch.lines, mesh = batch.mesh, instanced = batch.instanced,
        mesh_arrays = batch.mesh_arrays, edges = batch.edges, float_output = draws_into_floats(batch), four_samples = samples_of(batch) == 4
    };
    for * shader.pipelines if !memcmp(*it.key, *key, size_of(Shader_Pipeline_Key)) return *it.state;
    if !shader.pipelines.data shader.pipelines.allocator = context.default_allocator;
    added := array_add(*shader.pipelines);
    added.key = key;
    return *added.state;
}

use_shader_root :: () {
    using renderer.shaders;
    commands := renderer.commands;
    ID3D12GraphicsCommandList_SetGraphicsRootSignature(commands, root);
    ID3D12GraphicsCommandList_IASetVertexBuffers(commands, SHADER_VERTICES, streams.count, streams.data);
    for 0..SHADER_TEXTURES - 1 use_shader_picture(it, *renderer.images.solid_texture, .{});
}

bind_shader :: (batch: Batch, draws: Shader_Draws, first_vertex: u32) {
    commands := renderer.commands;
    shader := shader_of(batch, draws);
    address := renderer.shaders.values + cast(u64) draws.setups[batch.shader_setup - 1].first_value_byte;
    for shader.facts.value_bytes {
        ID3D12GraphicsCommandList_SetGraphicsRootConstantBufferView(commands, xx (VALUES + it_index), address);
        address += xx it;
    }
    if shader.code.reads_draw_start {
        start := translator.Draw_Start.{first_vertex = xx first_vertex};
        ID3D12GraphicsCommandList_SetGraphicsRoot32BitConstants(commands, DRAW_START, size_of(translator.Draw_Start) / 4, *start, 0);
    }
    for textures_of_setup(draws, batch.shader_setup) {
        texture, sampling := shown_picture(shader, it_index, it, batch);
        if shader.facts.vertex_reads_textures move(texture, READ_BY_EVERY_STAGE);
        use_shader_picture(it_index, texture, sampling);
    }
}

draw_shaded_vertices :: (batch: Batch, first_vertex: u32) {
    commands := renderer.commands;
    if batch.lines ID3D12GraphicsCommandList_IASetPrimitiveTopology(commands, .LINELIST);
    ID3D12GraphicsCommandList_DrawInstanced(commands, batch.count, 1, first_vertex, 0);
    if batch.lines ID3D12GraphicsCommandList_IASetPrimitiveTopology(commands, .TRIANGLELIST);
}

#scope_file

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
renderer_types :: #import "mrknlib/renderer_types";
translator :: #import "mrknlib/shader_translator";

VALUES :: 0;
DRAW_START :: VALUES + SHADER_STAGES;
PICTURES :: DRAW_START + 1;
SAMPLERS :: PICTURES + SHADER_TEXTURES;
PARAMETERS :: SAMPLERS + SHADER_TEXTURES;

VALUE_ALIGNMENT :: D3D12_CONSTANT_BUFFER_DATA_PLACEMENT_ALIGNMENT;
MOST_ADDRESSABLE_VALUES :: D3D12_REQ_CONSTANT_BUFFER_ELEMENT_COUNT * size_of([4] float32);

READ_BY_EVERY_STAGE :: D3D12_RESOURCE_STATES.PIXEL_SHADER_RESOURCE | .NON_PIXEL_SHADER_RESOURCE;

Shader_Pipeline_Key :: struct {
    blend: Blend;
    depth, lines, mesh, instanced: bool;
    mesh_arrays: u16;
    edges, float_output, four_samples: bool;
    padding: [3] u8;
}
#assert size_of(Shader_Pipeline_Key) == size_of(Blend) + 12;

Shader_Pipeline :: struct {
    key: Shader_Pipeline_Key;
    state: *ID3D12PipelineState;
}

shader_slot :: () -> *Native_Shader {
    using renderer.shaders;
    for * loaded if !it.code.stages[0].count return it;
    if !loaded.data loaded.allocator = context.default_allocator;
    return array_add(*loaded);
}

find_shader :: (id: u64, queued := false) -> *Native_Shader {
    if !id || renderer.retiring return null;
    for * renderer.shaders.loaded if id == (ifx queued then it.queued_id else it.id) return it;
    return null;
}

shader_of :: (batch: Batch, draws: Shader_Draws) -> *Native_Shader {
    return find_shader(draws.setups[batch.shader_setup - 1].shader_id, queued = true);
}

destroy_shader :: (shader: *Native_Shader) {
    push_allocator(context.default_allocator);
    for shader.pipelines release(it.state);
    array_free(shader.pipelines);
    translator.release(*shader.code);
    shader.* = .{};
}

create_shader_root_signature :: () -> string {
    parameters: [PARAMETERS] D3D12_ROOT_PARAMETER;
    for translator.VALUE_REGISTERS {
        parameters[VALUES + it_index].ParameterType = .CBV;
        parameters[VALUES + it_index].ShaderVisibility = ifx it_index == 0 then .VERTEX else .PIXEL;
        parameters[VALUES + it_index].Descriptor = .{ShaderRegister = it};
    }
    parameters[DRAW_START].ParameterType = ._32BIT_CONSTANTS;
    parameters[DRAW_START].ShaderVisibility = .VERTEX;
    parameters[DRAW_START].Constants = .{ShaderRegister = translator.DRAW_START_REGISTER, Num32BitValues = size_of(translator.Draw_Start) / 4};
    ranges: [2] [SHADER_TEXTURES] D3D12_DESCRIPTOR_RANGE;
    for type, kind: D3D12_DESCRIPTOR_RANGE_TYPE.[.SRV, .SAMPLER] for * range, place: ranges[kind] {
        range.* = .{RangeType = type, NumDescriptors = 1, BaseShaderRegister = xx place, RegisterSpace = translator.TEXTURE_SPACE};
        parameter := *parameters[PICTURES + kind * SHADER_TEXTURES + place];
        parameter.ParameterType = .DESCRIPTOR_TABLE;
        parameter.ShaderVisibility = .ALL;
        parameter.DescriptorTable = .{1, range};
    }
    return create_root_signature(parameters, *renderer.shaders.root);
}

upload_shader_data :: (draws: Shader_Draws) -> error: string {
    using renderer.shaders;
    vertex_bytes := draws.vertices.count * size_of(Shader_Vertex);
    copy_bytes := draws.instances.count * size_of(Shader_Instance);
    constants_offset := vertex_bytes + copy_bytes;
    values_offset := (constants_offset + size_of(Constant_Inputs) + VALUE_ALIGNMENT - 1) / VALUE_ALIGNMENT * VALUE_ALIGNMENT;
    bytes := values_offset + draws.values.count + MOST_ADDRESSABLE_VALUES;
    if bytes > 0xffffffff return "Too many vertices for one Direct3D 12 frame.";
    if bytes > capacity {
        capacity = max(bytes, 2 * capacity);
        release(storage);
        error: string;
        storage, error = create_buffer(xx capacity, .UPLOAD);
        if error return error;
    }
    mapped: *u8;
    empty: D3D12_RANGE;
    hr := ID3D12Resource_Map(storage, 0, *empty, xx *mapped);
    if hr < 0 return failure("Map shader upload", hr);
    constants: Constant_Inputs;
    memcpy(mapped, draws.vertices.data, vertex_bytes);
    memcpy(mapped + vertex_bytes, draws.instances.data, copy_bytes);
    memcpy(mapped + constants_offset, *constants, size_of(Constant_Inputs));
    memcpy(mapped + values_offset, draws.values.data, draws.values.count);
    written: D3D12_RANGE = .{End = xx (values_offset + draws.values.count)};
    ID3D12Resource_Unmap(storage, 0, *written);
    address := ID3D12Resource_GetGPUVirtualAddress(storage);
    streams[0] = .{address, xx vertex_bytes, size_of(Shader_Vertex)};
    streams[1] = .{address + cast(u64) constants_offset, size_of(Constant_Inputs), 0};
    copies = .{address + cast(u64) vertex_bytes, xx copy_bytes, size_of(Shader_Instance)};
    values = address + cast(u64) values_offset;
    return "";
}

shown_picture :: (shader: *Native_Shader, place: s64, chosen: Shader_Texture, batch: Batch) -> *Texture_Image, Sampling {
    using renderer.images;
    if !chosen.picture_id && shader.facts.cubes[place] return *black_cube, .{};
    picture_id, sampling := chosen.picture_id, chosen.sampling;
    if !picture_id picture_id, sampling = batch.texture_id, batch.sampling;
    texture := ifx picture_id then find_texture(picture_id, queued = true) else *solid_texture;
    if texture.format == SHOWN_DEPTH sampling.filter = .POINT;
    return texture, sampling;
}

use_shader_picture :: (place: s64, texture: *Texture_Image, sampling: Sampling) {
    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(renderer.commands, xx (PICTURES + place), texture.binding);
    ID3D12GraphicsCommandList_SetGraphicsRootDescriptorTable(renderer.commands, xx (SAMPLERS + place), mesh_sampler(sampling));
}

Filled_Input :: struct {
    slot: u32;
    format: DXGI_FORMAT;
    offset: s64;
    rows: u32;
}

FILLED_INPUTS :: Filled_Input.[
    .{SHADER_VERTICES,  .R32G32B32_FLOAT,    offset_of(Shader_Vertex, "position"), 1},
    .{SHADER_VERTICES,  .R32G32_FLOAT,       offset_of(Shader_Vertex, "texcoord"), 1},
    .{SHADER_VERTICES,  .R32G32B32_FLOAT,    offset_of(Shader_Vertex, "normal"), 1},
    .{SHADER_VERTICES,  .R8G8B8A8_UNORM,     offset_of(Shader_Vertex, "color"), 1},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "nothing"), 1},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "identity"), 4},
    .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, offset_of(Constant_Inputs, "white"), 1}
];
#assert FILLED_INPUTS.count == SHADER_INPUTS;

Array_Input :: struct {
    array: renderer_types.MeshBuffer;
    using filled: Filled_Input;
    missing: s64;
}

ARRAY_INPUTS :: Array_Input.[
    .{.POSITION,    .{SHADER_MESH,     .R32G32B32_FLOAT,    0, 1}, offset_of(Constant_Inputs, "nothing")},
    .{.TEXCOORD,    .{SHADER_MESH,     .R32G32_FLOAT,       size_of([3] float32), 1}, offset_of(Constant_Inputs, "zero")},
    .{.NORMAL,      .{SHADER_MESH + 1, .R32G32B32_FLOAT,    0, 1}, offset_of(Constant_Inputs, "forward")},
    .{.COLOR,       .{SHADER_MESH + 2, .R8G8B8A8_UNORM,     0, 1}, offset_of(Constant_Inputs, "white")},
    .{.TANGENT,     .{SHADER_MESH + 3, .R32G32B32A32_FLOAT, 0, 1}, offset_of(Constant_Inputs, "along_x")},
    .{.TEXCOORD2,   .{SHADER_MESH + 4, .R32G32_FLOAT,       0, 1}, offset_of(Constant_Inputs, "zero")},
    .{.BONEINDICES, .{SHADER_MESH + 5, .R32G32B32A32_FLOAT, 0, 1}, offset_of(Constant_Inputs, "zero")},
    .{.BONEWEIGHTS, .{SHADER_MESH + 6, .R32G32B32A32_FLOAT, 0, 1}, offset_of(Constant_Inputs, "zero")}
];

COPY_INPUTS :: Filled_Input.[
    .{SHADER_COPIES, .R32G32B32A32_FLOAT, offset_of(Shader_Instance, "transform"), 4},
    .{SHADER_COPIES, .R8G8B8A8_UNORM,     offset_of(Shader_Instance, "tint"), 1}
];
#assert ARRAY_INPUTS.count + COPY_INPUTS.count == SHADER_INPUTS;

filled_input :: (input: s64, batch: Batch) -> Filled_Input {
    if !batch.mesh return FILLED_INPUTS[input];
    if input >= ARRAY_INPUTS.count return ifx batch.instanced then COPY_INPUTS[input - ARRAY_INPUTS.count] else FILLED_INPUTS[input];
    using source := ARRAY_INPUTS[input];
    return ifx batch.mesh_arrays & array_bit(array) then filled else .{SHADER_CONSTANTS, .R32G32B32A32_FLOAT, missing, 1};
}

create_shader_pipeline :: (pipeline: **ID3D12PipelineState, shader: *Native_Shader, batch: Batch) -> error: string {
    MATRIX_ROWS :: 4;
    elements: [SHADER_INPUTS + MATRIX_ROWS - 1] D3D12_INPUT_ELEMENT_DESC;
    count: u32;
    for place: shader.facts.input_places if place >= 0 {
        filled := filled_input(it_index, batch);
        for row: 0..cast(s64) filled.rows - 1 {
            elements[count] = .{
                SemanticName = translator.INPUT_SEMANTIC, SemanticIndex = xx (place + row), Format = filled.format, InputSlot = filled.slot,
                AlignedByteOffset = xx (filled.offset + row * size_of([4] float32))
            };
            if filled.slot == SHADER_COPIES elements[count].InputSlotClass, elements[count].InstanceDataStepRate = .PER_INSTANCE_DATA, 1;
            count += 1;
        }
    }
    thin_lines_with_samples := (batch.lines || batch.edges) && samples_of(batch) == 4;
    stage :: (code: [] u8) -> D3D12_SHADER_BYTECODE #expand { return .{code.data, xx code.count}; }
    desc: D3D12_GRAPHICS_PIPELINE_STATE_DESC = .{
        pRootSignature = renderer.shaders.root, VS = stage(shader.code.stages[0]), PS = stage(shader.code.stages[1]), SampleMask = 0xffffffff,
        RasterizerState = .{
            FillMode = ifx batch.edges then .WIREFRAME else .SOLID, CullMode = ifx batch.depth then .BACK else .NONE, FrontCounterClockwise = 1,
            DepthClipEnable = 1, MultisampleEnable = ifx thin_lines_with_samples then 1 else 0
        },
        InputLayout = .{elements.data, count}, PrimitiveTopologyType = ifx batch.lines then .LINE else .TRIANGLE,
        NumRenderTargets = 1, SampleDesc = .{Count = samples_of(batch)}
    };
    desc.RTVFormats[0] = ifx draws_into_floats(batch) then FLOAT_FORMAT else FORMAT;
    desc.BlendState.RenderTarget[0] = blend_of(batch.blend);
    if batch.depth desc.DSVFormat, desc.DepthStencilState = DEPTH_FORMAT, NEAREST_IN_FRONT;
    iid := #run guid_from_text(ID3D12PipelineState_UUID);
    hr := ID3D12Device_CreateGraphicsPipelineState(renderer.device, *desc, *iid, xx pipeline);
    return ifx hr < 0 then failure("CreateGraphicsPipelineState for an own shader", hr) else "";
}
