import Foundation
import CoreGraphics

// MARK: - Aspect Ratio & Project Resolution

public enum AspectRatioPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case landscape16x9 = "16:9"
    case portrait9x16 = "9:16"
    case square1x1 = "1:1"
    case cinema21x9 = "21:9"
    case social4x5 = "4:5"
    case classic4x3 = "4:3"

    public var id: String { rawValue }

    public var ratio: CGFloat {
        switch self {
        case .landscape16x9: return 16.0 / 9.0
        case .portrait9x16: return 9.0 / 16.0
        case .square1x1: return 1.0
        case .cinema21x9: return 21.0 / 9.0
        case .social4x5: return 4.0 / 5.0
        case .classic4x3: return 4.0 / 3.0
        }
    }

    public func resolution(baseShortSide: Int = 1080) -> CGSize {
        let short = CGFloat(baseShortSide)
        switch self {
        case .landscape16x9: return CGSize(width: round(short * 16.0 / 9.0), height: short)
        case .portrait9x16: return CGSize(width: short, height: round(short * 16.0 / 9.0))
        case .square1x1: return CGSize(width: short, height: short)
        case .cinema21x9: return CGSize(width: round(short * 21.0 / 9.0), height: short)
        case .social4x5: return CGSize(width: short, height: round(short * 5.0 / 4.0))
        case .classic4x3: return CGSize(width: round(short * 4.0 / 3.0), height: short)
        }
    }
}

// MARK: - Project

public struct StudioProject: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var createdAt: Date
    public var modifiedAt: Date
    public var aspectRatio: AspectRatioPreset
    public var frameRate: Double
    public var colorSpace: ColorSpaceMode
    public var timeline: Timeline
    public var preCompositions: [PreComposition]
    public var mediaLibrary: [MediaAsset]
    public var subtitles: [SubtitleCue]
    public var subtitleStyle: SubtitleStyle
    public var trackedTargets: [TrackedTarget]
    public var masterAudioSettings: AudioClipSettings
    public var beatMarkers: [BeatMarker]
    public var timelineMarkers: [TimelineMarker]
    public var detectedBPM: Double?
    public var scene3DConfig: Scene3DConfiguration
    public var exportConfig: ExportConfiguration
    public var schemaVersion: Int

    public init(
        id: UUID = UUID(),
        name: String = "Untitled Project",
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        aspectRatio: AspectRatioPreset = .landscape16x9,
        frameRate: Double = 30.0,
        colorSpace: ColorSpaceMode = .rec709,
        timeline: Timeline = Timeline.defaultStudioTimeline(),
        preCompositions: [PreComposition] = [],
        mediaLibrary: [MediaAsset] = [],
        subtitles: [SubtitleCue] = [],
        subtitleStyle: SubtitleStyle = SubtitleStyle(),
        trackedTargets: [TrackedTarget] = [],
        masterAudioSettings: AudioClipSettings = AudioClipSettings(),
        beatMarkers: [BeatMarker] = [],
        timelineMarkers: [TimelineMarker] = [],
        detectedBPM: Double? = nil,
        scene3DConfig: Scene3DConfiguration = Scene3DConfiguration(),
        exportConfig: ExportConfiguration = ExportConfiguration(),
        schemaVersion: Int = 2
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.aspectRatio = aspectRatio
        self.frameRate = frameRate
        self.colorSpace = colorSpace
        self.timeline = timeline
        self.preCompositions = preCompositions
        self.mediaLibrary = mediaLibrary
        self.subtitles = subtitles
        self.subtitleStyle = subtitleStyle
        self.trackedTargets = trackedTargets
        self.masterAudioSettings = masterAudioSettings
        self.beatMarkers = beatMarkers
        self.timelineMarkers = timelineMarkers
        self.detectedBPM = detectedBPM
        self.scene3DConfig = scene3DConfig
        self.exportConfig = exportConfig
        self.schemaVersion = schemaVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        modifiedAt = try c.decode(Date.self, forKey: .modifiedAt)
        aspectRatio = try c.decode(AspectRatioPreset.self, forKey: .aspectRatio)
        frameRate = try c.decode(Double.self, forKey: .frameRate)
        colorSpace = try c.decode(ColorSpaceMode.self, forKey: .colorSpace)
        timeline = try c.decode(Timeline.self, forKey: .timeline)
        preCompositions = try c.decodeIfPresent([PreComposition].self, forKey: .preCompositions) ?? []
        mediaLibrary = try c.decodeIfPresent([MediaAsset].self, forKey: .mediaLibrary) ?? []
        subtitles = try c.decodeIfPresent([SubtitleCue].self, forKey: .subtitles) ?? []
        subtitleStyle = try c.decodeIfPresent(SubtitleStyle.self, forKey: .subtitleStyle) ?? SubtitleStyle()
        trackedTargets = try c.decodeIfPresent([TrackedTarget].self, forKey: .trackedTargets) ?? []
        masterAudioSettings = try c.decodeIfPresent(AudioClipSettings.self, forKey: .masterAudioSettings) ?? AudioClipSettings()
        beatMarkers = try c.decodeIfPresent([BeatMarker].self, forKey: .beatMarkers) ?? []
        timelineMarkers = try c.decodeIfPresent([TimelineMarker].self, forKey: .timelineMarkers) ?? []
        detectedBPM = try c.decodeIfPresent(Double.self, forKey: .detectedBPM)
        scene3DConfig = try c.decodeIfPresent(Scene3DConfiguration.self, forKey: .scene3DConfig) ?? Scene3DConfiguration()
        exportConfig = try c.decodeIfPresent(ExportConfiguration.self, forKey: .exportConfig) ?? ExportConfiguration()
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 2
    }

    public var duration: Double {
        let clipMax = timeline.tracks
            .flatMap(\.clips)
            .map(\.timelineEnd)
            .max() ?? 0
        let subMax = subtitles.map(\.endTime).max() ?? 0
        return max(clipMax, subMax, 1.0)
    }

    public var renderSize: CGSize {
        aspectRatio.resolution(baseShortSide: exportConfig.resolution.shortSidePixels)
    }
}

// MARK: - Media Asset

public enum MediaKind: String, Codable, Sendable {
    case video
    case image
    case audio
    case graphic
    case preComposition
    case adjustment
}

public struct MediaAsset: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var displayName: String
    public var kind: MediaKind
    public var relativePath: String
    public var proxyRelativePath: String?
    public var duration: Double
    public var naturalWidth: Int
    public var naturalHeight: Int
    public var nominalFrameRate: Double
    public var isHDR: Bool
    public var isAppleLog: Bool
    public var hasAudio: Bool
    public var importedAt: Date

    public init(
        id: UUID = UUID(),
        displayName: String,
        kind: MediaKind,
        relativePath: String,
        proxyRelativePath: String? = nil,
        duration: Double,
        naturalWidth: Int,
        naturalHeight: Int,
        nominalFrameRate: Double = 30.0,
        isHDR: Bool = false,
        isAppleLog: Bool = false,
        hasAudio: Bool = true,
        importedAt: Date = Date()
    ) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.relativePath = relativePath
        self.proxyRelativePath = proxyRelativePath
        self.duration = duration
        self.naturalWidth = naturalWidth
        self.naturalHeight = naturalHeight
        self.nominalFrameRate = nominalFrameRate
        self.isHDR = isHDR
        self.isAppleLog = isAppleLog
        self.hasAudio = hasAudio
        self.importedAt = importedAt
    }
}

// MARK: - Timeline & Tracks

public enum TrackType: String, Codable, CaseIterable, Sendable {
    case video
    case overlay
    case text
    case adjustment
    case audio
    case voiceover
}

public struct Timeline: Codable, Equatable, Sendable {
    public var tracks: [Track]
    public var groups: [ClipGroup]
    public var rippleEditEnabled: Bool
    public var snappingEnabled: Bool
    public var useProxyMedia: Bool
    public var playheadTime: Double
    public var zoomScale: Double

    public init(
        tracks: [Track] = [],
        groups: [ClipGroup] = [],
        rippleEditEnabled: Bool = true,
        snappingEnabled: Bool = true,
        useProxyMedia: Bool = false,
        playheadTime: Double = 0,
        zoomScale: Double = 1.0
    ) {
        self.tracks = tracks
        self.groups = groups
        self.rippleEditEnabled = rippleEditEnabled
        self.snappingEnabled = snappingEnabled
        self.useProxyMedia = useProxyMedia
        self.playheadTime = playheadTime
        self.zoomScale = zoomScale
    }

    public static func defaultStudioTimeline() -> Timeline {
        Timeline(tracks: [
            Track(name: "V1", type: .video, zIndex: 10),
            Track(name: "V2", type: .overlay, zIndex: 20),
            Track(name: "T1", type: .text, zIndex: 30),
            Track(name: "A1", type: .audio, zIndex: 0),
            Track(name: "VO", type: .voiceover, zIndex: -10)
        ])
    }
}

public struct Track: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var type: TrackType
    public var zIndex: Int
    public var isMuted: Bool
    public var isSolo: Bool
    public var isHidden: Bool
    public var isLocked: Bool
    public var volume: Double
    public var pan: Double
    public var clips: [TimelineClip]

    public init(
        id: UUID = UUID(),
        name: String,
        type: TrackType,
        zIndex: Int = 0,
        isMuted: Bool = false,
        isSolo: Bool = false,
        isHidden: Bool = false,
        isLocked: Bool = false,
        volume: Double = 1.0,
        pan: Double = 0.0,
        clips: [TimelineClip] = []
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.zIndex = zIndex
        self.isMuted = isMuted
        self.isSolo = isSolo
        self.isHidden = isHidden
        self.isLocked = isLocked
        self.volume = volume
        self.pan = pan
        self.clips = clips
    }
}

// MARK: - Timeline Clip

public struct SpeedRampPoint: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// Normalized time within the clip [0...1]
    public var normalizedTime: Double
    /// Speed multiplier [0.1...16.0]
    public var speed: Double
    public var easing: EasingType

    public init(id: UUID = UUID(), normalizedTime: Double, speed: Double, easing: EasingType = .easeInOut) {
        self.id = id
        self.normalizedTime = normalizedTime
        self.speed = speed
        self.easing = easing
    }
}

public struct CropRect: Codable, Equatable, Sendable {
    public var left: Double
    public var right: Double
    public var top: Double
    public var bottom: Double

    public init(left: Double = 0, right: Double = 0, top: Double = 0, bottom: Double = 0) {
        self.left = left
        self.right = right
        self.top = top
        self.bottom = bottom
    }

    public static let zero = CropRect()
}

public struct ClipTransform: Codable, Equatable, Sendable {
    public var positionX: Double
    public var positionY: Double
    public var positionZ: Double
    public var scaleX: Double
    public var scaleY: Double
    public var rotationX: Double
    public var rotationY: Double
    public var rotationZ: Double
    public var anchorX: Double
    public var anchorY: Double
    public var opacity: Double
    public var crop: CropRect
    public var motionBlurEnabled: Bool
    public var motionBlurShutterAngle: Double

    public init(
        positionX: Double = 0,
        positionY: Double = 0,
        positionZ: Double = 0,
        scaleX: Double = 1.0,
        scaleY: Double = 1.0,
        rotationX: Double = 0,
        rotationY: Double = 0,
        rotationZ: Double = 0,
        anchorX: Double = 0.5,
        anchorY: Double = 0.5,
        opacity: Double = 1.0,
        crop: CropRect = .zero,
        motionBlurEnabled: Bool = false,
        motionBlurShutterAngle: Double = 180.0
    ) {
        self.positionX = positionX
        self.positionY = positionY
        self.positionZ = positionZ
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.rotationX = rotationX
        self.rotationY = rotationY
        self.rotationZ = rotationZ
        self.anchorX = anchorX
        self.anchorY = anchorY
        self.opacity = opacity
        self.crop = crop
        self.motionBlurEnabled = motionBlurEnabled
        self.motionBlurShutterAngle = motionBlurShutterAngle
    }
}

public struct TimelineClip: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var assetID: UUID?
    public var preCompID: UUID?
    public var kind: MediaKind
    public var timelineStart: Double
    public var sourceStart: Double
    public var sourceDuration: Double
    public var speed: Double
    public var speedRampPoints: [SpeedRampPoint]
    public var useOpticalFlow: Bool
    public var isReversed: Bool
    public var isFreezeFrame: Bool
    public var freezeSourceTime: Double?
    public var transform: ClipTransform
    public var blendMode: StudioBlendMode
    public var parentClipID: UUID?
    public var groupID: UUID?
    public var keyframes: [AnimatableProperty: [Keyframe]]
    public var motionPath: MotionPath?
    public var effects: [VFXEffect]
    public var masks: [MaskLayer]
    public var chromaKey: ChromaKeyConfig?
    public var lumaKey: LumaKeyConfig?
    public var colorGrade: ColorGrade
    public var audioSettings: AudioClipSettings
    public var textLayer: TextLayer?
    public var transitionIn: TransitionPlacement?
    public var transitionOut: TransitionPlacement?
    public var stabilization: StabilizationConfig?
    public var trackedAttachmentID: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        assetID: UUID? = nil,
        preCompID: UUID? = nil,
        kind: MediaKind = .video,
        timelineStart: Double = 0,
        sourceStart: Double = 0,
        sourceDuration: Double = 5.0,
        speed: Double = 1.0,
        speedRampPoints: [SpeedRampPoint] = [],
        useOpticalFlow: Bool = false,
        isReversed: Bool = false,
        isFreezeFrame: Bool = false,
        freezeSourceTime: Double? = nil,
        transform: ClipTransform = ClipTransform(),
        blendMode: StudioBlendMode = .normal,
        parentClipID: UUID? = nil,
        groupID: UUID? = nil,
        keyframes: [AnimatableProperty: [Keyframe]] = [:],
        motionPath: MotionPath? = nil,
        effects: [VFXEffect] = [],
        masks: [MaskLayer] = [],
        chromaKey: ChromaKeyConfig? = nil,
        lumaKey: LumaKeyConfig? = nil,
        colorGrade: ColorGrade = ColorGrade(),
        audioSettings: AudioClipSettings = AudioClipSettings(),
        textLayer: TextLayer? = nil,
        transitionIn: TransitionPlacement? = nil,
        transitionOut: TransitionPlacement? = nil,
        stabilization: StabilizationConfig? = nil,
        trackedAttachmentID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.assetID = assetID
        self.preCompID = preCompID
        self.kind = kind
        self.timelineStart = timelineStart
        self.sourceStart = sourceStart
        self.sourceDuration = sourceDuration
        self.speed = speed
        self.speedRampPoints = speedRampPoints
        self.useOpticalFlow = useOpticalFlow
        self.isReversed = isReversed
        self.isFreezeFrame = isFreezeFrame
        self.freezeSourceTime = freezeSourceTime
        self.transform = transform
        self.blendMode = blendMode
        self.parentClipID = parentClipID
        self.groupID = groupID
        self.keyframes = keyframes
        self.motionPath = motionPath
        self.effects = effects
        self.masks = masks
        self.chromaKey = chromaKey
        self.lumaKey = lumaKey
        self.colorGrade = colorGrade
        self.audioSettings = audioSettings
        self.textLayer = textLayer
        self.transitionIn = transitionIn
        self.transitionOut = transitionOut
        self.stabilization = stabilization
        self.trackedAttachmentID = trackedAttachmentID
    }

    /// Effective duration on the timeline considering constant speed or speed ramp integral.
    public var timelineDuration: Double {
        if isFreezeFrame {
            return max(0.05, sourceDuration)
        }
        if speedRampPoints.count >= 2 {
            let sorted = speedRampPoints.sorted { $0.normalizedTime < $1.normalizedTime }
            var totalAvgSpeed = 0.0
            for idx in 0..<(sorted.count - 1) {
                let dt = sorted[idx + 1].normalizedTime - sorted[idx].normalizedTime
                let avg = (sorted[idx].speed + sorted[idx + 1].speed) * 0.5
                totalAvgSpeed += dt * max(0.05, avg)
            }
            let effectiveSpeed = max(0.05, totalAvgSpeed)
            return max(0.05, sourceDuration / effectiveSpeed)
        }
        return max(0.05, sourceDuration / max(0.05, speed))
    }

    public var timelineEnd: Double {
        timelineStart + timelineDuration
    }

    public func contains(time: Double) -> Bool {
        time >= timelineStart && time <= timelineEnd
    }
}

public struct ClipGroup: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var clipIDs: [UUID]

    public init(id: UUID = UUID(), name: String, clipIDs: [UUID]) {
        self.id = id
        self.name = name
        self.clipIDs = clipIDs
    }
}

public struct PreComposition: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var timeline: Timeline
    public var aspectRatio: AspectRatioPreset
    public var frameRate: Double

    public init(
        id: UUID = UUID(),
        name: String,
        timeline: Timeline,
        aspectRatio: AspectRatioPreset = .landscape16x9,
        frameRate: Double = 30.0
    ) {
        self.id = id
        self.name = name
        self.timeline = timeline
        self.aspectRatio = aspectRatio
        self.frameRate = frameRate
    }
}

// MARK: - Transitions

public enum TransitionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case crossDissolve
    case dipToBlack
    case cinematicWipe
    case zoomIn
    case zoomOut
    case whipPanLeft
    case whipPanRight
    case glitchSlice
    case lightLeakWarm
    case flashWhite
    case directionalBlur
    case lensDistortion
    case radialMask
    case cube3DFlip
    case pageCurl3D

    public var id: String { rawValue }

    public var localizationKey: String {
        "transition.\(rawValue)"
    }
}

public struct TransitionPlacement: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var type: TransitionType
    public var duration: Double
    public var intensity: Double
    public var easing: EasingType
    public var customParameters: [String: Double]

    public init(
        id: UUID = UUID(),
        type: TransitionType,
        duration: Double = 0.6,
        intensity: Double = 1.0,
        easing: EasingType = .easeInOut,
        customParameters: [String: Double] = [:]
    ) {
        self.id = id
        self.type = type
        self.duration = duration
        self.intensity = intensity
        self.easing = easing
        self.customParameters = customParameters
    }
}
