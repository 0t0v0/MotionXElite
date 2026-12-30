import Foundation

// MARK: - Color Space & Film Stocks

public enum ColorSpaceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case rec709
    case appleLog
    case hdrHLG
    case hdrPQ
    case displayP3

    public var id: String { rawValue }
    public var localizationKey: String { "color.space.\(rawValue)" }
}

public enum FilmEmulationStock: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case kodak2383
    case fujiEterna
    case cineStill800T
    case kodakPortra400
    case ilfordHP5Mono

    public var id: String { rawValue }
    public var localizationKey: String { "color.film.\(rawValue)" }
}

// MARK: - Wheels, Curves, HSL, LUT

public struct ColorWheelOffset: Codable, Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var luminance: Double

    public init(red: Double = 0, green: Double = 0, blue: Double = 0, luminance: Double = 0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.luminance = luminance
    }

    public static let neutral = ColorWheelOffset()
}

public struct CurveControlPoint: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var x: Double
    public var y: Double

    public init(id: UUID = UUID(), x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

public struct RGBCurves: Codable, Equatable, Sendable {
    public var master: [CurveControlPoint]
    public var red: [CurveControlPoint]
    public var green: [CurveControlPoint]
    public var blue: [CurveControlPoint]

    public init(
        master: [CurveControlPoint] = Self.identityCurve,
        red: [CurveControlPoint] = Self.identityCurve,
        green: [CurveControlPoint] = Self.identityCurve,
        blue: [CurveControlPoint] = Self.identityCurve
    ) {
        self.master = master
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static var identityCurve: [CurveControlPoint] {
        [
            CurveControlPoint(x: 0.0, y: 0.0),
            CurveControlPoint(x: 0.25, y: 0.25),
            CurveControlPoint(x: 0.5, y: 0.5),
            CurveControlPoint(x: 0.75, y: 0.75),
            CurveControlPoint(x: 1.0, y: 1.0)
        ]
    }
}

public struct HueCurveSet: Codable, Equatable, Sendable {
    /// 6-sector anchor points (Red, Yellow, Green, Cyan, Blue, Magenta) delta offsets
    public var hueVsHue: [Double]
    public var hueVsSaturation: [Double]
    public var hueVsLuminance: [Double]

    public init(
        hueVsHue: [Double] = [0, 0, 0, 0, 0, 0],
        hueVsSaturation: [Double] = [0, 0, 0, 0, 0, 0],
        hueVsLuminance: [Double] = [0, 0, 0, 0, 0, 0]
    ) {
        self.hueVsHue = hueVsHue
        self.hueVsSaturation = hueVsSaturation
        self.hueVsLuminance = hueVsLuminance
    }
}

public struct HSLQualifierConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var hueCenter: Double
    public var hueWidth: Double
    public var satMin: Double
    public var satMax: Double
    public var lumMin: Double
    public var lumMax: Double
    public var softness: Double
    public var targetSaturationShift: Double
    public var targetHueShift: Double
    public var targetLuminanceShift: Double

    public init(
        isEnabled: Bool = false,
        hueCenter: Double = 0.08,
        hueWidth: Double = 0.12,
        satMin: Double = 0.15,
        satMax: Double = 0.85,
        lumMin: Double = 0.15,
        lumMax: Double = 0.85,
        softness: Double = 0.08,
        targetSaturationShift: Double = 0,
        targetHueShift: Double = 0,
        targetLuminanceShift: Double = 0
    ) {
        self.isEnabled = isEnabled
        self.hueCenter = hueCenter
        self.hueWidth = hueWidth
        self.satMin = satMin
        self.satMax = satMax
        self.lumMin = lumMin
        self.lumMax = lumMax
        self.softness = softness
        self.targetSaturationShift = targetSaturationShift
        self.targetHueShift = targetHueShift
        self.targetLuminanceShift = targetLuminanceShift
    }
}

public struct LUTDescriptor: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var fileName: String
    public var dimension: Int
    public var intensity: Double

    public init(id: UUID = UUID(), name: String, fileName: String, dimension: Int = 33, intensity: Double = 1.0) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.dimension = dimension
        self.intensity = intensity
    }
}

public struct ColorGrade: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var inputColorSpace: ColorSpaceMode
    public var exposure: Double
    public var contrast: Double
    public var saturation: Double
    public var vibrance: Double
    public var temperature: Double
    public var tint: Double
    public var shadows: Double
    public var midtones: Double
    public var highlights: Double
    public var liftWheel: ColorWheelOffset
    public var gammaWheel: ColorWheelOffset
    public var gainWheel: ColorWheelOffset
    public var rgbCurves: RGBCurves
    public var hueCurves: HueCurveSet
    public var hslQualifier: HSLQualifierConfig
    public var skinToneProtection: Double
    public var skinToneHueShift: Double
    public var filmEmulation: FilmEmulationStock
    public var filmGrainAmount: Double
    public var activeLUT: LUTDescriptor?

    public init(
        isEnabled: Bool = true,
        inputColorSpace: ColorSpaceMode = .rec709,
        exposure: Double = 0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        vibrance: Double = 0,
        temperature: Double = 0,
        tint: Double = 0,
        shadows: Double = 0,
        midtones: Double = 0,
        highlights: Double = 0,
        liftWheel: ColorWheelOffset = .neutral,
        gammaWheel: ColorWheelOffset = .neutral,
        gainWheel: ColorWheelOffset = .neutral,
        rgbCurves: RGBCurves = RGBCurves(),
        hueCurves: HueCurveSet = HueCurveSet(),
        hslQualifier: HSLQualifierConfig = HSLQualifierConfig(),
        skinToneProtection: Double = 0,
        skinToneHueShift: Double = 0,
        filmEmulation: FilmEmulationStock = .none,
        filmGrainAmount: Double = 0,
        activeLUT: LUTDescriptor? = nil
    ) {
        self.isEnabled = isEnabled
        self.inputColorSpace = inputColorSpace
        self.exposure = exposure
        self.contrast = contrast
        self.saturation = saturation
        self.vibrance = vibrance
        self.temperature = temperature
        self.tint = tint
        self.shadows = shadows
        self.midtones = midtones
        self.highlights = highlights
        self.liftWheel = liftWheel
        self.gammaWheel = gammaWheel
        self.gainWheel = gainWheel
        self.rgbCurves = rgbCurves
        self.hueCurves = hueCurves
        self.hslQualifier = hslQualifier
        self.skinToneProtection = skinToneProtection
        self.skinToneHueShift = skinToneHueShift
        self.filmEmulation = filmEmulation
        self.filmGrainAmount = filmGrainAmount
        self.activeLUT = activeLUT
    }
}
