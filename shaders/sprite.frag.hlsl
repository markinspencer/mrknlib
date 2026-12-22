#include "effect.hlsli"
#include "texture.hlsli"

float4 main(float4 position : SV_Position,
            float4 color : COLOR0,
            float2 texel : TEXCOORD0,
            nointerpolation float4 bounds : TEXCOORD1) : SV_Target0 {
    int2 pixel = int2(clamp(texel, bounds.xy, bounds.zw));
    return shade(loadTexel(pixel) * color);
}
