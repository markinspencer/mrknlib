[[vk::constant_id(0)]] const uint drawableWidth = 0;
[[vk::constant_id(1)]] const uint drawableHeight = 0;

struct VertexOutput {
    float4 position : SV_Position;
    [[vk::location(0)]] float4 color : COLOR0;
    [[vk::location(1)]] nointerpolation float2 unitsPerPixel : TEXCOORD0;
    [[vk::location(2)]] nointerpolation float4 circle : TEXCOORD1;
};

VertexOutput main([[vk::location(0)]] float2 position : POSITION,
                  [[vk::location(1)]] float4 color : COLOR0,
                  [[vk::location(2)]] float2 logicalSize : TEXCOORD0,
                  [[vk::location(3)]] float4 circle : TEXCOORD1) {
    VertexOutput vertex;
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
