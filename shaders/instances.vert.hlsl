#include "mesh.hlsli"

VertexOutput main(float3 position : POSITION, float2 uv : TEXCOORD0,
                  float4 x : INSTANCE0, float4 y : INSTANCE1, float4 z : INSTANCE2,
                  float4 offset : INSTANCE3, float4 tint : COLOR0) {
    return projectMesh(position, uv, x, y, z, offset, tint);
}
