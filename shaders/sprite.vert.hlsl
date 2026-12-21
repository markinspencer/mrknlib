struct VertexOutput {
    float4 position : SV_Position;
    [[vk::location(0)]] float4 color : COLOR0;
    [[vk::location(1)]] float2 texel : TEXCOORD0;
    [[vk::location(2)]] nointerpolation float4 bounds : TEXCOORD1;
};

VertexOutput main([[vk::location(0)]] float2 position : POSITION,
                  [[vk::location(1)]] float4 color : COLOR0,
                  [[vk::location(2)]] float2 texel : TEXCOORD0,
                  [[vk::location(3)]] float4 bounds : TEXCOORD1) {
    VertexOutput vertex;
    vertex.position = float4(position, 0, 1);
    vertex.color = color;
    vertex.texel = texel;
    vertex.bounds = bounds;
    return vertex;
}
