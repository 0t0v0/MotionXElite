#include <metal_stdlib>
#include "CommonTypes.h"
using namespace metal;

static inline float3 applyBlendMode(float3 bg, float3 fg, int32_t mode) {
    switch (mode) {
        case 1: return bg * fg; // multiply
        case 2: return 1.0 - (1.0 - bg) * (1.0 - fg); // screen
        case 3: return mix(2.0 * bg * fg, 1.0 - 2.0 * (1.0 - bg) * (1.0 - fg), step(0.5, bg)); // overlay
        case 4: return min(bg, fg); // darken
        case 5: return max(bg, fg); // lighten
        case 6: return min(float3(1.0), bg / max(float3(0.001), 1.0 - fg)); // colorDodge
        case 7: return 1.0 - min(float3(1.0), (1.0 - bg) / max(float3(0.001), fg)); // colorBurn
        case 8: return (1.0 - 2.0 * fg) * bg * bg + 2.0 * fg * bg; // softLight
        case 9: return mix(2.0 * bg * fg, 1.0 - 2.0 * (1.0 - bg) * (1.0 - fg), step(0.5, fg)); // hardLight
        case 10: return abs(bg - fg); // difference
        case 11: return bg + fg - 2.0 * bg * fg; // exclusion
        case 12: return min(float3(1.0), bg + fg); // add
        case 13: return max(float3(0.0), bg - fg); // subtract
        case 14: { // hue-preserving tint
            float bgLum = dot(bg, float3(0.2126, 0.7152, 0.0722));
            float fgLum = max(0.001, dot(fg, float3(0.2126, 0.7152, 0.0722)));
            return clamp(fg * (bgLum / fgLum), 0.0, 1.0);
        }
        case 15: { // luminosity
            float bgLum = max(0.001, dot(bg, float3(0.2126, 0.7152, 0.0722)));
            float fgLum = dot(fg, float3(0.2126, 0.7152, 0.0722));
            return clamp(bg * (fgLum / bgLum), 0.0, 1.0);
        }
        default: return fg; // normal
    }
}

static inline float evaluateShapeMask(float2 uv, constant CompositorUniforms &u) {
    if (u.maskShape == 0) return 1.0;
    float2 d = uv - u.maskCenter;
    float c = cos(-u.maskRotation);
    float s = sin(-u.maskRotation);
    float2 p = float2(d.x * c - d.y * s, d.x * s + d.y * c);
    float2 halfSize = max(float2(0.001), u.maskSize * 0.5 + u.maskExpansion);
    float feather = max(0.001, u.maskFeather);

    float sdf = 0.0;
    if (u.maskShape == 1) {
        // Rounded Rectangle SDF
        float2 q = abs(p) - halfSize + u.cornerRadius;
        sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - u.cornerRadius;
    } else {
        // Ellipse / Circle SDF
        float2 normP = p / halfSize;
        sdf = (length(normP) - 1.0) * min(halfSize.x, halfSize.y);
    }

    float alpha = 1.0 - smoothstep(-feather, feather, sdf);
    return (u.maskInverted != 0) ? (1.0 - alpha) : alpha;
}

// Multi-layer GPU Compositor supporting 16 Blend Modes, Shape/Texture/Bezier Masks, Chroma Key & Luma Key
kernel void composite_layer(
    texture2d<float, access::sample> bgTex [[texture(0)]],
    texture2d<float, access::sample> fgTex [[texture(1)]],
    texture2d<float, access::sample> maskTex [[texture(2)]],
    texture2d<float, access::write> outTex [[texture(3)]],
    constant CompositorUniforms &u [[buffer(0)]],
    uint2 gid [[thread_position_in_grid]]
) {
    if (gid.x >= outTex.get_width() || gid.y >= outTex.get_height()) return;
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = (float2(gid) + 0.5) / float2(outTex.get_width(), outTex.get_height());

    float4 bg = bgTex.sample(s, uv);
    float4 fg = fgTex.sample(s, uv);
    float alpha = fg.a * u.opacity;

    // 1. Chroma Key (YCbCr distance + green/blue spill suppression)
    if (u.chromaEnabled != 0) {
        float3 col = fg.rgb;
        float3 key = u.chromaKeyColor;
        float cb1 = -0.168736 * col.r - 0.331264 * col.g + 0.5 * col.b;
        float cr1 =  0.5 * col.r - 0.418688 * col.g - 0.081312 * col.b;
        float cb2 = -0.168736 * key.r - 0.331264 * key.g + 0.5 * key.b;
        float cr2 =  0.5 * key.r - 0.418688 * key.g - 0.081312 * key.b;
        float dist = length(float2(cb1 - cb2, cr1 - cr2));
        float keyAlpha = smoothstep(u.chromaTolerance, u.chromaTolerance + max(0.005, u.chromaSoftness), dist);
        alpha *= keyAlpha;

        // Green spill suppression
        float spillVal = max(0.0, col.g - max(col.r, col.b));
        fg.g -= spillVal * u.chromaSpill;
    }

    // 2. Luma Key
    if (u.lumaEnabled != 0) {
        float lum = dot(fg.rgb, float3(0.2126, 0.7152, 0.0722));
        float soft = max(0.005, u.lumaSoftness);
        float inBand = smoothstep(u.lumaLow, u.lumaLow + soft, lum) * (1.0 - smoothstep(u.lumaHigh - soft, u.lumaHigh, lum));
        float keyAlpha = (u.lumaInvert != 0) ? inBand : (1.0 - inBand);
        alpha *= keyAlpha;
    }

    // 3. Masking (Analytical Shape or Rasterized Freeform/Bezier/AI Matte)
    if (u.maskShape == 3) {
        float m = maskTex.sample(s, uv).r;
        alpha *= (u.maskInverted != 0) ? (1.0 - m) : m;
    } else if (u.maskShape != 0) {
        alpha *= evaluateShapeMask(uv, u);
    }

    float3 blended = applyBlendMode(bg.rgb, fg.rgb, u.blendMode);
    float3 outRGB = mix(bg.rgb, blended, clamp(alpha, 0.0, 1.0));
    float outA = max(bg.a, clamp(alpha, 0.0, 1.0));
    outTex.write(float4(outRGB, outA), gid);
}
