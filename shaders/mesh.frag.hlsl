#include "mesh_texture.hlsli"

float4 main(float4 position : SV_Position, float2 uv : TEXCOORD0, nointerpolation float4 tint : COLOR0) : SV_Target0 {
    return float4(readMeshTexel(uv) * tint.rgb, 1);
}
