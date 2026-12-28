#scope_module

create_pipeline_state :: (desc: *D3D12_GRAPHICS_PIPELINE_STATE_DESC, shows_lines: bool, output: **ID3D12PipelineState) -> s32 {
    if shows_lines && desc.SampleDesc.Count > 1 {
        if offers_narrow_lines() return create_with_narrow_lines(desc, output);
        desc.RasterizerState.MultisampleEnable = 1;
    }
    iid := #run guid_from_text(ID3D12PipelineState_UUID);
    return ID3D12Device_CreateGraphicsPipelineState(renderer.device, desc, *iid, xx output);
}

#scope_file

#import "Basic";
#import "d3d12";
#import "dxgi";
Win :: #import "Windows";

OPTIONS19 :: cast(D3D12_FEATURE) 48;
RASTERIZER2 :: cast(D3D12_PIPELINE_STATE_SUBOBJECT_TYPE) 28;

Options_19 :: struct {
    mismatching_output_dimensions: Win.BOOL;
    sample_counts_with_no_outputs: u32;
    point_sampling_addresses_never_round_up, newest_rasterizer, narrow_lines, anisotropic_filter_with_point_levels: Win.BOOL;
    most_samplers, most_samplers_with_static_ones, most_views: u32;
    compute_only_custom_heap: Win.BOOL;
}

Line_Mode :: enum u32 {
    ALIASED;
    ALPHA_ANTIALIASED;
    WIDE;
    NARROW;
}

Newest_Rasterizer :: struct {
    fill: D3D12_FILL_MODE;
    cull: D3D12_CULL_MODE;
    front_counter_clockwise: Win.BOOL;
    depth_bias, depth_bias_clamp, slope_scaled_depth_bias: float32;
    depth_clip: Win.BOOL;
    lines: Line_Mode;
    forced_sample_count: u32;
    conservative: u32;
}
#assert size_of(Newest_Rasterizer) == 40;

Part :: struct (Value: Type, kind: D3D12_PIPELINE_STATE_SUBOBJECT_TYPE) {
    type := kind #align 8;
    value: Value;
}

Pipeline_Parts :: struct {
    root:       Part(*ID3D12RootSignature, .ROOT_SIGNATURE);
    vertex:     Part(D3D12_SHADER_BYTECODE, .VS);
    pixel:      Part(D3D12_SHADER_BYTECODE, .PS);
    blend:      Part(D3D12_BLEND_DESC, .BLEND);
    mask:       Part(u32, .SAMPLE_MASK);
    rasterizer: Part(Newest_Rasterizer, RASTERIZER2);
    depth:      Part(D3D12_DEPTH_STENCIL_DESC, .DEPTH_STENCIL);
    layout:     Part(D3D12_INPUT_LAYOUT_DESC, .INPUT_LAYOUT);
    topology:   Part(D3D12_PRIMITIVE_TOPOLOGY_TYPE, .PRIMITIVE_TOPOLOGY);
    outputs:    Part(D3D12_RT_FORMAT_ARRAY, .RENDER_TARGET_FORMATS);
    distances:  Part(DXGI_FORMAT, .DEPTH_STENCIL_FORMAT);
    samples:    Part(DXGI_SAMPLE_DESC, .SAMPLE_DESC);
}

offers_narrow_lines :: () -> bool {
    options: Options_19;
    hr := ID3D12Device_CheckFeatureSupport(renderer.device, OPTIONS19, *options, size_of(Options_19));
    return hr >= 0 && options.newest_rasterizer && options.narrow_lines;
}

create_with_narrow_lines :: (using desc: *D3D12_GRAPHICS_PIPELINE_STATE_DESC, output: **ID3D12PipelineState) -> s32 {
    parts: Pipeline_Parts;
    parts.root.value = pRootSignature;
    parts.vertex.value = VS;
    parts.pixel.value = PS;
    parts.blend.value = BlendState;
    parts.mask.value = SampleMask;
    parts.rasterizer.value = .{
        fill = RasterizerState.FillMode, cull = RasterizerState.CullMode, front_counter_clockwise = RasterizerState.FrontCounterClockwise,
        depth_clip = RasterizerState.DepthClipEnable, lines = .NARROW
    };
    parts.depth.value = DepthStencilState;
    parts.layout.value = InputLayout;
    parts.topology.value = PrimitiveTopologyType;
    parts.outputs.value = .{RTFormats = RTVFormats, NumRenderTargets = NumRenderTargets};
    parts.distances.value = DSVFormat;
    parts.samples.value = SampleDesc;

    device: *ID3D12Device2;
    defer release(device);
    iid := #run guid_from_text(ID3D12Device2_UUID);
    hr := Win.IUnknown_QueryInterface(xx renderer.device, *iid, xx *device);
    if hr < 0 return hr;
    stream := D3D12_PIPELINE_STATE_STREAM_DESC.{size_of(Pipeline_Parts), *parts};
    iid = #run guid_from_text(ID3D12PipelineState_UUID);
    return ID3D12Device2_CreatePipelineState(device, *stream, *iid, xx output);
}
