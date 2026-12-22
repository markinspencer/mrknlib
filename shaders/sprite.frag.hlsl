#include "effect.hlsli"

[[vk::binding(0, 0)]] Texture2D<float4> image : register(t0);

float4 main([[vk::location(0)]] float4 color : COLOR0,
            [[vk::location(1)]] float2 texel : TEXCOORD0,
            [[vk::location(2)]] nointerpolation float4 bounds : TEXCOORD1) : SV_Target0 {
    int2 pixel = int2(clamp(texel, bounds.xy, bounds.zw));
    return shade(image.Load(int3(pixel, 0)) * color);
}
