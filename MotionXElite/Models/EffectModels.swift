import Foundation

// MARK: - VFX Categories & Types

public enum EffectCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case cinematic
    case energy
    case atmospheric
    case digital
    case advanced

    public var id: String { rawValue }
    public var localizationKey: String { "vfx.category.\(rawValue)" }
}

public enum VFXEffectType: String, Codable, CaseIterable, Identifiable, Sendable {
    // Cinematic (10)
    case bloom
    case glow
    case filmGrain
    case halation
    case chromaticAberration
    case lensDistortion
    case lensFlare
    case depthOfField
    case motionBlur
    case vignette

    // Energy (7)
    case lightning
    case electricArcs
    case energyAura
    case plasma
    case shockwaves
    case energyBeams
    case magicalParticles

    // Atmospheric (8)
    case smoke
    case fog
    case rain
    case snow
    case fire
    case dust
    case sparks
    case floatingParticles

    // Digital (7)
    case glitch
    case rgbSplit
    case vhs
    case datamosh
    case pixelSorting
    case digitalDistortion
    case scanLines

    // Advanced (9)
    case particleSimulation
    case customShader
    case displacementMap
    case fractalEffect
    case lightRays
    case volumetricLight
    case blackHole
    case portal
    case screenDistortion

    public var id: String { rawValue }

    public var localizationKey: String { "vfx.effect.\(rawValue)" }

    public var category: EffectCategory {
        switch self {
        case .bloom, .glow, .filmGrain, .halation, .chromaticAberration,
             .lensDistortion, .lensFlare, .depthOfField, .motionBlur, .vignette:
            return .cinematic
        case .lightning, .electricArcs, .energyAura, .plasma, .shockwaves,
             .energyBeams, .magicalParticles:
            return .energy
        case .smoke, .fog, .rain, .snow, .fire, .dust, .sparks, .floatingParticles:
            return .atmospheric
        case .glitch, .rgbSplit, .vhs, .datamosh, .pixelSorting, .digitalDistortion, .scanLines:
            return .digital
        case .particleSimulation, .customShader, .displacementMap, .fractalEffect,
             .lightRays, .volumetricLight, .blackHole, .portal, .screenDistortion:
            return .advanced
        }
    }

    public var defaultParameters: [EffectParameter] {
        switch self {
        case .bloom, .glow:
            return [
                EffectParameter(key: "threshold", nameKey: "vfx.param.threshold", value: 0.65, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "radius", nameKey: "vfx.param.radius", value: 0.4, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "warmth", nameKey: "vfx.param.warmth", value: 0.2, minValue: -1.0, maxValue: 1.0)
            ]
        case .filmGrain:
            return [
                EffectParameter(key: "size", nameKey: "vfx.param.size", value: 0.35, minValue: 0.05, maxValue: 1.0),
                EffectParameter(key: "roughness", nameKey: "vfx.param.roughness", value: 0.5, minValue: 0.0, maxValue: 1.0)
            ]
        case .halation:
            return [
                EffectParameter(key: "threshold", nameKey: "vfx.param.threshold", value: 0.72, minValue: 0.1, maxValue: 1.0),
                EffectParameter(key: "spread", nameKey: "vfx.param.spread", value: 0.45, minValue: 0.0, maxValue: 1.0)
            ]
        case .chromaticAberration, .rgbSplit:
            return [
                EffectParameter(key: "offset", nameKey: "vfx.param.offset", value: 0.3, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "angle", nameKey: "vfx.param.angle", value: 0.0, minValue: 0.0, maxValue: 360.0)
            ]
        case .lensDistortion, .screenDistortion:
            return [
                EffectParameter(key: "curvature", nameKey: "vfx.param.curvature", value: 0.25, minValue: -1.0, maxValue: 1.0),
                EffectParameter(key: "scale", nameKey: "vfx.param.scale", value: 1.0, minValue: 0.5, maxValue: 1.5)
            ]
        case .blackHole, .portal, .shockwaves:
            return [
                EffectParameter(key: "centerX", nameKey: "vfx.param.centerX", value: 0.5, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "centerY", nameKey: "vfx.param.centerY", value: 0.5, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "radius", nameKey: "vfx.param.radius", value: 0.32, minValue: 0.05, maxValue: 0.9),
                EffectParameter(key: "swirl", nameKey: "vfx.param.swirl", value: 0.65, minValue: -1.0, maxValue: 1.0)
            ]
        default:
            return [
                EffectParameter(key: "scale", nameKey: "vfx.param.scale", value: 0.5, minValue: 0.0, maxValue: 1.0),
                EffectParameter(key: "speed", nameKey: "vfx.param.speed", value: 0.5, minValue: 0.0, maxValue: 2.0),
                EffectParameter(key: "density", nameKey: "vfx.param.density", value: 0.5, minValue: 0.0, maxValue: 1.0)
            ]
        }
    }
}

public struct EffectParameter: Identifiable, Codable, Equatable, Sendable {
    public var id: String { key }
    public var key: String
    public var nameKey: String
    public var value: Double
    public var minValue: Double
    public var maxValue: Double
    public var keyframes: [Keyframe]

    public init(
        key: String,
        nameKey: String,
        value: Double,
        minValue: Double,
        maxValue: Double,
        keyframes: [Keyframe] = []
    ) {
        self.key = key
        self.nameKey = nameKey
        self.value = value
        self.minValue = minValue
        self.maxValue = maxValue
        self.keyframes = keyframes
    }
}

public struct VFXEffect: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var type: VFXEffectType
    public var isEnabled: Bool
    public var intensity: Double
    public var intensityKeyframes: [Keyframe]
    public var parameters: [EffectParameter]
    public var customShaderSource: String?

    public init(
        id: UUID = UUID(),
        type: VFXEffectType,
        isEnabled: Bool = true,
        intensity: Double = 0.75,
        intensityKeyframes: [Keyframe] = [],
        parameters: [EffectParameter]? = nil,
        customShaderSource: String? = nil
    ) {
        self.id = id
        self.type = type
        self.isEnabled = isEnabled
        self.intensity = intensity
        self.intensityKeyframes = intensityKeyframes
        self.parameters = parameters ?? type.defaultParameters
        self.customShaderSource = customShaderSource
    }

    public func parameterValue(for key: String, at localTime: Double) -> Double {
        guard let param = parameters.first(where: { $0.key == key }) else { return 0.5 }
        if param.keyframes.isEmpty {
            return param.value
        }
        return KeyframeEvaluator.evaluate(keyframes: param.keyframes, at: localTime, defaultValue: param.value)
    }

    public func evaluatedIntensity(at localTime: Double) -> Double {
        if intensityKeyframes.isEmpty {
            return intensity
        }
        return KeyframeEvaluator.evaluate(keyframes: intensityKeyframes, at: localTime, defaultValue: intensity)
    }
}

// MARK: - Presets

public struct StudioPreset: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var category: String
    public var effects: [VFXEffect]
    public var colorGrade: ColorGrade?
    public var transition: TransitionPlacement?
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        category: String = "Custom",
        effects: [VFXEffect] = [],
        colorGrade: ColorGrade? = nil,
        transition: TransitionPlacement? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.effects = effects
        self.colorGrade = colorGrade
        self.transition = transition
        self.createdAt = createdAt
    }
}
