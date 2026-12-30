#include <metal_stdlib>
#include "CommonTypes.h"
using namespace metal;

static inline float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static inline float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + float2(1.0, 0.0));
    float c = hash12(i + float2(0.0, 1.0));
    float d = hash12(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static inline float fbm(float2 p) {
    float v = 0.0;
    float amp = 0.5;
    for (int i = 0; i < 5; ++i) {
        v += amp * valueNoise(p);
        p = p * 2.03 + float2(17.1, 31.7);
        amp *= 0.5;
    }
    return v;
}

// Energy VFX: Lightning, Electric Arcs, Energy Aura, Plasma, Shockwaves, Energy Beams
kernel void vfx_energy_suite(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    int mode = int(round(u.param3)); // 0=lightning, 1=arcs, 2=aura, 3=plasma, 4=shockwave, 5=beam
    float t = u.time * max(0.2, u.param1 * 2.0);
    float3 fx = float3(0.0);

    if (mode == 0 || mode == 1) {
        // Lightning & Electric Arcs
        float jitter = (fbm(float2(uv.y * 7.0, t * 4.5)) - 0.5) * (mode == 0 ? 0.28 : 0.42);
        float boltDist = abs((uv.x - 0.5) + jitter);
        float core = exp(-boltDist * 85.0);
        float glow = exp(-boltDist * 14.0) * 0.65;
        fx = float3(0.55, 0.82, 1.0) * glow + float3(0.95, 0.98, 1.0) * core;
    } else if (mode == 2) {
        // Energy Aura around luminance edges
        float cL = dot(inTex.sample(s, uv + float2(-0.005, 0)).rgb, float3(0.3, 0.6, 0.1));
        float cR = dot(inTex.sample(s, uv + float2( 0.005, 0)).rgb, float3(0.3, 0.6, 0.1));
        float cU = dot(inTex.sample(s, uv + float2(0, -0.005)).rgb, float3(0.3, 0.6, 0.1));
        float cD = dot(inTex.sample(s, uv + float2(0,  0.005)).rgb, float3(0.3, 0.6, 0.1));
        float edge = length(float2(cR - cL, cD - cU)) * 6.0;
        float shimmer = fbm(uv * 8.0 - float2(0.0, t * 2.0));
        fx = float3(1.0, 0.72, 0.22) * edge * (0.6 + 0.8 * shimmer);
    } else if (mode == 3) {
        // Plasma field
        float n = fbm(uv * 5.0 + float2(t * 0.7, -t * 0.5));
        float v = sin(uv.x * 12.0 + n * 6.0 + t) * 0.5 + 0.5;
        fx = float3(v * 0.9, 0.25 + n * 0.5, 1.0 - v * 0.4) * 0.65;
    } else if (mode == 4) {
        // Shockwave radial distortion + ring
        float2 center = float2(u.param0, u.param1);
        float d = distance(uv, center);
        float ringRadius = fract(u.time * 0.55) * 0.75;
        float ring = exp(-pow((d - ringRadius) * 28.0, 2.0));
        float2 dir = normalize(uv - center + 1e-5);
        float4 displaced = inTex.sample(s, uv + dir * ring * 0.045 * u.intensity);
        float3 ringGlow = float3(0.65, 0.85, 1.0) * ring * 0.75 * u.intensity;
        outTex.write(float4(clamp(displaced.rgb + ringGlow, 0.0, 1.0), displaced.a), gid);
        return;
    } else {
        // Energy Beam
        float d = abs(uv.y - 0.5 + sin(uv.x * 18.0 - t * 6.0) * 0.015);
        float beam = exp(-d * 48.0) + exp(-d * 10.0) * 0.4;
        fx = float3(1.0, 0.8, 0.35) * beam;
    }

    outTex.write(float4(clamp(base.rgb + fx * u.intensity, 0.0, 1.0), base.a), gid);
}

// Atmospheric VFX: Smoke, Fog, Rain, Snow, Fire, Dust, Sparks, Floating/Magical Particles
kernel void vfx_atmospheric_suite(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    float4 base = inTex.sample(s, uv);

    int mode = int(round(u.param3)); // 0=smoke/fog, 1=rain, 2=snow, 3=fire, 4=sparks/dust/magic
    float t = u.time * max(0.25, u.param1 * 1.5);
    float density = clamp(u.param2, 0.1, 1.0);
    float3 result = base.rgb;

    if (mode == 0) {
        // Volumetric Smoke & Fog
        float cloud = fbm(uv * mix(2.5, 6.0, u.param0) + float2(t * 0.25, -t * 0.15));
        float fogMask = smoothstep(0.28, 0.85, cloud) * density * u.intensity;
        result = mix(result, float3(0.78, 0.82, 0.86), fogMask * 0.72);
    } else if (mode == 1) {
        // Slanted Rain streaks
        float2 p = uv * float2(48.0, 8.0) + float2(uv.y * 6.0, -t * 14.0);
        float cell = hash12(floor(p));
        float2 f = fract(p);
        float streak = step(1.0 - density * 0.35, cell) * smoothstep(0.18, 0.0, abs(f.x - 0.5)) * (1.0 - f.y);
        result = clamp(result + float3(0.75, 0.85, 0.95) * streak * u.intensity * 0.7, 0.0, 1.0);
    } else if (mode == 2) {
        // Layered Snowflakes
        float flakes = 0.0;
        for (int layer = 1; layer <= 3; ++layer) {
            float sc = 14.0 * float(layer);
            float2 p = uv * sc + float2(sin(t + float(layer)) * 0.6, -t * (0.8 + 0.4 * float(layer)));
            float h = hash12(floor(p));
            float2 f = fract(p) - 0.5;
            float d = length(f);
            flakes += step(1.0 - density * 0.25, h) * smoothstep(0.22, 0.04, d) / float(layer);
        }
        result = clamp(result + float3(0.96, 0.98, 1.0) * flakes * u.intensity, 0.0, 1.0);
    } else if (mode == 3) {
        // Procedural Fire rising from lower frame
        float n = fbm(float2(uv.x * 6.0, uv.y * 5.0 + t * 2.2));
        float heat = clamp((uv.y - 0.25) * 1.6 + (n - 0.45) * 1.1, 0.0, 1.0);
        float3 flame = mix(float3(0.9, 0.12, 0.02), float3(1.0, 0.88, 0.35), heat);
        float mask = smoothstep(0.32, 0.85, heat) * density * u.intensity;
        result = clamp(result + flame * mask, 0.0, 1.0);
    } else {
        // Glowing Sparks, Dust & Magical Particles
        float2 p = uv * 24.0 + float2(sin(uv.y * 4.0 + t) * 0.4, t * 1.8);
        float h = hash12(floor(p));
        float d = length(fract(p) - 0.5);
        float orb = step(1.0 - density * 0.28, h) * exp(-d * 10.0);
        float3 tint = mix(float3(1.0, 0.62, 0.18), float3(0.85, 0.72, 1.0), fract(h * 17.3));
        result = clamp(result + tint * orb * u.intensity * 1.3, 0.0, 1.0);
    }

    outTex.write(float4(result, base.a), gid);
}
