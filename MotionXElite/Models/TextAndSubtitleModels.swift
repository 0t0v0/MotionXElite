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

// MARK: - Subtitles (SRT + Word-Level Auto Captions)

public struct SubtitleWordTiming: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var word: String
    public var startTime: Double
    public var endTime: Double
    public var confidence: Double

    public init(
        id: UUID = UUID(),
        word: String,
        startTime: Double,
        endTime: Double,
        confidence: Double = 1.0
    ) {
        self.id = id
        self.word = word
        self.startTime = startTime
        self.endTime = max(startTime + 0.04, endTime)
        self.confidence = confidence
    }
}

public enum SubtitleTemplatePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case kozaBoldGold
    case hormoziPop
    case cinematicMinimal
    case arabicCalligraphyBar
    case neonPulse
    case karaokeHighlight

    public var id: String { rawValue }
    public var localizationKey: String { "koza.caption.template.\(rawValue)" }

    public func makeStyle() -> SubtitleStyle {
        switch self {
        case .kozaBoldGold:
            return SubtitleStyle(
                fontName: "GeezaPro-Bold",
                fontSize: 52,
                textColor: .white,
                outlineColor: .black,
                outlineWidth: 3.5,
                backgroundColor: RGBAColor(r: 0.05, g: 0.05, b: 0.07, a: 0.72),
                verticalOffsetNormalized: 0.82,
                highlightActiveWord: true,
                highlightColor: .gold,
                template: self,
                animationStyle: .popIn
            )
        case .hormoziPop:
            return SubtitleStyle(
                fontName: "AvenirNext-Heavy",
                fontSize: 60,
                textColor: .white,
                outlineColor: .black,
                outlineWidth: 4.5,
                backgroundColor: .clear,
                verticalOffsetNormalized: 0.75,
                highlightActiveWord: true,
                highlightColor: RGBAColor(r: 0.25, g: 0.95, b: 0.45, a: 1.0),
                template: self,
                animationStyle: .kineticBounce
            )
        case .cinematicMinimal:
            return SubtitleStyle(
                fontName: "GeezaPro",
                fontSize: 40,
                textColor: RGBAColor(r: 0.96, g: 0.96, b: 0.94, a: 1.0),
                outlineColor: .black,
                outlineWidth: 1.5,
                backgroundColor: RGBAColor(r: 0, g: 0, b: 0, a: 0.35),
                verticalOffsetNormalized: 0.88,
                highlightActiveWord: false,
                highlightColor: .gold,
                template: self,
                animationStyle: .fadeUp
            )
        case .arabicCalligraphyBar:
            return SubtitleStyle(
                fontName: "DamascusBold",
                fontSize: 50,
                textColor: .white,
                outlineColor: .black,
                outlineWidth: 2.0,
                backgroundColor: RGBAColor(r: 0.10, g: 0.08, b: 0.05, a: 0.84),
                verticalOffsetNormalized: 0.84,
                direction: .rightToLeft,
                highlightActiveWord: true,
                highlightColor: .gold,
                template: self,
                animationStyle: .slideUp
            )
        case .neonPulse:
            return SubtitleStyle(
                fontName: "SFProDisplay-Bold",
                fontSize: 54,
                textColor: RGBAColor(r: 0.85, g: 0.97, b: 1.0, a: 1.0),
                outlineColor: RGBAColor(r: 0.05, g: 0.55, b: 0.95, a: 1.0),
                outlineWidth: 3.5,
                backgroundColor: .clear,
                verticalOffsetNormalized: 0.80,
                highlightActiveWord: true,
                highlightColor: RGBAColor(r: 1.0, g: 0.25, b: 0.72, a: 1.0),
                template: self,
                animationStyle: .popIn
            )
        case .karaokeHighlight:
            return SubtitleStyle(
                fontName: "GeezaPro-Bold",
                fontSize: 48,
                textColor: RGBAColor(r: 0.82, g: 0.82, b: 0.86, a: 1.0),
                outlineColor: .black,
                outlineWidth: 2.5,
                backgroundColor: RGBAColor(r: 0.06, g: 0.06, b: 0.08, a: 0.78),
                verticalOffsetNormalized: 0.84,
                highlightActiveWord: true,
                highlightColor: RGBAColor(r: 1.0, g: 0.84, b: 0.26, a: 1.0),
                template: self,
                animationStyle: .karaoke
            )
        }
    }
}

public enum SubtitleAnimationStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case popIn
    case fadeUp
    case slideUp
    case kineticBounce
    case karaoke

    public var id: String { rawValue }
    public var localizationKey: String { "koza.caption.anim.\(rawValue)" }
}

public struct SubtitleCue: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var index: Int
    public var startTime: Double
    public var endTime: Double
    public var text: String
    public var languageCode: String
    public var words: [SubtitleWordTiming]

    public init(
        id: UUID = UUID(),
        index: Int,
        startTime: Double,
        endTime: Double,
        text: String,
        languageCode: String = "ar",
        words: [SubtitleWordTiming] = []
    ) {
        self.id = id
        self.index = index
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.languageCode = languageCode
        self.words = words
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        index = try c.decode(Int.self, forKey: .index)
        startTime = try c.decode(Double.self, forKey: .startTime)
        endTime = try c.decode(Double.self, forKey: .endTime)
        text = try c.decode(String.self, forKey: .text)
        languageCode = try c.decodeIfPresent(String.self, forKey: .languageCode) ?? "ar"
        words = try c.decodeIfPresent([SubtitleWordTiming].self, forKey: .words) ?? []
    }

    /// Returns the index of the currently spoken word at `time`, falling back to proportional timing when words array is empty.
    public func activeWordIndex(at time: Double) -> Int? {
        guard time >= startTime && time <= endTime else { return nil }
        if !words.isEmpty {
            if let exact = words.firstIndex(where: { time >= $0.startTime && time <= $0.endTime }) {
                return exact
            }
            if let latest = words.lastIndex(where: { time >= $0.startTime }) {
                return latest
            }
            return 0
        }
        let tokens = text.split(whereSeparator: \.isWhitespace)
        guard !tokens.isEmpty else { return nil }
        let progress = max(0, min(0.9999, (time - startTime) / max(0.05, endTime - startTime)))
        return Int(progress * Double(tokens.count))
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
    public var horizontalOffsetNormalized: Double
    public var alignment: TextAlignmentMode
    public var direction: TextWritingDirection
    public var numeralStyle: NumeralFormatStyle
    public var highlightActiveWord: Bool
    public var highlightColor: RGBAColor
    public var template: SubtitleTemplatePreset
    public var animationStyle: SubtitleAnimationStyle

    public init(
        fontName: String = "GeezaPro-Bold",
        fontSize: Double = 46,
        textColor: RGBAColor = .white,
        outlineColor: RGBAColor = .black,
        outlineWidth: Double = 2.5,
        backgroundColor: RGBAColor = RGBAColor(r: 0, g: 0, b: 0, a: 0.6),
        verticalOffsetNormalized: Double = 0.85,
        horizontalOffsetNormalized: Double = 0.5,
        alignment: TextAlignmentMode = .center,
        direction: TextWritingDirection = .auto,
        numeralStyle: NumeralFormatStyle = .preserve,
        highlightActiveWord: Bool = true,
        highlightColor: RGBAColor = .gold,
        template: SubtitleTemplatePreset = .kozaBoldGold,
        animationStyle: SubtitleAnimationStyle = .popIn
    ) {
        self.fontName = fontName
        self.fontSize = fontSize
        self.textColor = textColor
        self.outlineColor = outlineColor
        self.outlineWidth = outlineWidth
        self.backgroundColor = backgroundColor
        self.verticalOffsetNormalized = verticalOffsetNormalized
        self.horizontalOffsetNormalized = horizontalOffsetNormalized
        self.alignment = alignment
        self.direction = direction
        self.numeralStyle = numeralStyle
        self.highlightActiveWord = highlightActiveWord
        self.highlightColor = highlightColor
        self.template = template
        self.animationStyle = animationStyle
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fontName = try c.decodeIfPresent(String.self, forKey: .fontName) ?? "GeezaPro-Bold"
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 46
        textColor = try c.decodeIfPresent(RGBAColor.self, forKey: .textColor) ?? .white
        outlineColor = try c.decodeIfPresent(RGBAColor.self, forKey: .outlineColor) ?? .black
        outlineWidth = try c.decodeIfPresent(Double.self, forKey: .outlineWidth) ?? 2.5
        backgroundColor = try c.decodeIfPresent(RGBAColor.self, forKey: .backgroundColor) ?? RGBAColor(r: 0, g: 0, b: 0, a: 0.6)
        verticalOffsetNormalized = try c.decodeIfPresent(Double.self, forKey: .verticalOffsetNormalized) ?? 0.85
        horizontalOffsetNormalized = try c.decodeIfPresent(Double.self, forKey: .horizontalOffsetNormalized) ?? 0.5
        alignment = try c.decodeIfPresent(TextAlignmentMode.self, forKey: .alignment) ?? .center
        direction = try c.decodeIfPresent(TextWritingDirection.self, forKey: .direction) ?? .auto
        numeralStyle = try c.decodeIfPresent(NumeralFormatStyle.self, forKey: .numeralStyle) ?? .preserve
        highlightActiveWord = try c.decodeIfPresent(Bool.self, forKey: .highlightActiveWord) ?? true
        highlightColor = try c.decodeIfPresent(RGBAColor.self, forKey: .highlightColor) ?? .gold
        template = try c.decodeIfPresent(SubtitleTemplatePreset.self, forKey: .template) ?? .kozaBoldGold
        animationStyle = try c.decodeIfPresent(SubtitleAnimationStyle.self, forKey: .animationStyle) ?? .popIn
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
