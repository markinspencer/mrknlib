#include "mesh_texture.hlsli"

float4 main(float4 position : SV_Position, float2 uv : TEXCOORD0, nointerpolation float4 tint : COLOR0
#ifdef MRKN_VERTEX_COLORS
            , float4 color : COLOR1
#endif
) : SV_Target0 {
#ifdef MRKN_VERTEX_COLORS
    tint *= color;
#endif
    return readMeshTexel(uv) * tint;
}
