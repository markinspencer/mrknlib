struct VertexOutput {
    float4 position : SV_Position;
    float4 color : COLOR0;
    float2 texel : TEXCOORD0;
    nointerpolation float4 bounds : TEXCOORD1;
};

VertexOutput main(float2 position : POSITION,
                  float4 color : COLOR0,
                  float2 texel : TEXCOORD0,
                  float4 bounds : TEXCOORD1) {
    VertexOutput vertex;
#ifndef __spirv__
    position.y = -position.y;
#endif
    vertex.position = float4(position, 0, 1);
    vertex.color = color;
    vertex.texel = texel;
    vertex.bounds = bounds;
    return vertex;
}
