#include <metal_stdlib>
#include "CommonTypes.h"
using namespace metal;

static inline float3 rgb2hsv(float3 c) {
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 p = mix(float4(c.bg, K.wz), float4(c.gb, K.xy), step(c.b, c.g));
    float4 q = mix(float4(p.xyw, c.r), float4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return float3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

static inline float3 hsv2rgb(float3 c) {
    float4 K = float4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    float3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

/// Official Apple Log transfer function inverse approximation -> linear -> Rec.709 filmic rolloff
static inline float3 appleLogToRec709(float3 logRGB) {
    float3 lin = max(float3(0.0), pow(2.0, (logRGB - 0.56) * 8.5) - 0.036);
    // ACES-inspired filmic tone mapping for smooth highlight rolloff
    float3 mapped = (lin * (2.51 * lin + 0.03)) / (lin * (2.43 * lin + 0.59) + 0.14);
    return pow(clamp(mapped, 0.0, 1.0), float3(1.0 / 2.2));
}

static inline float sample6Sector(float hue01, constant float values[6]) {
    float scaled = fract(hue01) * 6.0;
    int i0 = int(floor(scaled)) % 6;
    int i1 = (i0 + 1) % 6;
    float frac = fract(scaled);
    return mix(values[i0], values[i1], frac);
}

// Complete GPU Color Grading Kernel:
// Apple Log IDT -> White Balance -> Exposure/Contrast -> Lift/Gamma/Gain Wheels ->
// Shadows/Midtones/Highlights -> RGB Curves LUT -> Hue vs Hue/Sat/Lum -> HSL Qualifier ->
// Skin Tone Correction -> Film Emulation -> 3D Cube LUT
kernel void color_grade_pipeline(
    texture2d<float, access::sample> inTex [[texture(0)]],
    texture1d<float, access::sample> curvesLUT [[texture(1)]],
    texture3d<float, access::sample> cubeLUT [[texture(2)]],
    texture2d<float, access::write> outTex [[texture(3)]],
    constant ColorGradeUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s2d(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler s1d(coord::normalized, address::clamp_to_edge, filter::linear);
    constexpr sampler s3d(coord::normalized, address::clamp_to_edge, filter::linear);

    float2 uv = (float2(gid) + 0.5) / float2(outTex.get_width(), outTex.get_height());
    float4 px = inTex.sample(s2d, uv);
    float3 rgb = px.rgb;

    // 1. Input Color Space Transform (Apple Log -> Rec.709 working space)
    if (u.inputColorSpace == 1) {
        rgb = appleLogToRec709(rgb);
    }

    // 2. White Balance (Temperature & Tint)
    rgb.r *= (1.0 + u.temperature * 0.25);
    rgb.b *= (1.0 - u.temperature * 0.25);
    rgb.g *= (1.0 + u.tint * 0.20);

    // 3. Exposure & Contrast
    rgb *= exp2(u.exposure);
    rgb = (rgb - 0.5) * u.contrast + 0.5;

    // 4. Lift / Gamma / Gain Color Wheels
    float3 liftTerm = u.lift.rgb + u.lift.w;
    float3 gammaTerm = max(float3(0.2), float3(1.0) - (u.gamma.rgb + u.gamma.w));
    float3 gainTerm = float3(1.0) + u.gain.rgb + u.gain.w;
    rgb = rgb * gainTerm + liftTerm * (1.0 - rgb);
    rgb = pow(max(rgb, float3(0.0)), gammaTerm);

    // 5. Shadows / Midtones / Highlights tonal zones
    float lum = dot(rgb, float3(0.2126, 0.7152, 0.0722));
    float shadowMask = 1.0 - smoothstep(0.0, 0.45, lum);
    float highlightMask = smoothstep(0.55, 1.0, lum);
    float midMask = clamp(1.0 - shadowMask - highlightMask, 0.0, 1.0);
    rgb += rgb * (shadowMask * u.shadows * 0.5 + midMask * u.midtones * 0.4 + highlightMask * u.highlights * 0.5);

    // 6. RGB & Master Curves via 1D baked 256-sample texture
    rgb = clamp(rgb, 0.0, 1.0);
    rgb.r = curvesLUT.sample(s1d, rgb.r).r;
    rgb.g = curvesLUT.sample(s1d, rgb.g).g;
    rgb.b = curvesLUT.sample(s1d, rgb.b).b;

    // 7. Saturation, Vibrance & Hue vs Hue/Sat/Lum
    float3 hsv = rgb2hsv(rgb);
    float hShift = sample6Sector(hsv.x, u.hueVsHue);
    float sShift = sample6Sector(hsv.x, u.hueVsSat);
    float lShift = sample6Sector(hsv.x, u.hueVsLum);

    // Skin Tone Protection (around ~20-35 degrees hue)
    float skinDist = abs(fract(hsv.x - 0.07 + 0.5) - 0.5);
    float skinMask = (1.0 - smoothstep(0.02, 0.09, skinDist)) * smoothstep(0.12, 0.35, hsv.y);
    float satMult = mix(u.saturation, 1.0, skinMask * u.skinProtect);

    hsv.x = fract(hsv.x + hShift * 0.25 + skinMask * u.skinHueShift * 0.08);
    float vibBoost = u.vibrance * (1.0 - hsv.y) * 0.5;
    hsv.y = clamp(hsv.y * satMult + sShift * 0.5 + vibBoost, 0.0, 1.0);
    hsv.z = clamp(hsv.z + lShift * 0.3, 0.0, 1.0);

    // 8. HSL Qualifier secondary grade
    if (u.hslEnabled != 0) {
        float hd = abs(fract(hsv.x - u.hslHueCenter + 0.5) - 0.5);
        float hm = 1.0 - smoothstep(u.hslHueWidth * 0.5, u.hslHueWidth * 0.5 + max(0.01, u.hslSoftness), hd);
        float sm = smoothstep(u.hslSatMin, u.hslSatMin + 0.05, hsv.y) * (1.0 - smoothstep(u.hslSatMax - 0.05, u.hslSatMax, hsv.y));
        float lm = smoothstep(u.hslLumMin, u.hslLumMin + 0.05, hsv.z) * (1.0 - smoothstep(u.hslLumMax - 0.05, u.hslLumMax, hsv.z));
        float qMask = hm * sm * lm;
        hsv.x = fract(hsv.x + u.hslShiftH * 0.2 * qMask);
        hsv.y = clamp(hsv.y + u.hslShiftS * 0.5 * qMask, 0.0, 1.0);
        hsv.z = clamp(hsv.z + u.hslShiftL * 0.4 * qMask, 0.0, 1.0);
    }

    rgb = hsv2rgb(hsv);

    // 9. Built-in Film Stock Emulation
    if (u.filmStock == 1) { // Kodak 2383 Print Film
        rgb = float3(pow(rgb.r, 0.94), pow(rgb.g, 1.0), pow(rgb.b, 1.07));
        rgb.b = mix(rgb.b, rgb.b + 0.04, 1.0 - lum);
    } else if (u.filmStock == 2) { // Fuji Eterna
        rgb = float3(rgb.r * 0.97, rgb.g * 1.03, rgb.b * 1.01);
    } else if (u.filmStock == 3) { // CineStill 800T Tungsten
        rgb = float3(rgb.r * 0.96, rgb.g * 1.0, rgb.b * 1.09);
    } else if (u.filmStock == 4) { // Kodak Portra 400
        rgb = float3(rgb.r * 1.04, rgb.g * 1.01, rgb.b * 0.95);
    } else if (u.filmStock == 5) { // Ilford HP5 B&W
        float bw = dot(rgb, float3(0.28, 0.60, 0.12));
        rgb = float3(bw);
    }

    // 10. 3D .cube LUT sampling
    if (u.lutEnabled != 0 && u.lutIntensity > 0.001) {
        float3 lutCol = cubeLUT.sample(s3d, clamp(rgb, 0.0, 1.0)).rgb;
        rgb = mix(rgb, lutCol, clamp(u.lutIntensity, 0.0, 1.0));
    }

    outTex.write(float4(clamp(rgb, 0.0, 1.0), px.a), gid);
}
