#scope_module

VERTEX_DATA :: 0;
EFFECT :: 1;
SAMPLING :: 2;
TEXTURE :: 3;
MESH_SAMPLER :: 4;

INSTANCES :: 1;
VERTEX_COLORS :: 2;

NEAREST_IN_FRONT :: D3D12_DEPTH_STENCIL_DESC.{DepthEnable = 1, DepthWriteMask = .ALL, DepthFunc = .LESS_EQUAL};

Pipeline_Key :: struct {
    blend: Blend;
    textured, effect, depth, instanced, lit, smooth, opaque, colored, edges, float_output, four_samples: bool;
    padding: u8;
}
#assert size_of(Pipeline_Key) == size_of(Blend) + 12;

Pipeline :: struct {
    key: Pipeline_Key;
    state: *ID3D12PipelineState;
}

pipeline_slot :: (batch: Batch) -> **ID3D12PipelineState {
    using renderer;
    key := Pipeline_Key.{
        blend = batch.blend, textured = batch.mesh || batch.texture_id != 0, effect = batch.effect.active,
        depth = batch.depth, instanced = batch.instanced, lit = batch.lit, smooth = batch.smooth,
        opaque = batch.opaque, colored = batch.colored, edges = batch.edges,
        float_output = draws_into_floats(batch), four_samples = samples_of(batch) == 4
    };
    matches :: (candidate: *Pipeline) -> bool #expand {
        return memcmp(*candidate.key, *key, size_of(Pipeline_Key)) == 0;
    }
    if last_pipeline < pipelines.count && matches(*pipelines[last_pipeline]) return *pipelines[last_pipeline].state;
    for * pipelines {
        if !matches(it) continue;
        last_pipeline = it_index;
        return *it.state;
    }
    if !pipelines.data pipelines.allocator = context.default_allocator;
    last_pipeline = pipelines.count;
    added := array_add(*pipelines);
    added.key = key;
    return *added.state;
}

prepare_pipelines :: (batches: [] Batch) -> error: string, harmless: bool {
    for batch: batches {
        if !batch.count || batch.shader_setup continue;
        if batch.mesh && !batch.texture_id && !renderer.images.solid_texture.image {
            error := prepare_solid_texture();
            if error return error, false;
        }
        slot := pipeline_slot(batch);
        if slot.* continue;
        error := create_pipeline(slot, batch);
        if !error continue;
        device_works := ID3D12Device_GetDeviceRemovedReason(renderer.device) >= 0;
        return error, (batch.effect.active || batch.depth) && device_works;
    }
    return "", false;
}

destroy_pipelines :: () {
    for renderer.pipelines release(it.state);
    array_free(renderer.pipelines);
    release(renderer.root);
}

create_shape_root_signature :: () -> string {
    params: [5] D3D12_ROOT_PARAMETER;
    params[VERTEX_DATA].ParameterType = ._32BIT_CONSTANTS;
    params[VERTEX_DATA].ShaderVisibility = .VERTEX;
    params[VERTEX_DATA].Constants = .{ShaderRegister = 0, Num32BitValues = size_of(Mesh_Data) / 4};
    params[EFFECT].ParameterType = ._32BIT_CONSTANTS;
    params[EFFECT].ShaderVisibility = .PIXEL;
    params[EFFECT].Constants = .{ShaderRegister = 0, Num32BitValues = 4};
    params[SAMPLING].ParameterType = ._32BIT_CONSTANTS;
    params[SAMPLING].ShaderVisibility = .PIXEL;
    params[SAMPLING].Constants = .{ShaderRegister = 1, Num32BitValues = 4};
    srv: D3D12_DESCRIPTOR_RANGE = .{RangeType = .SRV, NumDescriptors = 1};
    params[TEXTURE].ParameterType = .DESCRIPTOR_TABLE;
    params[TEXTURE].ShaderVisibility = .PIXEL;
    params[TEXTURE].DescriptorTable = .{1, *srv};
    sampler: D3D12_DESCRIPTOR_RANGE = .{RangeType = .SAMPLER, NumDescriptors = 1};
    params[MESH_SAMPLER].ParameterType = .DESCRIPTOR_TABLE;
    params[MESH_SAMPLER].ShaderVisibility = .PIXEL;
    params[MESH_SAMPLER].DescriptorTable = .{1, *sampler};

    return create_root_signature(params, *renderer.root);
}

create_root_signature :: (params: [] D3D12_ROOT_PARAMETER, output: **ID3D12RootSignature) -> string {
    desc: D3D12_ROOT_SIGNATURE_DESC = .{
        NumParameters = xx params.count, pParameters = params.data,
        Flags = .ALLOW_INPUT_ASSEMBLER_INPUT_LAYOUT
    };
    blob, diagnostic: *ID3DBlob;
    hr := D3D12SerializeRootSignature(*desc, ._1, *blob, *diagnostic);
    defer release(blob);
    defer release(diagnostic);
    if hr < 0 {
        error := failure("D3D12SerializeRootSignature", hr);
        if diagnostic return tprint("% %", error, to_string(cast(*u8) ID3D10Blob_GetBufferPointer(diagnostic)));
        return error;
    }
    iid := #run guid_from_text(ID3D12RootSignature_UUID);
    hr = ID3D12Device_CreateRootSignature(renderer.device, 0, ID3D10Blob_GetBufferPointer(blob),
                                        ID3D10Blob_GetBufferSize(blob), *iid, xx output);
    if hr < 0 return failure("CreateRootSignature", hr);
    return "";
}

blend_of :: (rules: Blend) -> D3D12_RENDER_TARGET_BLEND_DESC {
    color, alpha := without_ignored_factors(rules.color), without_ignored_factors(rules.alpha);
    return .{
        BlendEnable = 1, SrcBlend = color_factor(color.source), DestBlend = color_factor(color.destination),
        BlendOp = native_equation(color.equation), SrcBlendAlpha = alpha_factor(alpha.source),
        DestBlendAlpha = alpha_factor(alpha.destination), BlendOpAlpha = native_equation(alpha.equation),
        RenderTargetWriteMask = xx D3D12_COLOR_WRITE_ENABLE.ALL
    };
}

#scope_file

load_shader :: (name: string, set: shader_files.Shader_Set) -> D3D12_SHADER_BYTECODE, string {
    bytes, error := shader_files.load(.D3D12, name, set);
    if error return .{}, error;
    return .{bytes.data, xx bytes.count}, "";
}

instance_element :: (index: u32, format: DXGI_FORMAT, offset: s64) -> D3D12_INPUT_ELEMENT_DESC {
    return .{
        SemanticName = "INSTANCE", SemanticIndex = index, Format = format, InputSlot = INSTANCES,
        AlignedByteOffset = xx offset, InputSlotClass = .PER_INSTANCE_DATA, InstanceDataStepRate = 1
    };
}

create_pipeline :: (slot: **ID3D12PipelineState, batch: Batch) -> string {
    name := ifx batch.texture_id then "sprite" else "rectangle";
    effect := batch.effect.active;
    suffix := ifx batch.smooth then ".filtered" else ifx effect then ".effect" else "";
    if batch.depth name = ifx batch.mesh then "mesh" else "triangle";
    if batch.lit name = "lit_mesh";
    prefix := ifx batch.colored then "colored_" else "";
    vertex_name := ifx batch.instanced && !batch.lit then "instances" else name;
    vertex_file := tprint("%%.vert", prefix, vertex_name);
    pixel_file := tprint("%%%.frag", prefix, name, suffix);
    set := ifx batch.lit then shader_files.Shader_Set.LIGHTING else ifx batch.colored then .VERTEX_COLORS else .DEFAULTS;
    vertex, error := load_shader(vertex_file, set);
    if error return error;
    defer SDL.SDL_free(vertex.pShaderBytecode);
    if effect set = .EFFECTS;
    if batch.smooth && !batch.colored set = .FILTERING;
    pixel, reason := load_shader(pixel_file, set);
    if reason return reason;
    defer SDL.SDL_free(pixel.pShaderBytecode);

    MOST_ELEMENTS :: 12;
    elements: [MOST_ELEMENTS] D3D12_INPUT_ELEMENT_DESC;
    desc: D3D12_GRAPHICS_PIPELINE_STATE_DESC = .{
        pRootSignature = renderer.root, VS = vertex, PS = pixel, SampleMask = 0xffffffff,
        RasterizerState = .{FillMode = .SOLID, CullMode = .NONE, DepthClipEnable = 1},
        InputLayout = .{elements.data, 4}, PrimitiveTopologyType = .TRIANGLE,
        NumRenderTargets = 1, SampleDesc = .{Count = samples_of(batch)}
    };
    desc.RTVFormats[0] = ifx draws_into_floats(batch) then FLOAT_FORMAT else FORMAT;
    desc.BlendState.RenderTarget[0] = blend_of(batch.blend);
    if !batch.depth {
        elements[0] = .{SemanticName = "POSITION", Format = .R32G32_FLOAT, AlignedByteOffset = offset_of(Vertex, "position")};
        elements[1] = .{SemanticName = "COLOR", Format = .R8G8B8A8_UNORM, AlignedByteOffset = offset_of(Vertex, "color")};
        elements[2] = .{SemanticName = "TEXCOORD", Format = .R32G32_FLOAT, AlignedByteOffset = offset_of(Vertex, "texel")};
        elements[3] = .{SemanticName = "TEXCOORD", SemanticIndex = 1, Format = .R32G32B32A32_FLOAT,
                        AlignedByteOffset = offset_of(Vertex, "bounds")};
    } else {
        desc.DSVFormat = DEPTH_FORMAT;
        desc.DepthStencilState = NEAREST_IN_FRONT;
        if batch.opaque && same_blend(batch.blend, .{}) desc.BlendState.RenderTarget[0].BlendEnable = 0;
        desc.RasterizerState.CullMode = .BACK;
        desc.RasterizerState.FrontCounterClockwise = 1;
        if batch.edges {
            desc.RasterizerState.FillMode = .WIREFRAME;
            desc.RasterizerState.MultisampleEnable = ifx samples_of(batch) == 4 then 1 else 0;
        }
        desc.InputLayout.NumElements = 2;
        if batch.mesh {
            elements[0] = .{SemanticName = "POSITION", Format = .R32G32B32_FLOAT};
            elements[1] = .{SemanticName = "TEXCOORD", Format = .R32G32_FLOAT, AlignedByteOffset = size_of([3] float32)};
            if batch.instanced {
                desc.InputLayout.NumElements = 7;
                for i: 0..3 elements[2+i] = instance_element(xx i, .R32G32B32A32_FLOAT, i * size_of([4] float32));
                elements[6] = instance_element(0, .R32G32B32A32_FLOAT, offset_of(Mesh_Data, "tint"));
                elements[6].SemanticName = "COLOR";
            }
            if batch.colored {
                elements[desc.InputLayout.NumElements] = .{SemanticName = "COLOR", SemanticIndex = 1, Format = .R8G8B8A8_UNORM, InputSlot = VERTEX_COLORS};
                desc.InputLayout.NumElements += 1;
            }
            if batch.lit {
                desc.InputLayout.NumElements = MOST_ELEMENTS;
                elements[7] = .{SemanticName = "NORMAL", Format = .R32G32B32_FLOAT, AlignedByteOffset = size_of([5] float32)};
                normals :: offset_of(Lit_Mesh_Data, "normal");
                for i: 0..2 elements[8+i] = instance_element(xx (4+i), .R32G32B32_FLOAT, normals + i * size_of([3] float32));
                elements[11] = instance_element(7, .R32G32B32A32_FLOAT, offset_of(Lit_Mesh_Data, "light"));
            }
        } else {
            elements[0] = .{SemanticName = "POSITION", Format = .R32G32B32A32_FLOAT, AlignedByteOffset = offset_of(Vertex_3D, "position")};
            elements[1] = .{SemanticName = "COLOR", Format = .R8G8B8A8_UNORM, AlignedByteOffset = offset_of(Vertex_3D, "color")};
        }
    }
    iid := #run guid_from_text(ID3D12PipelineState_UUID);
    hr := ID3D12Device_CreateGraphicsPipelineState(renderer.device, *desc, *iid, xx slot);
    if hr < 0 return failure(tprint("CreateGraphicsPipelineState for %.dxil and %.dxil", vertex_file, pixel_file), hr);
    return "";
}

without_ignored_factors :: (rule: Blend_Rule) -> Blend_Rule {
    if rule.equation == .MIN || rule.equation == .MAX return .{.ONE, .ONE, rule.equation};
    return rule;
}

color_factor :: (factor: renderer_types.BlendFactor) -> D3D12_BLEND {
    if #complete factor == {
        case .ZERO;                     return .ZERO;
        case .ONE;                      return .ONE;
        case .SRC_COLOR;                return .SRC_COLOR;
        case .ONE_MINUS_SRC_COLOR;      return .INV_SRC_COLOR;
        case .SRC_ALPHA;                return .SRC_ALPHA;
        case .ONE_MINUS_SRC_ALPHA;      return .INV_SRC_ALPHA;
        case .DST_ALPHA;                return .DEST_ALPHA;
        case .ONE_MINUS_DST_ALPHA;      return .INV_DEST_ALPHA;
        case .DST_COLOR;                return .DEST_COLOR;
        case .ONE_MINUS_DST_COLOR;      return .INV_DEST_COLOR;
        case .SRC_ALPHA_SATURATE;       return .SRC_ALPHA_SAT;
        case .CONSTANT_COLOR;           return .ZERO;
        case .ONE_MINUS_CONSTANT_COLOR; return .ONE;
        case .CONSTANT_ALPHA;           return .ZERO;
        case .ONE_MINUS_CONSTANT_ALPHA; return .ONE;
    }
    return .ONE;
}

alpha_factor :: (factor: renderer_types.BlendFactor) -> D3D12_BLEND {
    if factor == {
        case .SRC_COLOR;           return .SRC_ALPHA;
        case .ONE_MINUS_SRC_COLOR; return .INV_SRC_ALPHA;
        case .DST_COLOR;           return .DEST_ALPHA;
        case .ONE_MINUS_DST_COLOR; return .INV_DEST_ALPHA;
    }
    return color_factor(factor);
}

native_equation :: (equation: renderer_types.BlendEquation) -> D3D12_BLEND_OP {
    if #complete equation == {
        case .ADD;              return .ADD;
        case .MIN;              return .MIN;
        case .MAX;              return .MAX;
        case .SUBTRACT;         return .SUBTRACT;
        case .REVERSE_SUBTRACT; return .REV_SUBTRACT;
    }
    return .ADD;
}

#import "Basic";
#import "d3d12";
#import "dxgi";
SDL :: #import "Extensions/SDL3";
renderer_types :: #import "mrknlib/renderer_types";
shader_files :: #import "mrknlib/shader_files";
