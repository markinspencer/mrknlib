Texture2D<float4> image : register(t0);
#ifdef __spirv__
[[vk::constant_id(0)]] const uint premultiplied = 0;
#else
cbuffer TextureParameters : register(b1) {
    uint premultiplied;
};
#endif

float4 straightColor(float4 sampleColor) {
    if (premultiplied != 0 && sampleColor.a > 0) {
        sampleColor.rgb = saturate(sampleColor.rgb / sampleColor.a);
    }
    return sampleColor;
}

float4 loadTexel(int2 pixel) {
    return straightColor(image.Load(int3(pixel, 0)));
}
