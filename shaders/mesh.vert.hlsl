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

struct VertexOutput {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
    nointerpolation float4 tint : COLOR0;
};

VertexOutput main(float3 position : POSITION, float2 uv : TEXCOORD0) {
    VertexOutput vertex;
    vertex.position = mesh.x * position.x + mesh.y * position.y + mesh.z * position.z + mesh.offset;
    vertex.uv = uv;
    vertex.tint = mesh.tint;
    return vertex;
}
