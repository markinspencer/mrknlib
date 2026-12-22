#include "effect.hlsli"
#include "texture.hlsli"

float4 main([[vk::location(0)]] float4 color : COLOR0,
            [[vk::location(1)]] float2 texel : TEXCOORD0,
            [[vk::location(2)]] nointerpolation float4 bounds : TEXCOORD1) : SV_Target0 {
    int2 pixel = int2(clamp(texel, bounds.xy, bounds.zw));
    return shade(loadTexel(pixel) * color);
}
