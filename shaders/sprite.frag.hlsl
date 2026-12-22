#include "effect.hlsli"

[[vk::binding(0, 0)]] Texture2D<float4> image : register(t0);
[[vk::constant_id(0)]] const uint premultiplied = 0;

float4 main([[vk::location(0)]] float4 color : COLOR0,
            [[vk::location(1)]] float2 texel : TEXCOORD0,
            [[vk::location(2)]] nointerpolation float4 bounds : TEXCOORD1) : SV_Target0 {
    int2 pixel = int2(clamp(texel, bounds.xy, bounds.zw));
    float4 sampleColor = image.Load(int3(pixel, 0));
    if (premultiplied != 0 && sampleColor.a > 0) {
        sampleColor.rgb = saturate(sampleColor.rgb / sampleColor.a);
    }
    return shade(sampleColor * color);
}
