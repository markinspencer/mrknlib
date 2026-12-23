struct LitVertex {
    float4 position : SV_Position;
    [[vk::location(0)]] float2 uv : TEXCOORD0;
    [[vk::location(1)]] nointerpolation float4 tint : COLOR0;
    [[vk::location(2)]] float3 normal : NORMAL0;
    [[vk::location(3)]] nointerpolation float4 light : TEXCOORD1;
};

LitVertex main([[vk::location(0)]] float3 position : POSITION,
               [[vk::location(1)]] float2 uv : TEXCOORD0,
               [[vk::location(2)]] float4 x : INSTANCE0,
               [[vk::location(3)]] float4 y : INSTANCE1,
               [[vk::location(4)]] float4 z : INSTANCE2,
               [[vk::location(5)]] float4 offset : INSTANCE3,
               [[vk::location(6)]] float4 tint : COLOR0,
               [[vk::location(7)]] float3 normal : NORMAL0,
               [[vk::location(8)]] float3 nx : INSTANCE4,
               [[vk::location(9)]] float3 ny : INSTANCE5,
               [[vk::location(10)]] float3 nz : INSTANCE6,
               [[vk::location(11)]] float4 light : INSTANCE7) {
    LitVertex vertex;
    vertex.position = x * position.x + y * position.y + z * position.z + offset;
    vertex.uv = uv;
    vertex.tint = tint;
    vertex.normal = nx * normal.x + ny * normal.y + nz * normal.z;
    vertex.light = light;
    return vertex;
}
