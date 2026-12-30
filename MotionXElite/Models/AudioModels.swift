import Foundation

public struct EQBand: Identifiable, Codable, Equatable, Sendable {
    public var id: Int
    public var frequencyHz: Double
    public var gainDB: Double
    public var qFactor: Double

    public init(id: Int, frequencyHz: Double, gainDB: Double = 0.0, qFactor: Double = 1.0) {
        self.id = id
        self.frequencyHz = frequencyHz
        self.gainDB = gainDB
        self.qFactor = qFactor
    }

    public static let default10Band: [EQBand] = [
        EQBand(id: 0, frequencyHz: 32),
        EQBand(id: 1, frequencyHz: 64),
        EQBand(id: 2, frequencyHz: 125),
        EQBand(id: 3, frequencyHz: 250),
        EQBand(id: 4, frequencyHz: 500),
        EQBand(id: 5, frequencyHz: 1000),
        EQBand(id: 6, frequencyHz: 2000),
        EQBand(id: 7, frequencyHz: 4000),
        EQBand(id: 8, frequencyHz: 8000),
        EQBand(id: 9, frequencyHz: 16000)
    ]
}

public struct CompressorConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var thresholdDB: Double
    public var ratio: Double
    public var attackMs: Double
    public var releaseMs: Double
    public var makeupGainDB: Double

    public init(
        isEnabled: Bool = false,
        thresholdDB: Double = -18.0,
        ratio: Double = 4.0,
        attackMs: Double = 10.0,
        releaseMs: Double = 120.0,
        makeupGainDB: Double = 2.0
    ) {
        self.isEnabled = isEnabled
        self.thresholdDB = thresholdDB
        self.ratio = ratio
        self.attackMs = attackMs
        self.releaseMs = releaseMs
        self.makeupGainDB = makeupGainDB
    }
}

public struct LimiterConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var ceilingDB: Double
    public var releaseMs: Double

    public init(isEnabled: Bool = true, ceilingDB: Double = -1.0, releaseMs: Double = 50.0) {
        self.isEnabled = isEnabled
        self.ceilingDB = ceilingDB
        self.releaseMs = releaseMs
    }
}

public struct ReverbConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var wetDryMix: Double
    public var roomSize: Double
    public var damping: Double

    public init(isEnabled: Bool = false, wetDryMix: Double = 25.0, roomSize: Double = 0.5, damping: Double = 0.4) {
        self.isEnabled = isEnabled
        self.wetDryMix = wetDryMix
        self.roomSize = roomSize
        self.damping = damping
    }
}

public struct EchoConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var delaySeconds: Double
    public var feedback: Double
    public var wetDryMix: Double

    public init(isEnabled: Bool = false, delaySeconds: Double = 0.28, feedback: Double = 35.0, wetDryMix: Double = 25.0) {
        self.isEnabled = isEnabled
        self.delaySeconds = delaySeconds
        self.feedback = feedback
        self.wetDryMix = wetDryMix
    }
}

public struct AudioDuckingConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var duckAmountDB: Double
    public var thresholdDB: Double
    public var fadeDuration: Double

    public init(isEnabled: Bool = false, duckAmountDB: Double = -12.0, thresholdDB: Double = -26.0, fadeDuration: Double = 0.25) {
        self.isEnabled = isEnabled
        self.duckAmountDB = duckAmountDB
        self.thresholdDB = thresholdDB
        self.fadeDuration = fadeDuration
    }
}

public struct AudioClipSettings: Codable, Equatable, Sendable {
    public var volume: Double
    public var pan: Double
    public var isMuted: Bool
    public var fadeInDuration: Double
    public var fadeOutDuration: Double
    public var volumeAutomation: [Keyframe]
    public var eqEnabled: Bool
    public var eqBands: [EQBand]
    public var compressor: CompressorConfig
    public var limiter: LimiterConfig
    public var reverb: ReverbConfig
    public var echo: EchoConfig
    public var noiseReductionAmount: Double
    public var voiceIsolationEnabled: Bool
    public var ducking: AudioDuckingConfig

    public init(
        volume: Double = 1.0,
        pan: Double = 0.0,
        isMuted: Bool = false,
        fadeInDuration: Double = 0.0,
        fadeOutDuration: Double = 0.0,
        volumeAutomation: [Keyframe] = [],
        eqEnabled: Bool = false,
        eqBands: [EQBand] = EQBand.default10Band,
        compressor: CompressorConfig = CompressorConfig(),
        limiter: LimiterConfig = LimiterConfig(),
        reverb: ReverbConfig = ReverbConfig(),
        echo: EchoConfig = EchoConfig(),
        noiseReductionAmount: Double = 0.0,
        voiceIsolationEnabled: Bool = false,
        ducking: AudioDuckingConfig = AudioDuckingConfig()
    ) {
        self.volume = volume
        self.pan = pan
        self.isMuted = isMuted
        self.fadeInDuration = fadeInDuration
        self.fadeOutDuration = fadeOutDuration
        self.volumeAutomation = volumeAutomation
        self.eqEnabled = eqEnabled
        self.eqBands = eqBands
        self.compressor = compressor
        self.limiter = limiter
        self.reverb = reverb
        self.echo = echo
        self.noiseReductionAmount = noiseReductionAmount
        self.voiceIsolationEnabled = voiceIsolationEnabled
        self.ducking = ducking
    }
}

public struct BeatMarker: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var time: Double
    public var strength: Double
    public var isDownbeat: Bool

    public init(id: UUID = UUID(), time: Double, strength: Double = 1.0, isDownbeat: Bool = false) {
        self.id = id
        self.time = time
        self.strength = strength
        self.isDownbeat = isDownbeat
    }
}
