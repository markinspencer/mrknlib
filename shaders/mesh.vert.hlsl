#include "mesh.hlsli"

struct MeshConstants {
#ifdef __spirv__
    [[vk::offset(16)]]
#endif
    float4 x;
    float4 y;
    float4 z;
    float4 offset;
    float4 tint;
};

#ifdef __spirv__
[[vk::push_constant]]
#endif
ConstantBuffer<MeshConstants> mesh : register(b0);

VertexOutput main(float3 position : POSITION, float2 uv : TEXCOORD0) {
    return projectMesh(position, uv, mesh.x, mesh.y, mesh.z, mesh.offset, mesh.tint);
}
