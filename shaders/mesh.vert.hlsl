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

VertexOutput main(float3 position : POSITION, float2 uv : TEXCOORD0
#ifdef MRKN_VERTEX_COLORS
                  , float4 color : COLOR1
#endif
) {
    VertexOutput vertex = projectMesh(position, uv, mesh.x, mesh.y, mesh.z, mesh.offset, mesh.tint);
#ifdef MRKN_VERTEX_COLORS
    vertex.color = color;
#endif
    return vertex;
}
