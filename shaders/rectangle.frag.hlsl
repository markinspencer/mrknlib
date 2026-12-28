#include "effect.hlsli"

float4 main(float4 position : SV_Position,
            float4 color : COLOR0,
            nointerpolation float2 unitsPerPixel : TEXCOORD0,
            nointerpolation float4 circle : TEXCOORD1
#ifndef __spirv__
            , uint sampleIndex : SV_SampleIndex
#endif
) : SV_Target0 {
    if (circle.z > 0) {
#ifndef __spirv__
        position.xy = floor(position.xy) + 0.5 + GetRenderTargetSamplePosition(sampleIndex);
#endif
        float2 offset = position.xy * unitsPerPixel - circle.xy;
        float scale = circle.z > 1e18 ? 1e-20 : circle.z < 1e-18 ? 1e20 : 1;
        float2 radii = circle.zw * scale;
        offset *= scale;
        float distanceSquared = dot(offset, offset);
        if (distanceSquared >= radii.x * radii.x || distanceSquared < radii.y * radii.y) discard;
    }
    return shade(color);
}
