import Foundation

// MARK: - Studio Blend Modes

public enum StudioBlendMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal
    case multiply
    case screen
    case overlay
    case darken
    case lighten
    case colorDodge
    case colorBurn
    case softLight
    case hardLight
    case difference
    case exclusion
    case add
    case subtract
    case hue
    case luminosity

    public var id: String { rawValue }
    public var localizationKey: String { "blend.\(rawValue)" }

    public var metalIndex: Int32 {
        switch self {
        case .normal: return 0
        case .multiply: return 1
        case .screen: return 2
        case .overlay: return 3
        case .darken: return 4
        case .lighten: return 5
        case .colorDodge: return 6
        case .colorBurn: return 7
        case .softLight: return 8
        case .hardLight: return 9
        case .difference: return 10
        case .exclusion: return 11
        case .add: return 12
        case .subtract: return 13
        case .hue: return 14
        case .luminosity: return 15
        }
    }
}

// MARK: - Masking

public enum MaskShapeType: String, Codable, CaseIterable, Identifiable, Sendable {
    case rectangle
    case circle
    case freeform
    case bezier
    case aiSubject

    public var id: String { rawValue }
    public var localizationKey: String { "mask.shape.\(rawValue)" }
}

public struct BezierMaskVertex: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var x: Double
    public var y: Double
    public var controlInX: Double
    public var controlInY: Double
    public var controlOutX: Double
    public var controlOutY: Double

    public init(
        id: UUID = UUID(),
        x: Double,
        y: Double,
        controlInX: Double = 0,
        controlInY: Double = 0,
        controlOutX: Double = 0,
        controlOutY: Double = 0
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.controlInX = controlInX
        self.controlInY = controlInY
        self.controlOutX = controlOutX
        self.controlOutY = controlOutY
    }
}

public struct MaskShapeKeyframe: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    public var vertices: [BezierMaskVertex]

    public init(id: UUID = UUID(), time: Double, vertices: [BezierMaskVertex]) {
        self.id = id
        self.time = time
        self.vertices = vertices
    }
}

public struct MaskLayer: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var shape: MaskShapeType
    public var isInverted: Bool
    public var isEnabled: Bool
    public var centerX: Double
    public var centerY: Double
    public var width: Double
    public var height: Double
    public var rotation: Double
    public var cornerRadius: Double
    public var feather: Double
    public var expansion: Double
    public var opacity: Double
    public var vertices: [BezierMaskVertex]
    public var animatedShapeKeyframes: [MaskShapeKeyframe]
    public var trackedTargetID: UUID?

    public init(
        id: UUID = UUID(),
        name: String = "Mask 1",
        shape: MaskShapeType = .rectangle,
        isInverted: Bool = false,
        isEnabled: Bool = true,
        centerX: Double = 0.5,
        centerY: Double = 0.5,
        width: Double = 0.5,
        height: Double = 0.5,
        rotation: Double = 0,
        cornerRadius: Double = 0,
        feather: Double = 0.02,
        expansion: Double = 0,
        opacity: Double = 1.0,
        vertices: [BezierMaskVertex] = [],
        animatedShapeKeyframes: [MaskShapeKeyframe] = [],
        trackedTargetID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.shape = shape
        self.isInverted = isInverted
        self.isEnabled = isEnabled
        self.centerX = centerX
        self.centerY = centerY
        self.width = width
        self.height = height
        self.rotation = rotation
        self.cornerRadius = cornerRadius
        self.feather = feather
        self.expansion = expansion
        self.opacity = opacity
        self.vertices = vertices
        self.animatedShapeKeyframes = animatedShapeKeyframes
        self.trackedTargetID = trackedTargetID
    }
}

// MARK: - Keying & Rotoscoping

public struct ChromaKeyConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var keyRed: Double
    public var keyGreen: Double
    public var keyBlue: Double
    public var tolerance: Double
    public var softness: Double
    public var spillSuppression: Double
    public var edgeChoke: Double

    public init(
        isEnabled: Bool = true,
        keyRed: Double = 0.05,
        keyGreen: Double = 0.85,
        keyBlue: Double = 0.12,
        tolerance: Double = 0.32,
        softness: Double = 0.12,
        spillSuppression: Double = 0.5,
        edgeChoke: Double = 0.0
    ) {
        self.isEnabled = isEnabled
        self.keyRed = keyRed
        self.keyGreen = keyGreen
        self.keyBlue = keyBlue
        self.tolerance = tolerance
        self.softness = softness
        self.spillSuppression = spillSuppression
        self.edgeChoke = edgeChoke
    }
}

public struct LumaKeyConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var lowThreshold: Double
    public var highThreshold: Double
    public var softness: Double
    public var invert: Bool

    public init(
        isEnabled: Bool = true,
        lowThreshold: Double = 0.0,
        highThreshold: Double = 0.18,
        softness: Double = 0.08,
        invert: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.lowThreshold = lowThreshold
        self.highThreshold = highThreshold
        self.softness = softness
        self.invert = invert
    }
}
