import Foundation

// MARK: - Animatable Properties & Easing

public enum AnimatableProperty: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case positionX
    case positionY
    case positionZ
    case scaleX
    case scaleY
    case rotationX
    case rotationY
    case rotationZ
    case anchorX
    case anchorY
    case opacity
    case volume
    case maskExpansion
    case maskFeather
    case effectIntensity
    case cameraX
    case cameraY
    case cameraZ
    case cameraFOV

    public var id: String { rawValue }

    public var localizationKey: String { "keyframe.prop.\(rawValue)" }
}

public enum EasingType: String, Codable, CaseIterable, Identifiable, Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut
    case hold
    case cubicBezier
    case spring

    public var id: String { rawValue }

    public var defaultControlPoints: CubicBezierCurve {
        switch self {
        case .linear: return CubicBezierCurve(p1x: 0.0, p1y: 0.0, p2x: 1.0, p2y: 1.0)
        case .easeIn: return CubicBezierCurve(p1x: 0.42, p1y: 0.0, p2x: 1.0, p2y: 1.0)
        case .easeOut: return CubicBezierCurve(p1x: 0.0, p1y: 0.0, p2x: 0.58, p2y: 1.0)
        case .easeInOut: return CubicBezierCurve(p1x: 0.42, p1y: 0.0, p2x: 0.58, p2y: 1.0)
        case .hold: return CubicBezierCurve(p1x: 0.0, p1y: 0.0, p2x: 0.0, p2y: 0.0)
        case .cubicBezier: return CubicBezierCurve(p1x: 0.25, p1y: 0.1, p2x: 0.25, p2y: 1.0)
        case .spring: return CubicBezierCurve(p1x: 0.34, p1y: 1.45, p2x: 0.64, p2y: 1.0)
        }
    }
}

public struct CubicBezierCurve: Codable, Equatable, Sendable {
    public var p1x: Double
    public var p1y: Double
    public var p2x: Double
    public var p2y: Double

    public init(p1x: Double = 0.42, p1y: Double = 0.0, p2x: Double = 0.58, p2y: Double = 1.0) {
        self.p1x = p1x
        self.p1y = p1y
        self.p2x = p2x
        self.p2y = p2y
    }
}

public struct Keyframe: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    /// Time relative to clip start in seconds
    public var time: Double
    public var value: Double
    public var easing: EasingType
    public var bezier: CubicBezierCurve

    public init(
        id: UUID = UUID(),
        time: Double,
        value: Double,
        easing: EasingType = .easeInOut,
        bezier: CubicBezierCurve? = nil
    ) {
        self.id = id
        self.time = time
        self.value = value
        self.easing = easing
        self.bezier = bezier ?? easing.defaultControlPoints
    }
}

// MARK: - 2D/3D Motion Path

public struct MotionPathNode: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    public var x: Double
    public var y: Double
    public var z: Double
    public var handleInX: Double
    public var handleInY: Double
    public var handleOutX: Double
    public var handleOutY: Double

    public init(
        id: UUID = UUID(),
        time: Double,
        x: Double,
        y: Double,
        z: Double = 0,
        handleInX: Double = 0,
        handleInY: Double = 0,
        handleOutX: Double = 0,
        handleOutY: Double = 0
    ) {
        self.id = id
        self.time = time
        self.x = x
        self.y = y
        self.z = z
        self.handleInX = handleInX
        self.handleInY = handleInY
        self.handleOutX = handleOutX
        self.handleOutY = handleOutY
    }
}

public struct MotionPath: Codable, Equatable, Sendable {
    public var nodes: [MotionPathNode]
    public var orientAlongPath: Bool
    public var closed: Bool

    public init(nodes: [MotionPathNode] = [], orientAlongPath: Bool = false, closed: Bool = false) {
        self.nodes = nodes
        self.orientAlongPath = orientAlongPath
        self.closed = closed
    }
}
