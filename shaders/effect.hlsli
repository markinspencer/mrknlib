#ifdef MRKN_EFFECT
float4 effect(float4 color, float4 parameters);
#include <mrkn-effect.hlsli.tmp>

struct EffectConstants {
    float4 parameters;
};

#ifdef __spirv__
[[vk::push_constant]]
#endif
ConstantBuffer<EffectConstants> constants : register(b0);

float4 shade(float4 color) {
    return effect(color, constants.parameters);
}
#else
float4 shade(float4 color) {
    return color;
}
#endif
