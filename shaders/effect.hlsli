#ifdef MRKN_EFFECT
float4 effect(float4 color, float4 parameters);
#include <mrkn-effect.hlsli.tmp>

struct EffectConstants {
    float4 parameters;
};

[[vk::push_constant]] ConstantBuffer<EffectConstants> constants;

float4 shade(float4 color) {
    return effect(color, constants.parameters);
}
#else
float4 shade(float4 color) {
    return color;
}
#endif
