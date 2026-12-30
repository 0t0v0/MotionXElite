#include <metal_stdlib>
#include "CommonTypes.h"
using namespace metal;

static inline float hash21(float2 p) {
    p = fract(p * float2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static inline float luma(float3 c) {
    return dot(c, float3(0.2126, 0.7152, 0.0722));
}

// 1. Cinematic Bloom & Glow
kernel void vfx_bloom_glow(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    float threshold = clamp(u.param0, 0.05, 0.98);
    float radius = mix(0.003, 0.028, clamp(u.param1, 0.0, 1.0));
    float warmth = u.param2;

    float3 accum = float3(0.0);
    float totalW = 0.0;
    const int taps = 12;
    for (int i = 0; i < taps; ++i) {
        float angle = (float(i) / float(taps)) * 6.2831853;
        float2 dir = float2(cos(angle), sin(angle));
        for (int ring = 1; ring <= 2; ++ring) {
            float r = radius * float(ring);
            float3 sampleCol = inTex.sample(s, uv + dir * r).rgb;
            float bright = max(0.0, luma(sampleCol) - threshold);
            float w = 1.0 / float(ring);
            accum += sampleCol * bright * w;
            totalW += w;
        }
    }
    float3 bloom = (accum / max(0.001, totalW)) * float3(1.0 + warmth * 0.25, 1.0, 1.0 - warmth * 0.2);
    float3 finalRGB = base.rgb + bloom * u.intensity * 1.65;
    outTex.write(float4(finalRGB, base.a), gid);
}

// 2. Photographic Film Grain
kernel void vfx_film_grain(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    float grainScale = mix(0.5, 3.0, clamp(u.param0, 0.05, 1.0));
    float2 cell = floor(float2(gid) / grainScale);
    float nR = hash21(cell + fract(u.time * 13.7));
    float nG = hash21(cell + fract(u.time * 17.3) + 19.1);
    float nB = hash21(cell + fract(u.time * 23.1) + 41.7);
    float3 grain = (float3(nR, nG, nB) - 0.5) * 0.22 * u.intensity;
    // Film grain is strongest in midtones
    float midMask = 1.0 - abs(luma(base.rgb) * 2.0 - 1.0);
    float3 result = clamp(base.rgb + grain * (0.45 + 0.55 * midMask), 0.0, 1.0);
    outTex.write(float4(result, base.a), gid);
}

// 3. Film Halation (red-orange highlight scatter)
kernel void vfx_halation(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    float threshold = clamp(u.param0, 0.2, 0.98);
    float spread = mix(0.004, 0.025, clamp(u.param1, 0.0, 1.0));
    float halo = 0.0;
    for (int i = 0; i < 8; ++i) {
        float ang = float(i) * 0.785398;
        float2 off = float2(cos(ang), sin(ang)) * spread;
        float3 col = inTex.sample(s, uv + off).rgb;
        halo += max(0.0, luma(col) - threshold);
    }
    halo = (halo / 8.0) * u.intensity * 1.4;
    float3 halationTint = float3(1.0, 0.28, 0.08) * halo;
    outTex.write(float4(clamp(base.rgb + halationTint, 0.0, 1.0), base.a), gid);
}

// 4. Chromatic Aberration
kernel void vfx_chromatic_aberration(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float2 centered = uv - 0.5;
    float dist = length(centered);
    float amount = u.intensity * u.param0 * 0.025 * (0.4 + dist * 1.4);
    float angle = u.param1 * 0.01745329;
    float2 dir = (u.param1 > 0.001) ? float2(cos(angle), sin(angle)) : normalize(centered + 1e-5);

    float r = inTex.sample(s, uv + dir * amount).r;
    float g = inTex.sample(s, uv).g;
    float b = inTex.sample(s, uv - dir * amount).b;
    float a = inTex.sample(s, uv).a;
    outTex.write(float4(r, g, b, a), gid);
}

// 5. Lens Distortion
kernel void vfx_lens_distortion(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float2 p = (uv - 0.5) * 2.0;
    float r2 = dot(p, p);
    float k = u.param0 * u.intensity * 0.65;
    float scale = max(0.5, u.param1);
    float2 warped = (p * (1.0 + k * r2)) / scale;
    float2 sampleUV = warped * 0.5 + 0.5;
    if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0) {
        outTex.write(float4(0.0, 0.0, 0.0, 1.0), gid);
        return;
    }
    outTex.write(inTex.sample(s, sampleUV), gid);
}

// 6. Anamorphic Lens Flare
kernel void vfx_lens_flare(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    float2 lightPos = float2(0.5 + 0.35 * sin(u.time * 0.6), 0.35 + 0.15 * cos(u.time * 0.4));
    float2 d = uv - lightPos;
    float radial = exp(-length(d) * mix(5.0, 14.0, 1.0 - clamp(u.param0, 0.0, 1.0)));
    float streak = exp(-abs(d.y) * 90.0) * exp(-abs(d.x) * 2.8);
    float ghost = exp(-length(uv - (1.0 - lightPos)) * 12.0) * 0.45;
    float3 flareColor = float3(1.0, 0.84, 0.55) * radial + float3(0.45, 0.72, 1.0) * streak + float3(0.95, 0.6, 0.25) * ghost;
    outTex.write(float4(clamp(base.rgb + flareColor * u.intensity, 0.0, 1.0), base.a), gid);
}

// 7. Depth of Field & Directional Motion Blur
kernel void vfx_dof_and_motion_blur(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;

    float mode = u.param2; // < 0.5 = DoF, >= 0.5 = Motion Blur
    float4 accum = float4(0.0);
    if (mode < 0.5) {
        float focusY = clamp(u.param0, 0.1, 0.9);
        float coc = abs(uv.y - focusY) * u.intensity * 0.025;
        const int rings = 10;
        for (int i = 0; i < rings; ++i) {
            float a = float(i) * 0.6283185;
            accum += inTex.sample(s, uv + float2(cos(a), sin(a)) * coc);
        }
        outTex.write(accum / float(rings), gid);
    } else {
        float angle = u.param0 * 6.2831853;
        float2 dir = float2(cos(angle), sin(angle)) * u.intensity * 0.03;
        const int samples = 9;
        for (int i = 0; i < samples; ++i) {
            float t = (float(i) / float(samples - 1)) - 0.5;
            accum += inTex.sample(s, uv + dir * t);
        }
        outTex.write(accum / float(samples), gid);
    }
}

// 8. Cinematic Vignette
kernel void vfx_vignette(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);
    float dist = distance(uv, float2(0.5, 0.5));
    float vig = smoothstep(0.85, 0.25, dist * (1.0 + u.param0 * 0.6));
    float factor = mix(1.0, vig, clamp(u.intensity, 0.0, 1.0));
    outTex.write(float4(base.rgb * factor, base.a), gid);
}
