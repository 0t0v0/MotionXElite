import Foundation

public enum TrackingMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case object
    case point
    case face
    case planar

    public var id: String { rawValue }
    public var localizationKey: String { "tracking.mode.\(rawValue)" }
}

public struct TrackingSample: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    /// Normalized [0...1] coordinates in video space
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var rotationRadians: Double
    public var confidence: Double
    /// Optional 4-corner planar quad (TL, TR, BR, BL)
    public var planarCorners: [Double]?

    public init(
        id: UUID = UUID(),
        time: Double,
        x: Double,
        y: Double,
        width: Double,
        height: Double,
        rotationRadians: Double = 0,
        confidence: Double = 1.0,
        planarCorners: [Double]? = nil
    ) {
        self.id = id
        self.time = time
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.rotationRadians = rotationRadians
        self.confidence = confidence
        self.planarCorners = planarCorners
    }
}

public struct TrackedTarget: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var sourceClipID: UUID
    public var mode: TrackingMode
    public var samples: [TrackingSample]

    public init(
        id: UUID = UUID(),
        name: String,
        sourceClipID: UUID,
        mode: TrackingMode,
        samples: [TrackingSample] = []
    ) {
        self.id = id
        self.name = name
        self.sourceClipID = sourceClipID
        self.mode = mode
        self.samples = samples
    }

    public func interpolatedSample(at time: Double) -> TrackingSample? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted { $0.time < $1.time }
        if time <= sorted.first!.time { return sorted.first }
        if time >= sorted.last!.time { return sorted.last }
        for idx in 0..<(sorted.count - 1) {
            let a = sorted[idx]
            let b = sorted[idx + 1]
            if time >= a.time && time <= b.time {
                let dt = max(0.0001, b.time - a.time)
                let t = (time - a.time) / dt
                return TrackingSample(
                    time: time,
                    x: a.x + (b.x - a.x) * t,
                    y: a.y + (b.y - a.y) * t,
                    width: a.width + (b.width - a.width) * t,
                    height: a.height + (b.height - a.height) * t,
                    rotationRadians: a.rotationRadians + (b.rotationRadians - a.rotationRadians) * t,
                    confidence: min(a.confidence, b.confidence)
                )
            }
        }
        return sorted.last
    }
}

public struct StabilizationConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var smoothness: Double
    public var autoCropScale: Double
    public var computedOffsets: [TrackingSample]

    public init(
        isEnabled: Bool = false,
        smoothness: Double = 0.65,
        autoCropScale: Double = 1.08,
        computedOffsets: [TrackingSample] = []
    ) {
        self.isEnabled = isEnabled
        self.smoothness = smoothness
        self.autoCropScale = autoCropScale
        self.computedOffsets = computedOffsets
    }
}
