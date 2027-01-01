import Foundation
import AVFoundation
import Vision
import CoreGraphics

/// Asynchronous Scene Detection Engine for KOZA PRO STUDIO.
/// Runs off the main thread to analyze video frames for:
///  1. Visual scene transitions / boundaries (`VNGenerateImageFeaturePrintRequest`)
///  2. Black / near-black frames (fast luminance mean & variance check)
///  3. Duplicate / frozen / nearly identical frames (low FeaturePrint distance)
/// Generates editable `TimelineMarker`s and supports 1-tap automatic scene splitting.
@MainActor
public final class SceneDetectionEngine: ObservableObject {
    @Published public private(set) var isAnalyzing: Bool = false
    @Published public private(set) var progress: Double = 0.0
    @Published public private(set) var lastReport: SceneAnalysisReport?

    public init() {}

    public func analyzeVideo(
        at url: URL,
        sampleFPS: Double = 2.0,
        cutThreshold: Double = 13.5,
        blackLumaThreshold: Double = 0.05,
        duplicateThreshold: Double = 1.25
    ) async throws -> SceneAnalysisReport {
        isAnalyzing = true
        progress = 0.0
        defer { isAnalyzing = false }

        let avAsset = AVURLAsset(url: url)
        let duration = try await avAsset.load(.duration).seconds
        let safeDuration = max(0.2, duration.isFinite ? duration : 0.2)
        let stepInterval = 1.0 / max(0.5, min(6.0, sampleFPS))
        let totalSteps = max(2, Int(safeDuration / stepInterval))

        let report = await Task.detached(priority: .userInitiated) { [weak self] () -> SceneAnalysisReport in
            let generator = AVAssetImageGenerator(asset: avAsset)
            generator.appliesPreferredTrackTransform = true
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
            generator.maximumSize = CGSize(width: 256, height: 144)

            var frameMetrics: [(time: Double, featureDistance: Double?, meanLuma: Double, lumaStdDev: Double)] = []
            var previousPrint: VNFeaturePrintObservation?

            for step in 0..<totalSteps {
                let t = Double(step) * stepInterval
                let cmTime = CMTime(seconds: t, preferredTimescale: 600)
                if let cgImage = try? generator.copyCGImage(at: cmTime, actualTime: nil) {
                    let (meanLuma, stdDev) = Self.computeLuminanceStats(cgImage: cgImage)
                    var dist: Double? = nil

                    let req = VNGenerateImageFeaturePrintRequest()
                    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                    try? handler.perform([req])
                    if let current = req.results?.first as? VNFeaturePrintObservation {
                        if let prev = previousPrint {
                            var d: Float = 0
                            try? current.computeDistance(&d, to: prev)
                            dist = Double(d)
                        }
                        previousPrint = current
                    }
                    frameMetrics.append((time: t, featureDistance: dist, meanLuma: meanLuma, lumaStdDev: stdDev))
                }

                let pct = Double(step + 1) / Double(totalSteps)
                await MainActor.run {
                    self?.progress = pct
                }
            }

            return Self.classifyBoundaries(
                metrics: frameMetrics,
                cutThreshold: cutThreshold,
                blackLumaThreshold: blackLumaThreshold,
                duplicateThreshold: duplicateThreshold
            )
        }.value

        lastReport = report
        progress = 1.0
        return report
    }

    // MARK: - Pure Analysis Helpers (Unit-Testable)

    public nonisolated static func computeLuminanceStats(cgImage: CGImage) -> (mean: Double, stdDev: Double) {
        let w = 32
        let h = 18
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (0.5, 0.2)
        }
        ctx.interpolationQuality = .low
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
        return computeLuminanceStats(rgbaPixels: pixels)
    }

    public nonisolated static func computeLuminanceStats(rgbaPixels: [UInt8]) -> (mean: Double, stdDev: Double) {
        let count = rgbaPixels.count / 4
        guard count > 0 else { return (0, 0) }
        var lumas: [Double] = []
        lumas.reserveCapacity(count)
        var sum = 0.0
        for i in 0..<count {
            let r = Double(rgbaPixels[i * 4 + 0]) / 255.0
            let g = Double(rgbaPixels[i * 4 + 1]) / 255.0
            let b = Double(rgbaPixels[i * 4 + 2]) / 255.0
            let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
            lumas.append(y)
            sum += y
        }
        let mean = sum / Double(count)
        var sqSum = 0.0
        for y in lumas {
            let diff = y - mean
            sqSum += diff * diff
        }
        let stdDev = sqrt(sqSum / Double(count))
        return (mean, stdDev)
    }

    public nonisolated static func classifyBoundaries(
        metrics: [(time: Double, featureDistance: Double?, meanLuma: Double, lumaStdDev: Double)],
        cutThreshold: Double = 13.5,
        blackLumaThreshold: Double = 0.05,
        duplicateThreshold: Double = 1.25
    ) -> SceneAnalysisReport {
        var cuts: [Double] = []
        var blacks: [Double] = []
        var duplicates: [Double] = []
        var boundaries: [SceneBoundary] = []

        var lastCutTime = -10.0
        for item in metrics {
            if item.meanLuma <= blackLumaThreshold && item.lumaStdDev <= 0.035 {
                blacks.append(item.time)
                boundaries.append(SceneBoundary(time: item.time, kind: .blackFrame, score: 1.0 - item.meanLuma))
                continue
            }
            if let dist = item.featureDistance {
                if dist >= cutThreshold && (item.time - lastCutTime) >= 0.45 {
                    cuts.append(item.time)
                    boundaries.append(SceneBoundary(time: item.time, kind: .transitionCut, score: dist))
                    lastCutTime = item.time
                } else if dist <= duplicateThreshold {
                    duplicates.append(item.time)
                    boundaries.append(SceneBoundary(time: item.time, kind: .duplicateFrame, score: 1.0 - min(1.0, dist / max(0.1, duplicateThreshold))))
                }
            }
        }

        return SceneAnalysisReport(
            sceneCuts: cuts,
            blackFrames: blacks,
            duplicateFrames: duplicates,
            boundaries: boundaries
        )
    }

    public nonisolated static func generateTimelineMarkers(from report: SceneAnalysisReport, offsetSeconds: Double = 0) -> [TimelineMarker] {
        var markers: [TimelineMarker] = []
        for (i, t) in report.sceneCuts.enumerated() {
            markers.append(TimelineMarker(time: t + offsetSeconds, kind: .sceneCut, label: "Scene \(i + 1)", strength: 1.0))
        }
        for (i, t) in report.blackFrames.enumerated() {
            markers.append(TimelineMarker(time: t + offsetSeconds, kind: .blackFrame, label: "Black \(i + 1)", strength: 0.8))
        }
        for (i, t) in report.duplicateFrames.enumerated() {
            markers.append(TimelineMarker(time: t + offsetSeconds, kind: .duplicateFrame, label: "Dup \(i + 1)", strength: 0.5))
        }
        return markers.sorted { $0.time < $1.time }
    }

    @discardableResult
    public nonisolated static func splitClipAtSceneCuts(
        clipID: UUID,
        sceneCutTimes: [Double],
        in timeline: inout Timeline
    ) -> Int {
        guard let clip = TimelineEngine.clip(byID: clipID, in: timeline) else { return 0 }
        let validCuts = sceneCutTimes
            .map { clip.timelineStart + ($0 - clip.sourceStart) / max(0.05, clip.speed) }
            .filter { $0 > clip.timelineStart + 0.15 && $0 < clip.timelineEnd - 0.15 }
            .sorted()

        var activeID = clipID
        var splitCount = 0
        for cut in validCuts {
            if let (_, rightClip) = TimelineEngine.splitClip(clipID: activeID, at: cut, in: &timeline) {
                activeID = rightClip.id
                splitCount += 1
            }
        }
        return splitCount
    }
}
