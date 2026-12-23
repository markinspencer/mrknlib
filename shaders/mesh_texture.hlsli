#include "texture.hlsli"

float3 readMeshTexel(float2 uv) {
    uint width, height;
    image.GetDimensions(width, height);
    float2 size = float2(width, height);
    int2 pixel = int2(clamp(uv * size, 0, size - 1));
    return loadTexel(pixel).rgb;
}
