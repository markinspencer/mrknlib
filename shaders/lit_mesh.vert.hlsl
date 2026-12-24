struct LitVertex {
    float4 position : SV_Position;
    float2 uv : TEXCOORD0;
    nointerpolation float4 tint : COLOR0;
    float3 normal : NORMAL0;
    nointerpolation float4 light : TEXCOORD1;
};

LitVertex main(float3 position : POSITION,
               float2 uv : TEXCOORD0,
               float4 x : INSTANCE0,
               float4 y : INSTANCE1,
               float4 z : INSTANCE2,
               float4 offset : INSTANCE3,
               float4 tint : COLOR0,
               float3 normal : NORMAL0,
               float3 nx : INSTANCE4,
               float3 ny : INSTANCE5,
               float3 nz : INSTANCE6,
               float4 light : INSTANCE7) {
    LitVertex vertex;
    vertex.position = x * position.x + y * position.y + z * position.z + offset;
#ifndef __spirv__
    vertex.position.y = -vertex.position.y;
#endif
    vertex.uv = uv;
    vertex.tint = tint;
    vertex.normal = nx * normal.x + ny * normal.y + nz * normal.z;
    vertex.light = light;
    return vertex;
}
