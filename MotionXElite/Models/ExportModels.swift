import Foundation
import AVFoundation

public enum ExportContainerFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case mp4
    case mov
    case m4aAudioOnly

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .mp4: return "mp4"
        case .mov: return "mov"
        case .m4aAudioOnly: return "m4a"
        }
    }

    public var avFileType: AVFileType {
        switch self {
        case .mp4: return .mp4
        case .mov: return .mov
        case .m4aAudioOnly: return .m4a
        }
    }
}

public enum ExportVideoCodec: String, Codable, CaseIterable, Identifiable, Sendable {
    case h264
    case hevc
    case proRes422
    case proRes422HQ

    public var id: String { rawValue }

    public var avCodecType: AVVideoCodecType {
        switch self {
        case .h264: return .h264
        case .hevc: return .hevc
        case .proRes422: return .proRes422
        case .proRes422HQ: return .proRes422HQ
        }
    }

    public var displayName: String {
        switch self {
        case .h264: return "H.264"
        case .hevc: return "HEVC / H.265"
        case .proRes422: return "Apple ProRes 422"
        case .proRes422HQ: return "Apple ProRes 422 HQ"
        }
    }
}

public enum ExportResolutionPreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case hd1080
    case qhd2k
    case uhd4k
    case custom

    public var id: String { rawValue }

    public var shortSidePixels: Int {
        switch self {
        case .hd1080: return 1080
        case .qhd2k: return 1440
        case .uhd4k: return 2160
        case .custom: return 1080
        }
    }

    public var displayName: String {
        switch self {
        case .hd1080: return "1080p Full HD"
        case .qhd2k: return "2K QHD"
        case .uhd4k: return "4K Ultra HD"
        case .custom: return "Custom"
        }
    }
}

public enum ExportFrameRate: Int, Codable, CaseIterable, Identifiable, Sendable {
    case fps24 = 24
    case fps25 = 25
    case fps30 = 30
    case fps50 = 50
    case fps60 = 60

    public var id: Int { rawValue }
    public var displayName: String { "\(rawValue) FPS" }
}

public struct ExportConfiguration: Codable, Equatable, Sendable {
    public var container: ExportContainerFormat
    public var codec: ExportVideoCodec
    public var resolution: ExportResolutionPreset
    public var customWidth: Int
    public var customHeight: Int
    public var frameRate: ExportFrameRate
    public var bitrateMbps: Double
    public var enableHDR: Bool
    public var includeAudio: Bool
    public var audioBitrateKbps: Int
    public var burnInSubtitles: Bool
    public var saveToPhotoLibrary: Bool
    public var allowBackgroundContinuation: Bool

    public init(
        container: ExportContainerFormat = .mp4,
        codec: ExportVideoCodec = .hevc,
        resolution: ExportResolutionPreset = .hd1080,
        customWidth: Int = 1920,
        customHeight: Int = 1080,
        frameRate: ExportFrameRate = .fps30,
        bitrateMbps: Double = 24.0,
        enableHDR: Bool = false,
        includeAudio: Bool = true,
        audioBitrateKbps: Int = 256,
        burnInSubtitles: Bool = true,
        saveToPhotoLibrary: Bool = true,
        allowBackgroundContinuation: Bool = true
    ) {
        self.container = container
        self.codec = codec
        self.resolution = resolution
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.frameRate = frameRate
        self.bitrateMbps = bitrateMbps
        self.enableHDR = enableHDR
        self.includeAudio = includeAudio
        self.audioBitrateKbps = audioBitrateKbps
        self.burnInSubtitles = burnInSubtitles
        self.saveToPhotoLibrary = saveToPhotoLibrary
        self.allowBackgroundContinuation = allowBackgroundContinuation
    }

    public func outputDimensions(for aspectRatio: AspectRatioPreset) -> CGSize {
        if resolution == .custom {
            // Ensure even dimensions for VideoToolbox hardware encoders
            let w = max(128, (customWidth / 2) * 2)
            let h = max(128, (customHeight / 2) * 2)
            return CGSize(width: w, height: h)
        }
        let base = aspectRatio.resolution(baseShortSide: resolution.shortSidePixels)
        let w = max(128, (Int(base.width) / 2) * 2)
        let h = max(128, (Int(base.height) / 2) * 2)
        return CGSize(width: w, height: h)
    }
}

public enum ExportJobState: Equatable, Sendable {
    case idle
    case preparing
    case rendering(progress: Double, currentFrame: Int, totalFrames: Int, estimatedRemainingSeconds: Double)
    case finalizing
    case completed(outputURL: URL, fileSizeBytes: Int64)
    case cancelled
    case failed(message: String)
}
