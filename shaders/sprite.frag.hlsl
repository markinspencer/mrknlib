#include "effect.hlsli"
#include "sampling.hlsli"

float4 main(float4 position : SV_Position,
            float4 color : COLOR0,
            float2 texel : TEXCOORD0,
            nointerpolation float4 bounds : TEXCOORD1) : SV_Target0 {
    return shade(sampling::readTexture(texel, bounds) * color);
}
