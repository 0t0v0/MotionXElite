# MOTION X ELITE — Architecture & Apple Silicon Design

## Overview
**MOTION X ELITE** is a modular, native iOS 17+ video editing, motion graphics, Metal VFX, 3D compositing, color grading, audio DSP, and AI studio written entirely in **Swift 5.9**, **SwiftUI**, **AVFoundation**, **Metal / MSL**, **Core Image**, **Core Text**, **Vision**, **Accelerate (vDSP)**, **SceneKit**, **Speech**, and **VideoToolbox**.

## Modular Engine Architecture

```
MotionXElite/
├── App/               → MotionXEliteApp (@main + RTL/LTR layout), AppCoordinator (reactive state + undo/redo)
├── Models/            → 9 Codable/Sendable domain schemas (Project, Keyframes, 41 VFX, Masks, Color, Audio, Arabic Text, Tracking, Export)
├── Core/              → TimelineEngine, ProjectManager (.mxelite + autosave + rolling backups + crash recovery), UndoRedoManager, MediaImportManager (4K→720p proxy), PerformanceMonitor (thermal/memory)
├── Rendering/         → MetalContext (MTLDevice + pipeline cache + CVMetalTextureCache), VideoCompositorEngine, PreviewPlayerEngine (CADisplayLink), OpticalFlowProcessor (Vision)
│   └── Shaders/       → CommonTypes.h + 5 MSL GPU compute shader modules (Cinematic, Energy/Atmospheric, Digital/Advanced, Compositing/Masks, Color Grading)
├── MotionGraphics/    → KeyframeEvaluator (Newton-Raphson cubic Bézier + Spring + Motion Paths), ParentingTransformSolver, TextAndArabicEngine (CoreText shaping + RTL/BiDi + SRT)
├── VFX/               → VFXPipelineEngine (41 GPU effects + runtime custom MSL compiler), ParticleSimulationEngine, MaskingAndCompositingEngine (16 blend modes, Chroma/Luma key, Vision AI subject), TransitionsEngine (15 GPU transitions)
├── Tracking/          → MotionTrackingEngine (Vision Object, Face, Point, Planar Homography, Stabilization + JSON export)
├── Color/             → ColorGradingEngine (Wheels, Curves 1D LUT, Hue curves, HSL Qualifier, Apple Log IDT, Film Emulation, Adobe .cube 3D LUT parser/generator/exporter)
├── Audio/             → AudioStudioEngine (AVAudioEngine 10-band EQ, Reverb, Echo, Voice-over recorder, Accelerate vDSP RMS waveforms & FFT onset Beat Detection, Compressor/Limiter, Auto Ducking)
├── Studio3D/          → Studio3DEngine (SceneKit on Metal: 3D extruded Arabic/English text, PBR materials, 3D camera, directional shadow lighting, 3D particles, offscreen alpha compositing)
├── AI/                → AIStudioEngine (Speech framework ar-SA & en-US auto captions, Vision person segmentation, FeaturePrint scene cut detection, Saliency smart reframing, Auto Enhance, AI suggestions)
├── Export/            → ExportEngine (AVAssetWriter + VideoToolbox H.264/HEVC/ProRes, 1080p/2K/4K/Custom, 24–60 FPS, 10-bit HDR HLG, multi-track audio mixdown, real frame progress & ETA, cancellation, iOS background task)
├── Localization/      → LocalizationManager (instant runtime العربية / English switching) + 289-key en.lproj & ar.lproj Localizable.strings
└── UI/                → Dark obsidian/graphite + champagne gold theme, PreviewCanvas, LTR-preserved MultiTrackTimeline, GraphEditor, WaveformView, and all 10 Workspaces (Simple & Pro modes)
```

## Apple Silicon Optimization Strategy
- **Zero-copy Metal GPU pipeline** (`CVMetalTextureCache` + private-storage intermediate `MTLTexture`s + cached `MTLComputePipelineState`s).
- **Automatic 720p H.264 proxy generation** on import for 4K media, while `ExportEngine` always resolves full-resolution originals during final VideoToolbox hardware rendering.
- **Adaptive thermal & memory scaling** (`PerformanceMonitor`) monitors `ProcessInfo.thermalState` and `didReceiveMemoryWarningNotification`, scaling preview resolution (`1.0x → 0.5x → 0.25x`) and computing device-specific layer budgets (`6–16` simultaneous active layers).
- **Strict Arabic Typography Integrity**: Uses Apple CoreText (`CTFramesetter`) with `ligature: 2`, `NSWritingDirection.rightToLeft` for Arabic / mixed BiDi sentences, zero letter-spacing kerning on Arabic runs so cursive glyphs never disconnect, Eastern/Western numeral formatting, and direct CoreGraphics burn-in during both preview and hardware export.
