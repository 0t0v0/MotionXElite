#ifndef MOTIONX_COMMON_TYPES_H
#define MOTIONX_COMMON_TYPES_H

#include <simd/simd.h>

typedef struct {
    float time;
    float intensity;
    float param0;
    float param1;
    float param2;
    float param3;
    simd_float2 resolution;
} VFXUniforms;

typedef struct {
    int32_t blendMode;
    float opacity;
    int32_t maskShape;       // 0=none, 1=rect, 2=circle, 3=texture
    int32_t maskInverted;
    simd_float2 maskCenter;
    simd_float2 maskSize;
    float maskRotation;
    float maskFeather;
    float maskExpansion;
    float cornerRadius;
    int32_t chromaEnabled;
    simd_float3 chromaKeyColor;
    float chromaTolerance;
    float chromaSoftness;
    float chromaSpill;
    int32_t lumaEnabled;
    float lumaLow;
    float lumaHigh;
    float lumaSoftness;
    int32_t lumaInvert;
} CompositorUniforms;

typedef struct {
    int32_t inputColorSpace;   // 0=Rec709, 1=AppleLog, 2=HLG, 3=PQ, 4=DisplayP3
    float exposure;
    float contrast;
    float saturation;
    float vibrance;
    float temperature;
    float tint;
    float shadows;
    float midtones;
    float highlights;
    simd_float4 lift;          // rgb + lum
    simd_float4 gamma;         // rgb + lum
    simd_float4 gain;          // rgb + lum
    float hueVsHue[6];
    float hueVsSat[6];
    float hueVsLum[6];
    int32_t hslEnabled;
    float hslHueCenter;
    float hslHueWidth;
    float hslSatMin;
    float hslSatMax;
    float hslLumMin;
    float hslLumMax;
    float hslSoftness;
    float hslShiftH;
    float hslShiftS;
    float hslShiftL;
    float skinProtect;
    float skinHueShift;
    int32_t filmStock;
    float filmGrain;
    float lutIntensity;
    int32_t lutEnabled;
    float time;
} ColorGradeUniforms;

#endif /* MOTIONX_COMMON_TYPES_H */
