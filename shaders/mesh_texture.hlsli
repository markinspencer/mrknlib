#include "texture.hlsli"

#ifdef MRKN_FILTERED_MESH
#ifdef __spirv__
[[vk::binding(0, 1)]]
#endif
SamplerState meshSampler : register(s0);

float3 readMeshTexel(float2 uv) {
    return straightColor(image.Sample(meshSampler, uv)).rgb;
}
#else
float3 readMeshTexel(float2 uv) {
    uint width, height;
    image.GetDimensions(width, height);
    float2 size = float2(width, height);
    int2 pixel = int2(clamp(uv * size, 0, size - 1));
    return loadTexel(pixel).rgb;
}
#endif
