import Foundation

// MARK: - Unified Timeline Markers (Beats, Scenes, Black/Duplicate Frames, Manual)

public enum TimelineMarkerKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case beat
    case strongBeat
    case downbeat
    case sceneCut
    case blackFrame
    case duplicateFrame
    case manual

    public var id: String { rawValue }
    public var localizationKey: String { "koza.marker.\(rawValue)" }
}

public struct TimelineMarker: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    public var kind: TimelineMarkerKind
    public var label: String
    public var strength: Double

    public init(
        id: UUID = UUID(),
        time: Double,
        kind: TimelineMarkerKind,
        label: String = "",
        strength: Double = 1.0
    ) {
        self.id = id
        self.time = max(0, time)
        self.kind = kind
        self.label = label
        self.strength = max(0, min(1, strength))
    }
}

// MARK: - Smart Beat Sync Models

public struct BeatAnalysisResult: Codable, Equatable, Sendable {
    public var bpm: Double
    public var beats: [BeatMarker]
    public var strongBeatIndices: [Int]
    public var downbeatIndices: [Int]
    public var waveform: [Float]
    public var sensitivity: Double

    public init(
        bpm: Double = 0,
        beats: [BeatMarker] = [],
        strongBeatIndices: [Int] = [],
        downbeatIndices: [Int] = [],
        waveform: [Float] = [],
        sensitivity: Double = 1.45
    ) {
        self.bpm = bpm
        self.beats = beats
        self.strongBeatIndices = strongBeatIndices
        self.downbeatIndices = downbeatIndices
        self.waveform = waveform
        self.sensitivity = sensitivity
    }
}

public enum BeatSyncGranularity: String, Codable, CaseIterable, Identifiable, Sendable {
    case everyBeat
    case strongBeatsOnly
    case downbeatsOnly

    public var id: String { rawValue }
    public var localizationKey: String { "koza.beat.granularity.\(rawValue)" }
}

// MARK: - Scene Detection Models

public enum SceneBoundaryKind: String, Codable, Sendable {
    case transitionCut
    case blackFrame
    case duplicateFrame
}

public struct SceneBoundary: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    public var kind: SceneBoundaryKind
    public var score: Double

    public init(id: UUID = UUID(), time: Double, kind: SceneBoundaryKind, score: Double) {
        self.id = id
        self.time = time
        self.kind = kind
        self.score = score
    }
}

public struct SceneAnalysisReport: Codable, Equatable, Sendable {
    public var sceneCuts: [Double]
    public var blackFrames: [Double]
    public var duplicateFrames: [Double]
    public var boundaries: [SceneBoundary]

    public init(
        sceneCuts: [Double] = [],
        blackFrames: [Double] = [],
        duplicateFrames: [Double] = [],
        boundaries: [SceneBoundary] = []
    ) {
        self.sceneCuts = sceneCuts
        self.blackFrames = blackFrames
        self.duplicateFrames = duplicateFrames
        self.boundaries = boundaries
    }
}

// MARK: - Smart Face Tracking Configuration & Result

public struct SmartFaceTrackingSettings: Codable, Equatable, Sendable {
    public var zoomFactor: Double
    public var smoothing: Double
    public var headroomOffsetNormalized: Double
    public var manualOffsetX: Double
    public var manualOffsetY: Double
    public var lockScale: Bool

    public init(
        zoomFactor: Double = 1.25,
        smoothing: Double = 0.65,
        headroomOffsetNormalized: Double = 0.06,
        manualOffsetX: Double = 0.0,
        manualOffsetY: Double = 0.0,
        lockScale: Bool = false
    ) {
        self.zoomFactor = zoomFactor
        self.smoothing = smoothing
        self.headroomOffsetNormalized = headroomOffsetNormalized
        self.manualOffsetX = manualOffsetX
        self.manualOffsetY = manualOffsetY
        self.lockScale = lockScale
    }
}

public struct SmartFaceTrackResult: Codable, Equatable, Sendable {
    public var trackedTarget: TrackedTarget
    public var keyframesX: [Keyframe]
    public var keyframesY: [Keyframe]
    public var keyframesScaleX: [Keyframe]
    public var keyframesScaleY: [Keyframe]
    public var averageFaceBottomNormalized: Double

    public init(
        trackedTarget: TrackedTarget,
        keyframesX: [Keyframe],
        keyframesY: [Keyframe],
        keyframesScaleX: [Keyframe],
        keyframesScaleY: [Keyframe],
        averageFaceBottomNormalized: Double = 0.6
    ) {
        self.trackedTarget = trackedTarget
        self.keyframesX = keyframesX
        self.keyframesY = keyframesY
        self.keyframesScaleX = keyframesScaleX
        self.keyframesScaleY = keyframesScaleY
        self.averageFaceBottomNormalized = averageFaceBottomNormalized
    }
}
