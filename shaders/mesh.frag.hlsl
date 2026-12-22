#include "texture.hlsli"

float4 main(float4 position : SV_Position, float2 uv : TEXCOORD0, nointerpolation float4 tint : COLOR0) : SV_Target0 {
    uint width, height;
    image.GetDimensions(width, height);
    float2 size = float2(width, height);
    int2 pixel = int2(clamp(uv * size, 0, size - 1));
    return float4(loadTexel(pixel).rgb * tint.rgb, 1);
}
