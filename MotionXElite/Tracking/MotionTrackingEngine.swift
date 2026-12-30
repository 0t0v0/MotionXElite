import Foundation
import AVFoundation
import Vision
import CoreGraphics

/// Vision-powered motion tracking engine supporting Object Tracking (`VNTrackObjectRequest`),
/// Face Tracking (`VNDetectFaceRectanglesRequest`), Point/Planar Homography (`VNTranslationalImageRegistrationRequest` / `VNHomographicImageRegistrationRequest`),
/// Camera Motion Stabilization, and JSON tracking data export.
@MainActor
public final class MotionTrackingEngine: ObservableObject {
    @Published public private(set) var isTracking: Bool = false
    @Published public private(set) var progress: Double = 0.0

    public init() {}

    public func trackTarget(
        in assetURL: URL,
        clipID: UUID,
        mode: TrackingMode,
        initialRegion: CGRect,
        sampleFPS: Double = 15.0
    ) async throws -> TrackedTarget {
        isTracking = true
        progress = 0.0
        defer { isTracking = false }

        let avAsset = AVURLAsset(url: assetURL)
        let duration = try await avAsset.load(.duration).seconds
        let generator = AVAssetImageGenerator(asset: avAsset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: 640, height: 360)

        let totalSteps = max(1, Int(duration * sampleFPS))
        var samples: [TrackingSample] = []

        let sequenceHandler = VNSequenceRequestHandler()
        var currentObservation = VNDetectedObjectObservation(boundingBox: initialRegion)
        var previousFrame: CGImage?
        var cumulativeX = initialRegion.midX
        var cumulativeY = initialRegion.midY

        for step in 0..<totalSteps {
            let t = Double(step) / sampleFPS
            let cmTime = CMTime(seconds: t, preferredTimescale: 600)
            guard let cgImage = try? generator.copyCGImage(at: cmTime, actualTime: nil) else { continue }

            switch mode {
            case .object:
                let request = VNTrackObjectRequest(detectedObjectObservation: currentObservation)
                request.trackingLevel = .accurate
                try? sequenceHandler.perform([request], on: cgImage)
                if let updated = request.results?.first as? VNDetectedObjectObservation {
                    currentObservation = updated
                    let box = updated.boundingBox
                    samples.append(TrackingSample(
                        time: t,
                        x: box.midX,
                        y: 1.0 - box.midY,
                        width: box.width,
                        height: box.height,
                        confidence: Double(updated.confidence)
                    ))
                }

            case .face:
                let faceReq = VNDetectFaceRectanglesRequest()
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                try? handler.perform([faceReq])
                if let face = faceReq.results?.first {
                    let box = face.boundingBox
                    let roll = face.roll?.doubleValue ?? 0.0
                    samples.append(TrackingSample(
                        time: t,
                        x: box.midX,
                        y: 1.0 - box.midY,
                        width: box.width,
                        height: box.height,
                        rotationRadians: roll,
                        confidence: Double(face.confidence)
                    ))
                }

            case .point:
                if let prev = previousFrame {
                    let reg = VNTranslationalImageRegistrationRequest(targetedCGImage: prev, options: [:])
                    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    try? handler.perform([reg])
                    if let obs = reg.results?.first as? VNImageTranslationAlignmentObservation {
                        let dx = obs.alignmentTransform.tx / CGFloat(cgImage.width)
                        let dy = obs.alignmentTransform.ty / CGFloat(cgImage.height)
                        cumulativeX = max(0, min(1, cumulativeX - dx))
                        cumulativeY = max(0, min(1, cumulativeY + dy))
                    }
                }
                samples.append(TrackingSample(
                    time: t,
                    x: cumulativeX,
                    y: cumulativeY,
                    width: initialRegion.width,
                    height: initialRegion.height,
                    confidence: 0.9
                ))

            case .planar:
                var quad: [Double]? = nil
                if let prev = previousFrame {
                    let homoReq = VNHomographicImageRegistrationRequest(targetedCGImage: prev, options: [:])
                    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    try? handler.perform([homoReq])
                    if let obs = homoReq.results?.first as? VNImageHomographicAlignmentObservation {
                        let m = obs.warpTransform
                        quad = [
                            Double(m.columns.0.x), Double(m.columns.0.y),
                            Double(m.columns.1.x), Double(m.columns.1.y),
                            Double(m.columns.2.x), Double(m.columns.2.y)
                        ]
                        cumulativeX = max(0, min(1, cumulativeX + Double(m.columns.2.x) * 0.001))
                        cumulativeY = max(0, min(1, cumulativeY + Double(m.columns.2.y) * 0.001))
                    }
                }
                samples.append(TrackingSample(
                    time: t,
                    x: cumulativeX,
                    y: cumulativeY,
                    width: initialRegion.width,
                    height: initialRegion.height,
                    confidence: 0.85,
                    planarCorners: quad
                ))
            }

            previousFrame = cgImage
            progress = Double(step + 1) / Double(totalSteps)
        }

        return TrackedTarget(
            name: "\(mode.rawValue.capitalized) Track",
            sourceClipID: clipID,
            mode: mode,
            samples: samples
        )
    }

    /// Analyzes frame-to-frame camera translation via Vision image registration and computes
    /// high-pass jitter compensation offsets for smooth video stabilization.
    public func analyzeStabilization(for assetURL: URL, smoothness: Double = 0.65) async throws -> StabilizationConfig {
        isTracking = true
        progress = 0.0
        defer { isTracking = false }

        let avAsset = AVURLAsset(url: assetURL)
        let duration = try await avAsset.load(.duration).seconds
        let fps = 15.0
        let totalSteps = max(2, Int(duration * fps))
        let generator = AVAssetImageGenerator(asset: avAsset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 270)

        var rawX: [Double] = [0]
        var rawY: [Double] = [0]
        var times: [Double] = [0]
        var prevCG: CGImage?

        for step in 0..<totalSteps {
            let t = Double(step) / fps
            guard let cg = try? generator.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) else { continue }
            if let prev = prevCG {
                let req = VNTranslationalImageRegistrationRequest(targetedCGImage: prev, options: [:])
                let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                try? handler.perform([req])
                let tx = Double((req.results?.first as? VNImageTranslationAlignmentObservation)?.alignmentTransform.tx ?? 0)
                let ty = Double((req.results?.first as? VNImageTranslationAlignmentObservation)?.alignmentTransform.ty ?? 0)
                rawX.append((rawX.last ?? 0) + tx)
                rawY.append((rawY.last ?? 0) + ty)
                times.append(t)
            }
            prevCG = cg
            progress = Double(step + 1) / Double(totalSteps)
        }

        // Gaussian moving-average smoothing window to isolate unwanted camera shake
        let window = max(3, Int(smoothness * 12.0))
        var offsets: [TrackingSample] = []
        for i in 0..<rawX.count {
            let lo = max(0, i - window)
            let hi = min(rawX.count - 1, i + window)
            let count = Double(hi - lo + 1)
            let smoothX = rawX[lo...hi].reduce(0, +) / count
            let smoothY = rawY[lo...hi].reduce(0, +) / count
            offsets.append(TrackingSample(
                time: times[i],
                x: smoothX - rawX[i],
                y: smoothY - rawY[i],
                width: 0,
                height: 0,
                confidence: 1.0
            ))
        }

        return StabilizationConfig(
            isEnabled: true,
            smoothness: smoothness,
            autoCropScale: 1.06 + smoothness * 0.08,
            computedOffsets: offsets
        )
    }

    public func exportTrackingJSON(_ target: TrackedTarget) throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(target)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(target.name)_tracking.json")
        try data.write(to: url, options: [.atomic])
        return url
    }
}
