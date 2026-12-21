struct VertexOutput {
    float4 position : SV_Position;
    [[vk::location(0)]] float4 color : COLOR0;
};

VertexOutput main([[vk::location(0)]] float2 position : POSITION,
                  [[vk::location(1)]] float4 color : COLOR0) {
    VertexOutput vertex;
    vertex.position = float4(position, 0, 1);
    vertex.color = color;
    return vertex;
}
