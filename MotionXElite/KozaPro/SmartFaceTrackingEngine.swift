import Foundation
import AVFoundation
import Vision
import CoreGraphics

/// Smart Face Tracking & Auto-Centering Engine for KOZA PRO STUDIO.
/// Uses Apple's Vision framework (`VNDetectFaceRectanglesRequest` + `VNTrackObjectRequest` hybrid lock-on)
/// off the main thread to track the primary face across frames and synthesize smoothed, editable
/// Position X/Y and Smart-Crop Scale keyframes with live manual offset adjustment.
@MainActor
public final class SmartFaceTrackingEngine: ObservableObject {
    @Published public private(set) var isTracking: Bool = false
    @Published public private(set) var progress: Double = 0.0
    @Published public private(set) var lastResult: SmartFaceTrackResult?

    public init() {}

    public func trackFaceAndGenerateKeyframes(
        in assetURL: URL,
        clipID: UUID,
        canvasSize: CGSize,
        settings: SmartFaceTrackingSettings = SmartFaceTrackingSettings(),
        sampleFPS: Double = 10.0
    ) async throws -> SmartFaceTrackResult {
        isTracking = true
        progress = 0.0
        defer { isTracking = false }

        let avAsset = AVURLAsset(url: assetURL)
        let duration = try await avAsset.load(.duration).seconds
        let safeDuration = max(0.2, duration.isFinite ? duration : 0.2)
        let fps = max(2.0, min(20.0, sampleFPS))
        let totalSteps = max(2, Int(safeDuration * fps))

        let samples: [TrackingSample] = await Task.detached(priority: .userInitiated) { [weak self] in
            let generator = AVAssetImageGenerator(asset: avAsset)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.03, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.03, preferredTimescale: 600)
            generator.maximumSize = CGSize(width: 480, height: 270)

            let sequenceHandler = VNSequenceRequestHandler()
            var trackedObs: VNDetectedObjectObservation?
            var collected: [TrackingSample] = []

            for step in 0..<totalSteps {
                let t = Double(step) / fps
                let cmTime = CMTime(seconds: t, preferredTimescale: 600)
                guard let cgImage = try? generator.copyCGImage(at: cmTime, actualTime: nil) else { continue }

                var box: CGRect?
                var roll: Double = 0
                var conf: Double = 0

                // Re-acquire primary largest face every 5 frames or when lock is lost
                if step % 5 == 0 || trackedObs == nil {
                    let faceReq = VNDetectFaceRectanglesRequest()
                    let imgHandler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    try? imgHandler.perform([faceReq])
                    if let primaryFace = faceReq.results?.max(by: { ($0.boundingBox.width * $0.boundingBox.height) < ($1.boundingBox.width * $1.boundingBox.height) }) {
                        box = primaryFace.boundingBox
                        roll = primaryFace.roll?.doubleValue ?? 0
                        conf = Double(primaryFace.confidence)
                        trackedObs = VNDetectedObjectObservation(boundingBox: primaryFace.boundingBox)
                    }
                }

                // Fallback to continuous Vision object tracker between face detections (handles profile turns)
                if box == nil, let currentObs = trackedObs {
                    let trackReq = VNTrackObjectRequest(detectedObjectObservation: currentObs)
                    trackReq.trackingLevel = .accurate
                    try? sequenceHandler.perform([trackReq], on: cgImage)
                    if let updated = trackReq.results?.first as? VNDetectedObjectObservation, updated.confidence > 0.35 {
                        trackedObs = updated
                        box = updated.boundingBox
                        conf = Double(updated.confidence)
                    } else {
                        trackedObs = nil
                    }
                }

                if let b = box {
                    // Vision normalized Y is bottom-up; convert to top-down [0...1]
                    collected.append(TrackingSample(
                        time: t,
                        x: b.midX,
                        y: 1.0 - b.midY,
                        width: b.width,
                        height: b.height,
                        rotationRadians: roll,
                        confidence: conf
                    ))
                }

                let pct = Double(step + 1) / Double(totalSteps)
                await MainActor.run {
                    self?.progress = pct
                }
            }
            return collected
        }.value

        let target = TrackedTarget(
            name: "Koza Smart Face Track",
            sourceClipID: clipID,
            mode: .face,
            samples: samples
        )
        let result = Self.buildKeyframes(from: target, canvasSize: canvasSize, settings: settings)
        lastResult = result
        progress = 1.0
        return result
    }

    /// Synthesizes smoothed, editable Position X/Y and Smart-Crop Scale keyframes from tracked face samples.
    /// Pure function so manual offset/zoom adjustments update instantaneously and are unit-testable.
    public nonisolated static func buildKeyframes(
        from target: TrackedTarget,
        canvasSize: CGSize,
        settings: SmartFaceTrackingSettings
    ) -> SmartFaceTrackResult {
        let sorted = target.samples.sorted { $0.time < $1.time }
        guard !sorted.isEmpty else {
            return SmartFaceTrackResult(
                trackedTarget: target,
                keyframesX: [],
                keyframesY: [],
                keyframesScaleX: [],
                keyframesScaleY: [],
                averageFaceBottomNormalized: 0.65
            )
        }

        // Exponential moving average smoothing for cinematic gimbal-like camera follow
        let alpha = max(0.08, min(1.0, 1.0 - settings.smoothing * 0.85))
        var smoothX = sorted[0].x
        var smoothY = sorted[0].y
        var smoothFaceSize = max(sorted[0].width, sorted[0].height)

        var keysX: [Keyframe] = []
        var keysY: [Keyframe] = []
        var keysScaleX: [Keyframe] = []
        var keysScaleY: [Keyframe] = []
        var bottomAccum = 0.0

        for sample in sorted {
            smoothX = smoothX + alpha * (sample.x - smoothX)
            smoothY = smoothY + alpha * (sample.y - smoothY)
            let faceSpan = max(sample.width, sample.height)
            smoothFaceSize = smoothFaceSize + alpha * (faceSpan - smoothFaceSize)
            bottomAccum += min(0.95, sample.y + sample.height * 0.5)

            // Smart crop zoom adapts gently to keep face nicely framed without exposing black edges
            let dynamicZoom: Double
            if settings.lockScale {
                dynamicZoom = max(1.0, settings.zoomFactor)
            } else {
                let desiredFaceFill = 0.28
                let adaptive = desiredFaceFill / max(0.12, min(0.48, smoothFaceSize))
                dynamicZoom = max(1.05, min(2.4, settings.zoomFactor * (0.65 + 0.35 * min(1.5, adaptive))))
            }

            // Clamp pan offset within safe zoom margin so video edges never detach from frame
            let maxPanX = Double(canvasSize.width) * max(0.0, (dynamicZoom - 1.0) * 0.48)
            let maxPanY = Double(canvasSize.height) * max(0.0, (dynamicZoom - 1.0) * 0.48)

            let rawPanX = (0.5 - smoothX) * Double(canvasSize.width) * dynamicZoom + settings.manualOffsetX
            let targetCenterY = 0.5 - settings.headroomOffsetNormalized
            let rawPanY = (smoothY - targetCenterY) * Double(canvasSize.height) * dynamicZoom + settings.manualOffsetY

            let clampedX = max(-maxPanX, min(maxPanX, rawPanX))
            let clampedY = max(-maxPanY, min(maxPanY, rawPanY))

            keysX.append(Keyframe(time: sample.time, value: clampedX, easing: .easeInOut))
            keysY.append(Keyframe(time: sample.time, value: clampedY, easing: .easeInOut))
            keysScaleX.append(Keyframe(time: sample.time, value: dynamicZoom, easing: .easeInOut))
            keysScaleY.append(Keyframe(time: sample.time, value: dynamicZoom, easing: .easeInOut))
        }

        let avgBottom = bottomAccum / Double(sorted.count)
        return SmartFaceTrackResult(
            trackedTarget: target,
            keyframesX: keysX,
            keyframesY: keysY,
            keyframesScaleX: keysScaleX,
            keyframesScaleY: keysScaleY,
            averageFaceBottomNormalized: avgBottom
        )
    }

    /// Applies the generated keyframes non-destructively onto a clip so every point remains manually editable.
    public nonisolated static func applyToClip(
        _ result: SmartFaceTrackResult,
        clipID: UUID,
        in timeline: inout Timeline
    ) {
        TimelineEngine.mutateClip(clipID: clipID, in: &timeline) { clip in
            clip.keyframes[.positionX] = result.keyframesX
            clip.keyframes[.positionY] = result.keyframesY
            clip.keyframes[.scaleX] = result.keyframesScaleX
            clip.keyframes[.scaleY] = result.keyframesScaleY
        }
    }
}
