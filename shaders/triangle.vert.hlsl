struct VertexOutput {
    float4 position : SV_Position;
    nointerpolation float4 color : COLOR0;
};

VertexOutput main(float4 position : POSITION, float4 color : COLOR0) {
    VertexOutput vertex;
#ifndef __spirv__
    position.y = -position.y;
#endif
    vertex.position = position;
    vertex.color = color;
    return vertex;
}
