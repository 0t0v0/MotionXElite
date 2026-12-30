#include <metal_stdlib>
#include "CommonTypes.h"
using namespace metal;

static inline float hash11(float p) {
    p = fract(p * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

// Digital VFX: Glitch, RGB Split, VHS, Datamosh-inspired, Pixel Sorting, Digital Distortion, Scan Lines
kernel void vfx_digital_suite(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    int mode = int(round(u.param3)); // 0=glitch, 1=vhs, 2=datamosh, 3=pixelsort, 4=scanlines

    if (mode == 0) {
        // Digital Glitch + RGB Split blocks
        float band = floor(uv.y * mix(10.0, 42.0, u.param0));
        float rnd = hash11(band + floor(u.time * 14.0) * 19.3);
        float shift = (rnd > 0.72) ? (rnd - 0.86) * 0.25 * u.intensity : 0.0;
        float2 gUV = float2(fract(uv.x + shift), uv.y);
        float r = inTex.sample(s, gUV + float2(0.008 * u.intensity, 0.0)).r;
        float g = inTex.sample(s, gUV).g;
        float b = inTex.sample(s, gUV - float2(0.008 * u.intensity, 0.0)).b;
        outTex.write(float4(r, g, b, 1.0), gid);
    } else if (mode == 1) {
        // VHS Tape tracking jitter + chroma bleed + scanlines
        float tracking = sin(uv.y * 120.0 + u.time * 18.0) * 0.002 * u.intensity;
        float tapeTear = step(0.96, fract(uv.y - u.time * 0.15)) * 0.025 * u.intensity;
        float2 vUV = float2(clamp(uv.x + tracking + tapeTear, 0.0, 1.0), uv.y);
        float r = inTex.sample(s, vUV + float2(0.006 * u.intensity, 0.0)).r;
        float g = inTex.sample(s, vUV).g;
        float b = inTex.sample(s, vUV - float2(0.006 * u.intensity, 0.0)).b;
        float scan = 0.88 + 0.12 * sin(uv.y * u.resolution.y * 1.5);
        float snow = (hash11(uv.x * 913.1 + uv.y * 271.7 + u.time * 60.0) - 0.5) * 0.12 * u.intensity;
        outTex.write(float4(clamp(float3(r, g, b) * scan + snow, 0.0, 1.0), 1.0), gid);
    } else if (mode == 2) {
        // Datamosh-inspired block motion vector smear
        float2 block = floor(uv * mix(16.0, 48.0, u.param0)) / mix(16.0, 48.0, u.param0);
        float h = hash11(block.x * 73.1 + block.y * 151.7 + floor(u.time * 4.0));
        float2 mv = float2(cos(h * 6.283), sin(h * 6.283)) * 0.06 * u.intensity * step(0.55, h);
        float4 col = inTex.sample(s, clamp(uv + mv, 0.0, 1.0));
        outTex.write(col, gid);
    } else if (mode == 3) {
        // Luminance-threshold Pixel Sorting stretch
        float4 base = inTex.sample(s, uv);
        float lum = dot(base.rgb, float3(0.2126, 0.7152, 0.0722));
        float threshold = clamp(u.param0, 0.2, 0.85);
        if (lum > threshold) {
            float stretch = (lum - threshold) * 0.18 * u.intensity;
            float4 sorted = inTex.sample(s, float2(uv.x, clamp(uv.y - stretch, 0.0, 1.0)));
            outTex.write(mix(base, sorted, 0.75), gid);
        } else {
            outTex.write(base, gid);
        }
    } else {
        // CRT Scan Lines
        float4 base = inTex.sample(s, uv);
        float freq = mix(180.0, 540.0, clamp(u.param0, 0.0, 1.0));
        float line = 1.0 - (0.35 * u.intensity) * (0.5 + 0.5 * sin(uv.y * freq));
        outTex.write(float4(base.rgb * line, base.a), gid);
    }
}

// Advanced VFX: Black Hole, Portal, Light Rays / Volumetric, Fractal, Displacement Map
kernel void vfx_advanced_suite(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture2d<float, access::write> outTex [[texture(1)]],
    constant VFXUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / u.resolution;
    int mode = int(round(u.param3)); // 0=blackHole, 1=portal, 2=lightRays, 3=fractal, 4=displacement

    if (mode == 0) {
        // Relativistic Black Hole Gravitational Lensing + Accretion Disk
        float2 center = float2(clamp(u.param0, 0.05, 0.95), clamp(u.param1, 0.05, 0.95));
        float2 d = uv - center;
        float aspect = u.resolution.x / max(1.0, u.resolution.y);
        float2 da = float2(d.x * aspect, d.y);
        float r = length(da);
        float eventHorizon = mix(0.05, 0.22, clamp(u.param2, 0.05, 0.9));
        if (r < eventHorizon) {
            outTex.write(float4(0.0, 0.0, 0.0, 1.0), gid);
            return;
        }
        float bend = (eventHorizon * eventHorizon * 1.45 * u.intensity) / max(0.001, r * r);
        float angle = atan2(da.y, da.x) + bend * 1.8;
        float2 lensedUV = center + float2(cos(angle) * r / aspect, sin(angle) * r) * (1.0 - min(0.45, bend * 0.3));
        float4 col = inTex.sample(s, clamp(lensedUV, 0.0, 1.0));
        float photonRing = exp(-pow((r - eventHorizon * 1.18) * 32.0, 2.0));
        float3 disk = float3(1.0, 0.68, 0.25) * photonRing * 1.6 * u.intensity;
        outTex.write(float4(clamp(col.rgb + disk, 0.0, 1.0), col.a), gid);
    } else if (mode == 1) {
        // Swirling Dimensional Portal with glowing sparks rim
        float2 center = float2(clamp(u.param0, 0.05, 0.95), clamp(u.param1, 0.05, 0.95));
        float2 d = uv - center;
        float r = length(d);
        float radius = mix(0.12, 0.42, clamp(u.param2, 0.05, 0.9));
        float swirl = exp(-r * 4.5) * u.intensity * 5.0;
        float ang = atan2(d.y, d.x) + swirl + u.time * 1.8;
        float2 pUV = center + float2(cos(ang), sin(ang)) * r;
        float4 base = inTex.sample(s, clamp(pUV, 0.0, 1.0));
        float rim = exp(-pow((r - radius) * 24.0, 2.0));
        float spark = 0.5 + 0.5 * sin(ang * 14.0 + u.time * 9.0);
        float3 portalGlow = float3(1.0, 0.58, 0.14) * rim * (0.7 + 0.8 * spark) * u.intensity;
        outTex.write(float4(clamp(base.rgb + portalGlow, 0.0, 1.0), base.a), gid);
    } else if (mode == 2) {
        // Volumetric God Rays / Light Rays radial march
        float2 origin = float2(0.5, 0.15);
        float2 delta = (uv - origin) / 24.0;
        float2 sampleUV = uv;
        float3 accum = float3(0.0);
        float decay = 0.94;
        float weight = 1.0;
        for (int i = 0; i < 24; ++i) {
            sampleUV -= delta;
            float3 sCol = inTex.sample(s, clamp(sampleUV, 0.0, 1.0)).rgb;
            float bright = max(0.0, dot(sCol, float3(0.2126, 0.7152, 0.0722)) - 0.55);
            accum += sCol * bright * weight;
            weight *= decay;
        }
        float4 base = inTex.sample(s, uv);
        outTex.write(float4(clamp(base.rgb + accum * 0.14 * u.intensity, 0.0, 1.0), base.a), gid);
    } else if (mode == 3) {
        // Kaleidoscope / Julia Fractal overlay
        float2 z = (uv - 0.5) * 2.6;
        float2 c = float2(-0.75 + 0.12 * sin(u.time * 0.5), 0.18 + 0.1 * cos(u.time * 0.4));
        int iter = 0;
        for (int i = 0; i < 28; ++i) {
            z = float2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
            if (dot(z, z) > 4.0) break;
            iter++;
        }
        float f = float(iter) / 28.0;
        float3 fractalRGB = float3(0.5 + 0.5 * cos(6.283 * (f + 0.05)), 0.5 + 0.5 * cos(6.283 * (f + 0.2)), 0.5 + 0.5 * cos(6.283 * (f + 0.4)));
        float4 base = inTex.sample(s, uv);
        outTex.write(float4(mix(base.rgb, fractalRGB, 0.45 * u.intensity), base.a), gid);
    } else {
        // Procedural Wave Displacement Map
        float dx = sin(uv.y * 28.0 + u.time * 3.2) * 0.02 * u.intensity;
        float dy = cos(uv.x * 24.0 - u.time * 2.7) * 0.02 * u.intensity;
        outTex.write(inTex.sample(s, clamp(uv + float2(dx, dy), 0.0, 1.0)), gid);
    }
}
