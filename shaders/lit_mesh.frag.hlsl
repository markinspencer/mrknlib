#include "mesh_texture.hlsli"

float4 main([[vk::location(0)]] float2 uv : TEXCOORD0,
            [[vk::location(1)]] nointerpolation float4 tint : COLOR0,
            [[vk::location(2)]] float3 normal : NORMAL0,
            [[vk::location(3)]] nointerpolation float4 light : TEXCOORD1) : SV_Target0 {
    float largest = max(max(abs(normal.x), abs(normal.y)), abs(normal.z));
    float diffuse = 0;
    if (largest > 0) {
        diffuse = max(0, dot(normalize(normal / largest), light.xyz));
    }
    return float4(readMeshTexel(uv) * tint.rgb * saturate(light.w + diffuse), 1);
}
