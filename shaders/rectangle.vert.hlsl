#ifdef __spirv__
[[vk::constant_id(0)]] const uint drawableWidth = 0;
[[vk::constant_id(1)]] const uint drawableHeight = 0;
#else
cbuffer Drawable : register(b0) {
    uint drawableWidth, drawableHeight;
};
#endif

struct VertexOutput {
    float4 position : SV_Position;
    float4 color : COLOR0;
    nointerpolation float2 unitsPerPixel : TEXCOORD0;
    nointerpolation float4 circle : TEXCOORD1;
};

VertexOutput main(float2 position : POSITION,
                  float4 color : COLOR0,
                  float2 logicalSize : TEXCOORD0,
                  float4 circle : TEXCOORD1) {
    VertexOutput vertex;
#ifndef __spirv__
    position.y = -position.y;
#endif
    vertex.position = float4(position, 0, 1);
    vertex.color = color;
    float2 drawableSize = float2(drawableWidth, drawableHeight);
    vertex.unitsPerPixel = 1;
    if (drawableWidth != 0) {
        vertex.unitsPerPixel = select(logicalSize == drawableSize, 1.0, logicalSize / drawableSize);
    }
    vertex.circle = circle;
    return vertex;
}
