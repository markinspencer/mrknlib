#include "sampling.hlsli"

#ifdef MRKN_FILTERED_MESH
#ifdef __spirv__
[[vk::binding(0, 1)]]
#endif
SamplerState meshSampler : register(s0);

float4 readMeshTexel(float2 uv) {
    if (sampling::wrap == sampling::MIRROR_CLAMP) uv = abs(uv);
    return straightColor(image.Sample(meshSampler, uv));
}
#else
float4 readMeshTexel(float2 uv) {
    uint width, height;
    image.GetDimensions(width, height);
    float2 size = float2(width, height);
    if (sampling::wrap == sampling::INSIDE) return loadTexel(int2(clamp(uv * size, 0, size - 1)));
    if (sampling::wrap == sampling::CLAMP || sampling::wrap == sampling::MIRROR_CLAMP) uv = clamp(uv, -1, 1);
    else uv -= 2 * floor(uv / 2);
    return loadTexel(sampling::wrapped(int2(floor(uv * size)), int2(size)));
}
#endif
