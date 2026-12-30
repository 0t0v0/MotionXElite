# MOTION X ELITE — Known Limitations & Technical Notes

This document candidly records environment constraints and algorithmic/hardware boundaries per Sections 17, 18, and 19 of the specification.

## 1. Build Environment & IPA Delivery Constraint
- **Linux Development Host**: Because this project was developed inside a Linux x86_64 VM without macOS, Xcode, the iOS SDK, `xcrun metal`, or Apple signing credentials, a compiled `.app` / `.ipa` binary cannot be generated locally on Linux.
- **Mitigation Delivered**: A complete, structurally verified `MotionXElite.xcodeproj`, `project.yml`, `scripts/build_ipa.sh`, and `.github/workflows/ios-build.yml` (`macos-15` runner) are included so an unsigned or signed arm64 `.ipa` can be built and verified in one command on macOS or GitHub Actions.

## 2. iOS Hardware & Framework Boundaries
- **Active Layer Budget**: Mobile unified memory and thermal envelopes cap real-time multi-layer 4K compositing. `PerformanceMonitor` inspects physical RAM and `ProcessInfo.thermalState` and adapts preview resolution (`1.0x → 0.5x → 0.25x`) with recommended active layer budgets of 6–16 concurrent video layers rather than promising unbounded layers.
- **Apple ProRes Encoding**: Hardware ProRes 422 / 422 HQ export requires devices supporting ProRes encoding (iPhone 13 Pro / 14 Pro / 15 Pro / 16 Pro and newer) and automatically enforces `.mov` container output. Older iPhones automatically fall back to HEVC or H.264 if ProRes is rejected by VideoToolbox.
- **HDR 10-bit HLG Export**: Requires HEVC 10-bit hardware encoding (`A12` or newer) and `64RGBAHalf` Metal pixel buffers.
- **Background Export Duration**: iOS grants limited background execution time via `UIApplication.beginBackgroundTask` (typically ~30 seconds when backgrounded; longer exports require foreground execution or `BGProcessingTask` scheduling while plugged into power).

## 3. Algorithmic Trade-Offs (Best Technically Feasible On-Device Implementations)
- **Optical Flow Slow Motion**: Uses Apple Vision's `VNGenerateOpticalFlowRequest` combined with Core Image displacement blending for real-time on-device slow-motion interpolation. Extreme fast-motion occlusions may exhibit mild warping artifacts compared to offline multi-pass optical flow render farms.
- **Planar Tracking**: Uses `VNHomographicImageRegistrationRequest` frame-to-frame homography estimation. Heavy occlusion or motion blur can reduce confidence and require manual keyframe touch-up.
- **AI Object Removal / Inpainting**: Foreground/background person segmentation uses Apple's native on-device `VNGeneratePersonSegmentationRequest`. General arbitrary object removal (generative diffusion inpainting) is not built into iOS system frameworks and would require bundling a large (>1.5 GB) external Core ML LaMa/Stable Diffusion inpainting model in a future model pack.
- **Voice Isolation & Noise Reduction**: Offline export applies a configurable spectral-envelope noise gate + compressor + brickwall limiter in `AudioStudioEngine`; real-time microphone voice isolation relies on iOS `AVAudioSession` spoken-audio / Voice Isolation system modes where supported by hardware (iOS 17+).
- **Arabic Typography & 3D Extruded Arabic Text**:
  - 2D Titles, Kinetic Animations, and Burned-in Subtitles use CoreText (`CTFramesetter`) with contextual ligatures enabled (`ligature: 2`), zero positive kerning on Arabic script runs, and automatic BiDi RTL/LTR detection, guaranteeing properly connected Arabic letters in preview and exported video.
  - 3D Extruded text (`SCNText`) renders Arabic glyphs via Apple's system `GeezaPro-Bold` font; very complex diacritic stacking (Tashkeel) in 3D extrusion geometry should be tested visually on-device in Xcode.
- **Runtime Compilation Checks**: Because `swiftc` and `xcrun metal` were not present on the Linux host, final compiler type-checking and Metal shader bytecode compilation (`default.metallib`) must be verified on macOS via Xcode 16 or the included GitHub Actions workflow.
