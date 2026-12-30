import Foundation

// MARK: - Arabic & Typography Models

public enum TextWritingDirection: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto
    case rightToLeft
    case leftToRight

    public var id: String { rawValue }
    public var localizationKey: String { "text.direction.\(rawValue)" }
}

public enum NumeralFormatStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case preserve
    case westernArabic   // 0123456789
    case easternArabic   // ٠١٢٣٤٥٦٧٨٩

    public var id: String { rawValue }
    public var localizationKey: String { "text.numerals.\(rawValue)" }
}

public enum TextAlignmentMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case leading
    case center
    case trailing
    case natural

    public var id: String { rawValue }
}

public enum TextAnimationPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case cinematicFadeUp
    case typewriter
    case kineticBounce
    case arabicCalligraphyReveal
    case neonFlicker
    case slideFromEdge
    case maskWipeReveal
    case scalePop3D

    public var id: String { rawValue }
    public var localizationKey: String { "text.anim.\(rawValue)" }
}

public struct RGBAColor: Codable, Equatable, Sendable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    public static let white = RGBAColor(r: 1, g: 1, b: 1, a: 1)
    public static let black = RGBAColor(r: 0, g: 0, b: 0, a: 1)
    public static let gold = RGBAColor(r: 0.851, g: 0.686, b: 0.298, a: 1)
    public static let clear = RGBAColor(r: 0, g: 0, b: 0, a: 0)
}

public struct TextLayer: Codable, Equatable, Sendable {
    public var text: String
    public var fontName: String
    public var customFontFileName: String?
    public var fontSize: Double
    public var letterSpacing: Double
    public var lineSpacing: Double
    public var direction: TextWritingDirection
    public var alignment: TextAlignmentMode
    public var numeralStyle: NumeralFormatStyle
    public var fillColor: RGBAColor
    public var useGradient: Bool
    public var gradientEndColor: RGBAColor
    public var gradientAngle: Double
    public var outlineEnabled: Bool
    public var outlineColor: RGBAColor
    public var outlineWidth: Double
    public var shadowEnabled: Bool
    public var shadowColor: RGBAColor
    public var shadowRadius: Double
    public var shadowOffsetX: Double
    public var shadowOffsetY: Double
    public var glowEnabled: Bool
    public var glowColor: RGBAColor
    public var glowRadius: Double
    public var backgroundPillEnabled: Bool
    public var backgroundPillColor: RGBAColor
    public var useAsVideoMask: Bool
    public var animationPreset: TextAnimationPreset
    public var animationDuration: Double
    public var is3DExtruded: Bool
    public var extrusionDepth: Double

    public init(
        text: String = "MOTION X ELITE",
        fontName: String = "GeezaPro-Bold",
        customFontFileName: String? = nil,
        fontSize: Double = 72,
        letterSpacing: Double = 0,
        lineSpacing: Double = 10,
        direction: TextWritingDirection = .auto,
        alignment: TextAlignmentMode = .center,
        numeralStyle: NumeralFormatStyle = .preserve,
        fillColor: RGBAColor = .white,
        useGradient: Bool = false,
        gradientEndColor: RGBAColor = .gold,
        gradientAngle: Double = 45,
        outlineEnabled: Bool = false,
        outlineColor: RGBAColor = .black,
        outlineWidth: Double = 3.0,
        shadowEnabled: Bool = true,
        shadowColor: RGBAColor = RGBAColor(r: 0, g: 0, b: 0, a: 0.75),
        shadowRadius: Double = 8,
        shadowOffsetX: Double = 0,
        shadowOffsetY: Double = 4,
        glowEnabled: Bool = false,
        glowColor: RGBAColor = .gold,
        glowRadius: Double = 14,
        backgroundPillEnabled: Bool = false,
        backgroundPillColor: RGBAColor = RGBAColor(r: 0.08, g: 0.08, b: 0.09, a: 0.72),
        useAsVideoMask: Bool = false,
        animationPreset: TextAnimationPreset = .cinematicFadeUp,
        animationDuration: Double = 0.8,
        is3DExtruded: Bool = false,
        extrusionDepth: Double = 8.0
    ) {
        self.text = text
        self.fontName = fontName
        self.customFontFileName = customFontFileName
        self.fontSize = fontSize
        self.letterSpacing = letterSpacing
        self.lineSpacing = lineSpacing
        self.direction = direction
        self.alignment = alignment
        self.numeralStyle = numeralStyle
        self.fillColor = fillColor
        self.useGradient = useGradient
        self.gradientEndColor = gradientEndColor
        self.gradientAngle = gradientAngle
        self.outlineEnabled = outlineEnabled
        self.outlineColor = outlineColor
        self.outlineWidth = outlineWidth
        self.shadowEnabled = shadowEnabled
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.shadowOffsetX = shadowOffsetX
        self.shadowOffsetY = shadowOffsetY
        self.glowEnabled = glowEnabled
        self.glowColor = glowColor
        self.glowRadius = glowRadius
        self.backgroundPillEnabled = backgroundPillEnabled
        self.backgroundPillColor = backgroundPillColor
        self.useAsVideoMask = useAsVideoMask
        self.animationPreset = animationPreset
        self.animationDuration = animationDuration
        self.is3DExtruded = is3DExtruded
        self.extrusionDepth = extrusionDepth
    }
}

// MARK: - Subtitles (SRT + Auto Captions)

public struct SubtitleCue: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var index: Int
    public var startTime: Double
    public var endTime: Double
    public var text: String
    public var languageCode: String

    public init(
        id: UUID = UUID(),
        index: Int,
        startTime: Double,
        endTime: Double,
        text: String,
        languageCode: String = "ar"
    ) {
        self.id = id
        self.index = index
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.languageCode = languageCode
    }
}

public struct SubtitleStyle: Codable, Equatable, Sendable {
    public var fontName: String
    public var fontSize: Double
    public var textColor: RGBAColor
    public var outlineColor: RGBAColor
    public var outlineWidth: Double
    public var backgroundColor: RGBAColor
    public var verticalOffsetNormalized: Double
    public var direction: TextWritingDirection
    public var numeralStyle: NumeralFormatStyle
    public var highlightActiveWord: Bool
    public var highlightColor: RGBAColor

    public init(
        fontName: String = "GeezaPro-Bold",
        fontSize: Double = 46,
        textColor: RGBAColor = .white,
        outlineColor: RGBAColor = .black,
        outlineWidth: Double = 2.5,
        backgroundColor: RGBAColor = RGBAColor(r: 0, g: 0, b: 0, a: 0.6),
        verticalOffsetNormalized: Double = 0.85,
        direction: TextWritingDirection = .auto,
        numeralStyle: NumeralFormatStyle = .preserve,
        highlightActiveWord: Bool = true,
        highlightColor: RGBAColor = .gold
    ) {
        self.fontName = fontName
        self.fontSize = fontSize
        self.textColor = textColor
        self.outlineColor = outlineColor
        self.outlineWidth = outlineWidth
        self.backgroundColor = backgroundColor
        self.verticalOffsetNormalized = verticalOffsetNormalized
        self.direction = direction
        self.numeralStyle = numeralStyle
        self.highlightActiveWord = highlightActiveWord
        self.highlightColor = highlightColor
    }
}

// MARK: - 3D Scene Configuration

public struct Scene3DConfiguration: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var cameraX: Double
    public var cameraY: Double
    public var cameraZ: Double
    public var cameraPitch: Double
    public var cameraYaw: Double
    public var cameraFOV: Double
    public var ambientLightIntensity: Double
    public var keyLightIntensity: Double
    public var keyLightAzimuth: Double
    public var keyLightElevation: Double
    public var shadowsEnabled: Bool
    public var depthFogDensity: Double
    public var text3DContent: String
    public var text3DExtrusionDepth: Double
    public var text3DMetallic: Double
    public var text3DRoughness: Double
    public var text3DColor: RGBAColor
    public var particleEmitterEnabled: Bool
    public var particleBirthRate: Double
    public var motionPath: MotionPath

    public init(
        isEnabled: Bool = false,
        cameraX: Double = 0,
        cameraY: Double = 0.5,
        cameraZ: Double = 8.0,
        cameraPitch: Double = -5.0,
        cameraYaw: Double = 0,
        cameraFOV: Double = 55.0,
        ambientLightIntensity: Double = 450,
        keyLightIntensity: Double = 1200,
        keyLightAzimuth: Double = 35,
        keyLightElevation: Double = 45,
        shadowsEnabled: Bool = true,
        depthFogDensity: Double = 0.0,
        text3DContent: String = "MOTION X ELITE",
        text3DExtrusionDepth: Double = 0.45,
        text3DMetallic: Double = 0.85,
        text3DRoughness: Double = 0.22,
        text3DColor: RGBAColor = .gold,
        particleEmitterEnabled: Bool = false,
        particleBirthRate: Double = 120,
        motionPath: MotionPath = MotionPath()
    ) {
        self.isEnabled = isEnabled
        self.cameraX = cameraX
        self.cameraY = cameraY
        self.cameraZ = cameraZ
        self.cameraPitch = cameraPitch
        self.cameraYaw = cameraYaw
        self.cameraFOV = cameraFOV
        self.ambientLightIntensity = ambientLightIntensity
        self.keyLightIntensity = keyLightIntensity
        self.keyLightAzimuth = keyLightAzimuth
        self.keyLightElevation = keyLightElevation
        self.shadowsEnabled = shadowsEnabled
        self.depthFogDensity = depthFogDensity
        self.text3DContent = text3DContent
        self.text3DExtrusionDepth = text3DExtrusionDepth
        self.text3DMetallic = text3DMetallic
        self.text3DRoughness = text3DRoughness
        self.text3DColor = text3DColor
        self.particleEmitterEnabled = particleEmitterEnabled
        self.particleBirthRate = particleBirthRate
        self.motionPath = motionPath
    }
}
