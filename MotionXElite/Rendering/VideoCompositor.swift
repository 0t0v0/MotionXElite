import Foundation
import AVFoundation
import CoreImage
import CoreGraphics
import Metal
import simd

/// Renders any StudioProject frame at a precise timestamp using Metal GPU shaders,
/// Core Image geometry transforms, Core Text Arabic/English typography, 3D overlays,
/// multi-track compositing, masks, chroma/luma keying, VFX, transitions, and color grading.
public final class VideoCompositorEngine: @unchecked Sendable {
    private let metal = MetalContext.shared
    private let vfxEngine = VFXPipelineEngine()
    private let colorEngine = ColorGradingEngine()
    private let maskingEngine = MaskingAndCompositingEngine()
    private let textEngine = TextAndArabicEngine()
    private let transitionsEngine = TransitionsEngine()
    private let studio3DEngine = Studio3DEngine()
    private let opticalFlow = OpticalFlowProcessor()

    private var imageGeneratorCache: [UUID: AVAssetImageGenerator] = [:]
    private let cacheLock = NSLock()

    public init() {}

    /// Renders a complete composited frame for `project` at `time` into a `CIImage` or `CVPixelBuffer`.
    public func renderFrame(
        project: StudioProject,
        at time: Double,
        outputSize: CGSize,
        mediaURLResolver: (MediaAsset, Bool) -> URL,
        includeSubtitles: Bool = true
    ) -> CIImage {
        let canvasRect = CGRect(origin: .zero, size: outputSize)
        var compositeImage = CIImage(color: .black).cropped(to: canvasRect)

        // Sort visible non-audio tracks from bottom zIndex to top zIndex
        let renderTracks = project.timeline.tracks
            .filter { !$0.isHidden && $0.type != .audio && $0.type != .voiceover }
            .sorted { $0.zIndex < $1.zIndex }

        for track in renderTracks {
            let activeClips = track.clips.filter { $0.contains(time: time) }
            for clip in activeClips {
                let localTime = time - clip.timelineStart

                // Adjustment Layer: grades & applies VFX/masks across all layers composited beneath it
                if track.type == .adjustment || clip.kind == .adjustment {
                    let evaluatedTransform = ParentingTransformSolver.resolveWorldTransform(
                        for: clip,
                        at: time,
                        in: project
                    )
                    var adjusted = compositeImage
                    if clip.colorGrade.isEnabled {
                        adjusted = colorEngine.applyColorGrade(clip.colorGrade, to: adjusted, at: time)
                    }
                    for effect in clip.effects where effect.isEnabled {
                        adjusted = vfxEngine.applyEffect(effect, to: adjusted, localTime: localTime, canvasSize: outputSize)
                    }
                    compositeImage = maskingEngine.composite(
                        foreground: adjusted,
                        over: compositeImage,
                        clip: clip,
                        opacity: evaluatedTransform.opacity,
                        localTime: localTime,
                        canvasRect: canvasRect
                    )
                    continue
                }

                guard var layerImage = sourceImage(
                    for: clip,
                    project: project,
                    localTime: localTime,
                    globalTime: time,
                    outputSize: outputSize,
                    mediaURLResolver: mediaURLResolver
                ) else {
                    continue
                }

                // 1. Evaluate Keyframed + Parented 2D/3D Transform + Stabilization + Tracked Attachment
                let evaluatedTransform = ParentingTransformSolver.resolveWorldTransform(
                    for: clip,
                    at: time,
                    in: project
                )
                layerImage = applyCropAndTransform(
                    image: layerImage,
                    transform: evaluatedTransform,
                    canvasSize: outputSize
                )

                // 2. Apply Color Grading (Metal GPU pipeline / Apple Log / 3D LUT / Wheels / Curves)
                if clip.colorGrade.isEnabled {
                    layerImage = colorEngine.applyColorGrade(clip.colorGrade, to: layerImage, at: time)
                }

                // 3. Apply Active VFX Stack (40+ GPU Metal Effects + Particles)
                for effect in clip.effects where effect.isEnabled {
                    layerImage = vfxEngine.applyEffect(effect, to: layerImage, localTime: localTime, canvasSize: outputSize)
                }

                // 4. Apply Entry / Exit Transitions
                if let tIn = clip.transitionIn, localTime <= tIn.duration {
                    let progress = max(0.0, min(1.0, localTime / max(0.01, tIn.duration)))
                    layerImage = transitionsEngine.applyTransition(
                        tIn,
                        from: compositeImage,
                        to: layerImage,
                        progress: progress,
                        canvasRect: canvasRect
                    )
                } else if let tOut = clip.transitionOut, (clip.timelineDuration - localTime) <= tOut.duration {
                    let remaining = clip.timelineDuration - localTime
                    let progress = 1.0 - max(0.0, min(1.0, remaining / max(0.01, tOut.duration)))
                    layerImage = transitionsEngine.applyTransition(
                        tOut,
                        from: layerImage,
                        to: compositeImage,
                        progress: progress,
                        canvasRect: canvasRect
                    )
                }

                // 5. Apply Masking, Chroma Key, Luma Key & Blend Mode Compositing
                compositeImage = maskingEngine.composite(
                    foreground: layerImage,
                    over: compositeImage,
                    clip: clip,
                    opacity: evaluatedTransform.opacity,
                    localTime: localTime,
                    canvasRect: canvasRect
                )
            }
        }

        // 6. Composite 3D Studio Layer if enabled
        if project.scene3DConfig.isEnabled {
            if let sceneImage = studio3DEngine.renderFrame(
                config: project.scene3DConfig,
                at: time,
                size: outputSize
            ) {
                compositeImage = sceneImage.composited(over: compositeImage)
            }
        }

        // 7. Burn-in Active Arabic/English Subtitles (with full RTL shaping)
        if includeSubtitles {
            let activeCues = project.subtitles.filter { time >= $0.startTime && time <= $0.endTime }
            for cue in activeCues {
                if let subImage = textEngine.renderSubtitle(
                    cue: cue,
                    style: project.subtitleStyle,
                    canvasSize: outputSize,
                    currentTime: time
                ) {
                    compositeImage = subImage.composited(over: compositeImage)
                }
            }
        }

        return compositeImage.cropped(to: canvasRect)
    }

    public func renderToPixelBuffer(
        project: StudioProject,
        at time: Double,
        outputSize: CGSize,
        targetBuffer: CVPixelBuffer,
        mediaURLResolver: (MediaAsset, Bool) -> URL,
        includeSubtitles: Bool = true
    ) {
        let rendered = renderFrame(
            project: project,
            at: time,
            outputSize: outputSize,
            mediaURLResolver: mediaURLResolver,
            includeSubtitles: includeSubtitles
        )
        let colorSpace = project.exportConfig.enableHDR
            ? (CGColorSpace(name: CGColorSpace.itur_2100_HLG) ?? CGColorSpaceCreateDeviceRGB())
            : CGColorSpaceCreateDeviceRGB()
        metal.ciContext.render(
            rendered,
            to: targetBuffer,
            bounds: CGRect(origin: .zero, size: outputSize),
            colorSpace: colorSpace
        )
    }

    private func sourceImage(
        for clip: TimelineClip,
        project: StudioProject,
        localTime: Double,
        globalTime: Double,
        outputSize: CGSize,
        mediaURLResolver: (MediaAsset, Bool) -> URL
    ) -> CIImage? {
        // Text / Typography Layer (with native CoreText Arabic shaping)
        if let textLayer = clip.textLayer {
            return textEngine.renderTextLayer(
                textLayer,
                canvasSize: outputSize,
                localTime: localTime
            )
        }

        // Nested Pre-Composition
        if clip.kind == .preComposition,
           let preCompID = clip.preCompID,
           let preComp = project.preCompositions.first(where: { $0.id == preCompID }) {
            var nestedProject = project
            nestedProject.timeline = preComp.timeline
            let nestedTime = TimelineEngine.mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: localTime)
            return renderFrame(
                project: nestedProject,
                at: nestedTime,
                outputSize: outputSize,
                mediaURLResolver: mediaURLResolver,
                includeSubtitles: false
            )
        }

        guard let assetID = clip.assetID,
              let asset = project.mediaLibrary.first(where: { $0.id == assetID }) else {
            return nil
        }

        let url = mediaURLResolver(asset, project.timeline.useProxyMedia)
        if asset.kind == .image || asset.kind == .graphic {
            return CIImage(contentsOf: url, options: [.applyOrientationProperty: true])
        }

        let sourceOffset = TimelineEngine.mapTimelineOffsetToSourceOffset(clip: clip, localTimelineOffset: localTime)
        let sampleTime = clip.sourceStart + sourceOffset

        let generator = imageGenerator(for: asset.id, url: url, maxSize: outputSize)
        let cmTime = CMTime(seconds: sampleTime, preferredTimescale: 600)

        if clip.useOpticalFlow && clip.speed < 0.85 {
            let frameStep = 1.0 / max(1.0, asset.nominalFrameRate)
            let prevTime = CMTime(seconds: max(0, sampleTime - frameStep * 0.5), preferredTimescale: 600)
            let nextTime = CMTime(seconds: sampleTime + frameStep * 0.5, preferredTimescale: 600)
            if let cgA = try? generator.copyCGImage(at: prevTime, actualTime: nil),
               let cgB = try? generator.copyCGImage(at: nextTime, actualTime: nil) {
                let frac = Float(sampleTime.truncatingRemainder(dividingBy: frameStep) / frameStep)
                if let blended = opticalFlow.interpolateFrame(from: CIImage(cgImage: cgA), to: CIImage(cgImage: cgB), fraction: max(0, min(1, frac))) {
                    return blended
                }
            }
        }

        if let cgImage = try? generator.copyCGImage(at: cmTime, actualTime: nil) {
            return CIImage(cgImage: cgImage)
        }
        return nil
    }

    private func imageGenerator(for assetID: UUID, url: URL, maxSize: CGSize) -> AVAssetImageGenerator {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let existing = imageGeneratorCache[assetID] {
            return existing
        }
        let avAsset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: avAsset)
        gen.appliesPreferredTrackTransform = true
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.015, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.015, preferredTimescale: 600)
        gen.maximumSize = maxSize
        imageGeneratorCache[assetID] = gen
        return gen
    }

    private func applyCropAndTransform(image: CIImage, transform: ClipTransform, canvasSize: CGSize) -> CIImage {
        var working = image
        let extent = working.extent
        guard extent.width > 0, extent.height > 0 else { return working }

        // Crop
        if transform.crop != .zero {
            let cropRect = CGRect(
                x: extent.minX + extent.width * transform.crop.left,
                y: extent.minY + extent.height * transform.crop.bottom,
                width: max(2, extent.width * (1.0 - transform.crop.left - transform.crop.right)),
                height: max(2, extent.height * (1.0 - transform.crop.top - transform.crop.bottom))
            )
            working = working.cropped(to: cropRect)
        }

        // Aspect-fit base scaling onto canvas
        let fitScale = min(canvasSize.width / working.extent.width, canvasSize.height / working.extent.height)
        let anchorX = working.extent.minX + working.extent.width * transform.anchorX
        let anchorY = working.extent.minY + working.extent.height * transform.anchorY

        var affine = CGAffineTransform.identity
        affine = affine.translatedBy(
            x: canvasSize.width * 0.5 + transform.positionX,
            y: canvasSize.height * 0.5 + transform.positionY
        )
        affine = affine.rotated(by: transform.rotationZ * .pi / 180.0)
        affine = affine.scaledBy(
            x: fitScale * transform.scaleX,
            y: fitScale * transform.scaleY
        )
        affine = affine.translatedBy(x: -anchorX, y: -anchorY)

        working = working.transformed(by: affine)

        // Optional 2.5D perspective tilt when rotationX or rotationY is non-zero
        if abs(transform.rotationX) > 0.1 || abs(transform.rotationY) > 0.1 {
            let perspective = CIFilter(name: "CIPerspectiveTransform")
            let w = canvasSize.width
            let h = canvasSize.height
            let tiltX = CGFloat(transform.rotationY) * 2.5
            let tiltY = CGFloat(transform.rotationX) * 2.5
            perspective?.setValue(working, forKey: kCIInputImageKey)
            perspective?.setValue(CIVector(x: max(0, tiltY), y: h - max(0, tiltX)), forKey: "inputTopLeft")
            perspective?.setValue(CIVector(x: w - max(0, tiltY), y: h + min(0, tiltX)), forKey: "inputTopRight")
            perspective?.setValue(CIVector(x: w + min(0, tiltY), y: max(0, -tiltX)), forKey: "inputBottomRight")
            perspective?.setValue(CIVector(x: max(0, -tiltY), y: max(0, tiltX)), forKey: "inputBottomLeft")
            if let out = perspective?.outputImage {
                working = out
            }
        }

        return working
    }
}
