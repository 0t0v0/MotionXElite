import Foundation
import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import SwiftUI
import PhotosUI

public enum MediaImportError: LocalizedError {
    case unreadableAsset
    case unsupportedFormat
    case proxyGenerationFailed

    public var errorDescription: String? {
        switch self {
        case .unreadableAsset: return "Unable to read or copy the selected video/photo."
        case .unsupportedFormat: return "Unsupported media file format."
        case .proxyGenerationFailed: return "Failed to generate editing proxy for 4K media."
        }
    }
}

/// Safe `Transferable` wrapper for `PhotosPickerItem` that immediately copies the picked video
/// or photo out of Apple's ephemeral sandbox URL inside `receivingHandler` before iOS deletes it.
public struct PickedMediaFile: Transferable, Sendable {
    public let url: URL

    public static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "mov")
        }
        FileRepresentation(importedContentType: .mpeg4Movie) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "mp4")
        }
        FileRepresentation(importedContentType: .quickTimeMovie) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "mov")
        }
        FileRepresentation(importedContentType: .video) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "mp4")
        }
        FileRepresentation(importedContentType: .image) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "jpg")
        }
        FileRepresentation(importedContentType: .audio) { received in
            try Self.copyReceivedFile(received.file, fallbackExt: "m4a")
        }
    }

    private static func copyReceivedFile(_ source: URL, fallbackExt: String) throws -> PickedMediaFile {
        let ext = source.pathExtension.isEmpty ? fallbackExt : source.pathExtension.lowercased()
        let staged = FileManager.default.temporaryDirectory
            .appendingPathComponent("mxe_pick_\(UUID().uuidString).\(ext)")
        if FileManager.default.fileExists(atPath: staged.path) {
            try? FileManager.default.removeItem(at: staged)
        }
        try FileManager.default.copyItem(at: source, to: staged)
        return PickedMediaFile(url: staged)
    }
}

/// Imports videos, images, and audio from both iPhone Photos Library (`PhotosUI`) and Files app
/// into managed project storage, extracts HDR/Apple Log metadata, and generates 720p proxies
/// asynchronously in the background without blocking timeline editing.
@MainActor
public final class MediaImportManager: ObservableObject {
    @Published public private(set) var isImporting: Bool = false
    @Published public private(set) var proxyProgress: Double = 0.0
    @Published public private(set) var activeStatusMessage: String = ""

    private let projectManager: ProjectManager

    public init(projectManager: ProjectManager) {
        self.projectManager = projectManager
    }

    /// Synchronously copies a security-scoped URL from `.fileImporter` to a local temporary file
    /// before iOS revokes security-scoped access.
    public nonisolated static func stageSecurityScopedFile(from sourceURL: URL) throws -> URL {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let ext = sourceURL.pathExtension.isEmpty ? "mov" : sourceURL.pathExtension.lowercased()
        let stagedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mxe_file_\(UUID().uuidString).\(ext)")
        if FileManager.default.fileExists(atPath: stagedURL.path) {
            try? FileManager.default.removeItem(at: stagedURL)
        }

        var coordinatorError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: sourceURL, options: [], error: &coordinatorError) { coordinatedURL in
            do {
                try FileManager.default.copyItem(at: coordinatedURL, to: stagedURL)
            } catch {
                copyError = error
            }
        }
        if let err = copyError ?? coordinatorError {
            // Direct fallback copy if file coordinator is not needed (e.g., already local temp file)
            if !FileManager.default.fileExists(atPath: stagedURL.path) {
                try FileManager.default.copyItem(at: sourceURL, to: stagedURL)
            } else {
                throw err
            }
        }
        return stagedURL
    }

    /// Loads a `PhotosPickerItem` directly to disk via `PickedMediaFile` and imports it cleanly.
    public func importPhotosItem(_ item: PhotosPickerItem) async throws -> MediaAsset {
        isImporting = true
        activeStatusMessage = LocalizationManager.shared.localized("status.importingMedia")
        defer {
            isImporting = false
            activeStatusMessage = ""
        }

        if let picked = try await item.loadTransferable(type: PickedMediaFile.self) {
            defer { try? FileManager.default.removeItem(at: picked.url) }
            return try await importFile(from: picked.url, deleteSourceAfterCopy: false)
        }

        // Fallback for Photos items that expose raw Data (e.g., certain HEIC/PNG photos)
        if let imageData = try await item.loadTransferable(type: Data.self) {
            let tempImg = FileManager.default.temporaryDirectory
                .appendingPathComponent("mxe_photo_\(UUID().uuidString).jpg")
            try imageData.write(to: tempImg, options: [.atomic])
            defer { try? FileManager.default.removeItem(at: tempImg) }
            return try await importFile(from: tempImg, deleteSourceAfterCopy: false)
        }

        throw MediaImportError.unreadableAsset
    }

    public func importFile(from sourceURL: URL, deleteSourceAfterCopy: Bool = false) async throws -> MediaAsset {
        isImporting = true
        activeStatusMessage = LocalizationManager.shared.localized("status.importingMedia")
        defer {
            isImporting = false
            activeStatusMessage = ""
            if deleteSourceAfterCopy {
                try? FileManager.default.removeItem(at: sourceURL)
            }
        }

        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        try FileManager.default.createDirectory(at: projectManager.mediaDirectory, withIntermediateDirectories: true)

        let rawExt = sourceURL.pathExtension.lowercased()
        let fileExt = rawExt.isEmpty ? "mov" : rawExt
        let assetID = UUID()
        let storedFileName = "\(assetID.uuidString).\(fileExt)"
        let destinationURL = projectManager.mediaDirectory.appendingPathComponent(storedFileName)
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try? FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)

        let relativePath = "Media/\(storedFileName)"
        let rawName = sourceURL.deletingPathExtension().lastPathComponent
        let displayName = rawName.hasPrefix("mxe_pick_") || rawName.hasPrefix("mxe_file_")
            ? "Clip \(String(assetID.uuidString.prefix(4)))"
            : rawName

        if ["png", "jpg", "jpeg", "heic", "heif", "webp", "tiff", "gif"].contains(fileExt) {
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

        if ["mp3", "m4a", "wav", "aac", "aiff", "flac", "caf"].contains(fileExt) {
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

        return MediaAsset(
            id: assetID,
            displayName: displayName,
            kind: .video,
            relativePath: relativePath,
            proxyRelativePath: nil,
            duration: max(0.1, duration.isFinite ? duration : 1.0),
            naturalWidth: width,
            naturalHeight: height,
            nominalFrameRate: fps > 0 ? fps : 30.0,
            isHDR: isHDR,
            isAppleLog: isAppleLog,
            hasAudio: !audioTracks.isEmpty
        )
    }

    /// Creates a lightweight 720p hardware-encoded proxy asynchronously in the background.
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
        if avAsset.url.lastPathComponent.localizedCaseInsensitiveContains("log") {
            isAppleLog = true
        }
        return (isHDR, isAppleLog)
    }
}
