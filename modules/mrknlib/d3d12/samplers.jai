#scope_module

Mesh_Samplers :: struct {
    heap: *ID3D12DescriptorHeap;
    first: D3D12_GPU_DESCRIPTOR_HANDLE;
    stride: u32;
}

mesh_sampler :: (sampling: Sampling) -> D3D12_GPU_DESCRIPTOR_HANDLE {
    using renderer.mesh_samplers;
    slot := (cast(u64) sampling.filter * WRAPS + cast(u64) sampling.wrap) * 2 + cast(u64) sampling.smaller_levels;
    return .{first.ptr + slot * stride};
}

create_mesh_samplers :: () -> string {
    using renderer.mesh_samplers;
    desc: D3D12_DESCRIPTOR_HEAP_DESC = .{Type = .SAMPLER, NumDescriptors = FILTERS * WRAPS * 2, Flags = .SHADER_VISIBLE};
    iid := #run guid_from_text(ID3D12DescriptorHeap_UUID);
    hr := ID3D12Device_CreateDescriptorHeap(renderer.device, *desc, *iid, xx *heap);
    if hr < 0 return failure("CreateDescriptorHeap for samplers", hr);
    ID3D12DescriptorHeap_GetGPUDescriptorHandleForHeapStart(heap, *first);
    stride = ID3D12Device_GetDescriptorHandleIncrementSize(renderer.device, .SAMPLER);
    place: D3D12_CPU_DESCRIPTOR_HANDLE;
    ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(heap, *place);
    for filter: 0..FILTERS - 1 for wrap: 0..WRAPS - 1 for smaller_levels: bool.[false, true] {
        sampler := sampler_desc(.{filter = xx filter, wrap = xx wrap, smaller_levels = smaller_levels});
        ID3D12Device_CreateSampler(renderer.device, *sampler, place);
        place.ptr += stride;
    }
    return "";
}

#scope_file

FILTERS :: 6;
WRAPS :: 4;

sampler_desc :: (sampling: Sampling) -> D3D12_SAMPLER_DESC {
    using sampling;
    beyond_edge: D3D12_TEXTURE_ADDRESS_MODE = .CLAMP;
    if wrap == {
        case .REPEAT;        beyond_edge = .WRAP;
        case .MIRROR_REPEAT; beyond_edge = .MIRROR;
    }
    desc: D3D12_SAMPLER_DESC = .{
        Filter = .MIN_MAG_MIP_LINEAR, AddressU = beyond_edge, AddressV = beyond_edge, AddressW = beyond_edge,
        MaxAnisotropy = 1, ComparisonFunc = .NEVER, MaxLOD = ifx smaller_levels then D3D12_FLOAT32_MAX else 0
    };
    if filter == {
        case .POINT;           desc.Filter = .MIN_MAG_MIP_POINT;
        case .BILINEAR;        desc.Filter = .MIN_MAG_LINEAR_MIP_POINT;
        case .ANISOTROPIC_4X;  desc.MaxAnisotropy = 4;
        case .ANISOTROPIC_8X;  desc.MaxAnisotropy = 8;
        case .ANISOTROPIC_16X; desc.MaxAnisotropy = 16;
    }
    if filter >= .ANISOTROPIC_4X desc.Filter = .ANISOTROPIC;
    return desc;
}

#import "Basic";
#import "d3d12";
