struct VertexOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
    nointerpolation float4 tint : COLOR0;
};

VertexOutput projectMesh(float3 position, float2 uv, float4 x, float4 y, float4 z, float4 offset, float4 tint) {
    VertexOutput vertex;
    vertex.position = x * position.x + y * position.y + z * position.z + offset;
#ifndef __spirv__
    vertex.position.y = -vertex.position.y;
#endif
    vertex.uv = uv;
    vertex.tint = tint;
    return vertex;
}
