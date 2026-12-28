#include "texture.hlsli"

namespace sampling {

#ifdef __spirv__
[[vk::constant_id(1)]] const uint filter = 0;
[[vk::constant_id(2)]] const uint wrap = 0;
[[vk::constant_id(3)]] const uint smallerLevels = 0;
#else
static const uint filter = textureFilter;
static const uint wrap = textureWrap;
static const uint smallerLevels = textureSmallerLevels;
#endif

static const uint POINT = 0;
static const uint TRILINEAR = 2;
static const uint ANISOTROPIC_4X = 3;

static const uint INSIDE = 0;
static const uint CLAMP = 2;
static const uint MIRROR_REPEAT = 3;
static const uint MIRROR_CLAMP = 4;

static const float ROUNDING = 1.0 / 256;
static const float LONGEST_STEP = 1 << 30;

struct Level {
    uint number;
    int2 size;
    float2 scale;
    int2 first;
    int2 last;
};

Level findLevel(float4 bounds, uint number) {
    Level level;
    level.number = number;
    level.size = 1;
    level.scale = 1;
    level.first = int2(bounds.xy);
    level.last = int2(bounds.zw);
    if (wrap != INSIDE || smallerLevels != 0) {
        uint width, height, levels;
        image.GetDimensions(number, width, height, levels);
        level.size = int2(width, height);
        if (number > 0) {
            image.GetDimensions(0, width, height, levels);
            level.scale = float2(level.size) / float2(width, height);
            level.first = int2(floor(bounds.xy * level.scale + ROUNDING));
            level.last = max(int2(ceil((bounds.zw + 1) * level.scale - ROUNDING)) - 1, level.first);
        }
    }
    return level;
}

int2 wrapped(int2 pixel, int2 size) {
    if (wrap == CLAMP) return clamp(pixel, 0, size - 1);
    int2 fromEdge = max(pixel, -1 - pixel);
    if (wrap == MIRROR_CLAMP) return min(fromEdge, size - 1);
    if (wrap == MIRROR_REPEAT) {
        int2 inPair = int2(uint2(fromEdge) % uint2(2 * size));
        return min(inPair, 2 * size - 1 - inPair);
    }
    int2 inCopy = int2(uint2(fromEdge) % uint2(size));
    return select(pixel < 0, size - 1 - inCopy, inCopy);
}

float4 loadStored(int2 pixel, Level level) {
    pixel = clamp(pixel, level.first, level.last);
    if (wrap != INSIDE) pixel = wrapped(pixel, level.size);
    float4 color = image.Load(int3(pixel, level.number));
    if (premultiplied == 2) color.a = min(color.a, 1);
    return color;
}

float4 readLevel(float2 texel, float4 bounds, uint number) {
    Level level = findLevel(bounds, number);
    texel = clamp(texel * level.scale, float2(level.first), float2(level.last + 1));
    if (filter == POINT) return loadStored(int2(floor(texel)), level);
    float2 corner = floor(texel - 0.5);
    float2 part = texel - 0.5 - corner;
    int2 pixel = int2(corner);
    float4 above = lerp(loadStored(pixel, level), loadStored(pixel + int2(1, 0), level), part.x);
    float4 below = lerp(loadStored(pixel + int2(0, 1), level), loadStored(pixel + int2(1, 1), level), part.x);
    return lerp(above, below, part.y);
}

float4 readLevels(float2 texel, float4 bounds, float number) {
    if (filter < TRILINEAR) return readLevel(texel, bounds, uint(ceil(number + 0.5) - 1));
    float full = floor(number);
    float4 color = readLevel(texel, bounds, uint(full));
    if (number > full) color = lerp(color, readLevel(texel, bounds, uint(full) + 1), number - full);
    return color;
}

float4 readTexture(float2 texel, float4 bounds) {
    if (smallerLevels == 0 && filter < ANISOTROPIC_4X) return straightColor(readLevel(texel, bounds, 0));
    float2 across = clamp(ddx(texel), -LONGEST_STEP, LONGEST_STEP);
    float2 down = clamp(ddy(texel), -LONGEST_STEP, LONGEST_STEP);
    float2 longer = across;
    float shorterLength = length(down);
    if (length(across) < length(down)) {
        longer = down;
        shorterLength = length(across);
    }
    uint probes = 1;
    if (filter >= ANISOTROPIC_4X) {
        float most = 4u << (filter - ANISOTROPIC_4X);
        probes = uint(clamp(ceil(length(longer) / max(shorterLength, 1) - ROUNDING), 1, most));
    }
    float number = 0;
    if (smallerLevels != 0) {
        uint width, height, levels;
        image.GetDimensions(0, width, height, levels);
        number = min(log2(max(length(longer) / probes, 1)), levels - 1);
    }
    float4 sum = 0;
    for (uint probe = 0; probe < probes; probe++) {
        float2 offset = longer * ((probe + 0.5) / probes - 0.5);
        sum += readLevels(texel + offset, bounds, number);
    }
    return straightColor(sum / probes);
}

}
