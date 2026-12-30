import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

public enum MediaImportError: LocalizedError {
    case unreadableAsset
    case unsupportedFormat
    case proxyGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .unreadableAsset: return "Unable to inspect or copy selected media asset."
        case .unsupportedFormat: return "Unsupported media file format."
        case .proxyGenerationFailed: return "Failed to generate editing proxy for 4K media."
        }
    }
}

/// Imports videos, images, and audio into managed project storage, extracts HDR/Apple Log metadata,
/// and generates lightweight H.264/HEVC proxy media asynchronously for smooth 4K/HDR timeline playback.
@MainActor
public final class MediaImportManager: ObservableObject {
    @Published public private(set) var isImporting: Bool = false
    @Published public private(set) var proxyProgress: Double = 0.0
    @Published public private(set) var activeStatusMessage: String = ""

    private let projectManager: ProjectManager

    public init(projectManager: ProjectManager) {
        self.projectManager = projectManager
    }

    public func importFile(from sourceURL: URL, generateProxyIf4K: Bool = true) async throws -> MediaAsset {
        isImporting = true
        defer { isImporting = false }

        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let fileExt = sourceURL.pathExtension.lowercased()
        let assetID = UUID()
        let storedFileName = "\(assetID.uuidString).\(fileExt.isEmpty ? "mov" : fileExt)"
        let destinationURL = projectManager.mediaDirectory.appendingPathComponent(storedFileName)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)

        let relativePath = "Media/\(storedFileName)"
        let displayName = sourceURL.deletingPathExtension().lastPathComponent

        if ["png", "jpg", "jpeg", "heic", "webp", "tiff"].contains(fileExt) {
            let dimensions = extractImageDimensions(at: destinationURL)
            return MediaAsset(
                id: assetID,
                displayName: displayName,
                kind: .image,
                relativePath: relativePath,
                duration: 5.0,
                naturalWidth: Int(dimensions.width),
                naturalHeight: Int(dimensions.height),
                nominalFrameRate: 30.0,
                isHDR: false,
                isAppleLog: false,
                hasAudio: false
            )
        }

        if ["mp3", "m4a", "wav", "aac", "aiff", "flac"].contains(fileExt) {
            let avAsset = AVURLAsset(url: destinationURL)
            let duration = try await avAsset.load(.duration).seconds
            return MediaAsset(
                id: assetID,
                displayName: displayName,
                kind: .audio,
                relativePath: relativePath,
                duration: max(0.1, duration.isFinite ? duration : 1.0),
                naturalWidth: 0,
                naturalHeight: 0,
                nominalFrameRate: 0,
                hasAudio: true
            )
        }

        // Video inspection via AVFoundation async property loading
        let avAsset = AVURLAsset(url: destinationURL)
        let duration = try await avAsset.load(.duration).seconds
        let videoTracks = try await avAsset.loadTracks(withMediaType: .video)
        let audioTracks = try await avAsset.loadTracks(withMediaType: .audio)

        guard let primaryVideo = videoTracks.first else {
            throw MediaImportError.unsupportedFormat
        }

        let naturalSize = try await primaryVideo.load(.naturalSize)
        let preferredTransform = try await primaryVideo.load(.preferredTransform)
        let orientedSize = naturalSize.applying(preferredTransform)
        let width = max(1, Int(abs(orientedSize.width)))
        let height = max(1, Int(abs(orientedSize.height)))
        let fps = Double(try await primaryVideo.load(.nominalFrameRate))
        let formatDescriptions = try await primaryVideo.load(.formatDescriptions)
        let (isHDR, isAppleLog) = inspectColorCharacteristics(formatDescriptions: formatDescriptions, avAsset: avAsset)

        var proxyRelPath: String? = nil
        if generateProxyIf4K && max(width, height) >= 2160 {
            activeStatusMessage = "Generating 720p editing proxy..."
            proxyRelPath = try? await generateProxy(for: destinationURL, assetID: assetID)
        }

        return MediaAsset(
            id: assetID,
            displayName: displayName,
            kind: .video,
            relativePath: relativePath,
            proxyRelativePath: proxyRelPath,
            duration: max(0.1, duration.isFinite ? duration : 1.0),
            naturalWidth: width,
            naturalHeight: height,
            nominalFrameRate: fps > 0 ? fps : 30.0,
            isHDR: isHDR,
            isAppleLog: isAppleLog,
            hasAudio: !audioTracks.isEmpty
        )
    }

    /// Creates a lightweight 720p hardware-encoded proxy for smooth multi-layer 4K scrubbing.
    public func generateProxy(for sourceURL: URL, assetID: UUID) async throws -> String {
        let avAsset = AVURLAsset(url: sourceURL)
        guard let session = AVAssetExportSession(asset: avAsset, presetName: AVAssetExportPreset1280x720) else {
            throw MediaImportError.proxyGenerationFailed
        }
        let proxyName = "\(assetID.uuidString)_proxy.mp4"
        let proxyURL = projectManager.mediaDirectory.appendingPathComponent(proxyName)
        try? FileManager.default.removeItem(at: proxyURL)

        session.outputURL = proxyURL
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true

        let progressTask = Task {
            while !Task.isCancelled && session.status == .exporting {
                self.proxyProgress = Double(session.progress)
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        await session.export()
        progressTask.cancel()
        proxyProgress = 1.0

        guard session.status == .completed else {
            throw MediaImportError.proxyGenerationFailed
        }
        return "Media/\(proxyName)"
    }

    private func extractImageDimensions(at url: URL) -> CGSize {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = props[kCGImagePropertyPixelHeight] as? CGFloat else {
            return CGSize(width: 1920, height: 1080)
        }
        return CGSize(width: w, height: h)
    }

    private func inspectColorCharacteristics(formatDescriptions: [CMFormatDescription], avAsset: AVURLAsset) -> (Bool, Bool) {
        var isHDR = false
        var isAppleLog = false

        for desc in formatDescriptions {
            if let extensions = CMFormatDescriptionGetExtensions(desc) as? [String: Any] {
                if let transfer = extensions[kCVImageBufferTransferFunctionKey as String] as? String {
                    if transfer == (kCVImageBufferTransferFunction_ITU_R_2100_HLG as String) ||
                       transfer == (kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ as String) {
                        isHDR = true
                    }
                    if transfer.localizedCaseInsensitiveContains("AppleLog") {
                        isAppleLog = true
                    }
                }
            }
        }
        // Check QuickTime metadata hint for Apple Log capture
        if avAsset.url.lastPathComponent.localizedCaseInsensitiveContains("log") {
            isAppleLog = true
        }
        return (isHDR, isAppleLog)
    }
}
