import Foundation
import AVFoundation
import VideoToolbox
import Photos
import UIKit

public enum ExportEngineError: LocalizedError {
    case invalidDimensions
    case cannotCreateWriter
    case cannotAddVideoInput
    case cannotAddAudioInput
    case cancelled
    case writingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidDimensions: return "Invalid export video dimensions."
        case .cannotCreateWriter: return "Failed to initialize AVAssetWriter."
        case .cannotAddVideoInput: return "Hardware encoder rejected video settings (check codec/container compatibility)."
        case .cannotAddAudioInput: return "Failed to configure AAC audio export track."
        case .cancelled: return "Export was cancelled by the user."
        case .writingFailed(let msg): return "Export failed: \(msg)"
        }
    }
}

/// Genuine hardware-accelerated AVFoundation + VideoToolbox export pipeline.
/// Renders every frame through `VideoCompositorEngine` (Metal VFX, Color Grading, 3D Studio,
/// Arabic CoreText titles & subtitles), mixes multi-track audio, tracks real frame progress & ETA,
/// supports cancellation, iOS background task continuation, and Photos Library saving.
/// Never simulates export progress.
@MainActor
public final class ExportEngine: ObservableObject {
    @Published public private(set) var state: ExportJobState = .idle

    private let compositor = VideoCompositorEngine()
    private var activeTask: Task<Void, Never>?
    private var isCancelledFlag = false
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    public init() {}

    public func cancelExport() {
        isCancelledFlag = true
        activeTask?.cancel()
        state = .cancelled
        endBackgroundTaskIfNeeded()
    }

    public func startExport(
        project: StudioProject,
        mediaURLResolver: @escaping @Sendable (MediaAsset, Bool) -> URL
    ) {
        cancelExport()
        isCancelledFlag = false
        state = .preparing

        if project.exportConfig.allowBackgroundContinuation {
            backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "MotionXEliteExport") { [weak self] in
                Task { @MainActor [weak self] in
                    self?.cancelExport()
                }
            }
        }

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outputURL: URL
                if project.exportConfig.container == .m4aAudioOnly {
                    outputURL = try await self.exportAudioOnly(project: project, mediaURLResolver: mediaURLResolver)
                } else {
                    outputURL = try await self.exportVideoAndAudio(project: project, mediaURLResolver: mediaURLResolver)
                }

                if self.isCancelledFlag || Task.isCancelled {
                    try? FileManager.default.removeItem(at: outputURL)
                    self.state = .cancelled
                    self.endBackgroundTaskIfNeeded()
                    return
                }

                if project.exportConfig.saveToPhotoLibrary && project.exportConfig.container != .m4aAudioOnly {
                    try? await self.saveVideoToPhotos(url: outputURL)
                }

                let attrs = try? FileManager.default.attributesOfItem(atPath: outputURL.path)
                let bytes = (attrs?[.size] as? Int64) ?? 0
                self.state = .completed(outputURL: outputURL, fileSizeBytes: bytes)
            } catch ExportEngineError.cancelled {
                self.state = .cancelled
            } catch {
                self.state = .failed(message: error.localizedDescription)
            }
            self.endBackgroundTaskIfNeeded()
        }
    }

    // MARK: - Full Video + Audio Hardware Export

    private func exportVideoAndAudio(
        project: StudioProject,
        mediaURLResolver: @escaping @Sendable (MediaAsset, Bool) -> URL
    ) async throws -> URL {
        let config = project.exportConfig
        let size = config.outputDimensions(for: project.aspectRatio)
        guard size.width >= 128, size.height >= 128 else { throw ExportEngineError.invalidDimensions }

        // ProRes requires MOV container; automatically enforce MOV if ProRes is selected
        let effectiveContainer: ExportContainerFormat = (config.codec == .proRes422 || config.codec == .proRes422HQ) ? .mov : config.container
        let fileName = "\(project.name.replacingOccurrences(of: "/", with: "_"))_\(Int(Date().timeIntervalSince1970)).\(effectiveContainer.fileExtension)"
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: outputURL)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: effectiveContainer.avFileType)

        var videoSettings: [String: Any] = [
            AVVideoCodecKey: config.codec.avCodecType,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ]

        if config.codec == .h264 || config.codec == .hevc {
            var compression: [String: Any] = [
                AVVideoAverageBitRateKey: Int(config.bitrateMbps * 1_000_000.0),
                AVVideoExpectedSourceFrameRateKey: config.frameRate.rawValue,
                AVVideoMaxKeyFrameIntervalKey: config.frameRate.rawValue * 2
            ]
            if config.codec == .hevc && config.enableHDR {
                compression[AVVideoProfileLevelKey] = kVTProfileLevel_HEVC_Main10_AutoLevel as String
            }
            videoSettings[AVVideoCompressionPropertiesKey] = compression
        }

        if config.enableHDR {
            videoSettings[AVVideoColorPropertiesKey] = [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
            ]
        }

        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(videoInput) else { throw ExportEngineError.cannotAddVideoInput }
        writer.add(videoInput)

        let pixelFormat: OSType = config.enableHDR
            ? kCVPixelFormatType_64RGBAHalf
            : kCVPixelFormatType_32BGRA

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: pixelFormat,
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height),
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
        )

        // Optional Multi-Track Audio Mixdown Track
        var audioReader: AVAssetReader?
        var audioReaderOutput: AVAssetReaderAudioMixOutput?
        var audioWriterInput: AVAssetWriterInput?

        if config.includeAudio,
           let (composition, audioMix) = try await buildAudioComposition(for: project, mediaURLResolver: mediaURLResolver) {
            let audioTracks = try await composition.loadTracks(withMediaType: .audio)
            if !audioTracks.isEmpty {
                let reader = try AVAssetReader(asset: composition)
                let readOutput = AVAssetReaderAudioMixOutput(audioTracks: audioTracks, audioSettings: [
                    AVFormatIDKey: kAudioFormatLinearPCM,
                    AVLinearPCMBitDepthKey: 16,
                    AVLinearPCMIsFloatKey: false,
                    AVLinearPCMIsBigEndianKey: false,
                    AVLinearPCMIsNonInterleaved: false
                ])
                readOutput.audioMix = audioMix
                if reader.canAdd(readOutput) {
                    reader.add(readOutput)
                    let aInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                        AVFormatIDKey: kAudioFormatMPEG4AAC,
                        AVSampleRateKey: 48_000,
                        AVNumberOfChannelsKey: 2,
                        AVEncoderBitRateKey: config.audioBitrateKbps * 1000
                    ])
                    aInput.expectsMediaDataInRealTime = false
                    if writer.canAdd(aInput) {
                        writer.add(aInput)
                        audioReader = reader
                        audioReaderOutput = readOutput
                        audioWriterInput = aInput
                    }
                }
            }
        }

        guard writer.startWriting() else {
            throw ExportEngineError.writingFailed(writer.error?.localizedDescription ?? "Unknown startWriting error")
        }
        writer.startSession(atSourceTime: .zero)
        audioReader?.startReading()

        let fps = Double(config.frameRate.rawValue)
        let duration = max(0.1, project.duration)
        let totalFrames = max(1, Int((duration * fps).rounded()))
        let startWallTime = Date()
        let renderCompositor = self.compositor

        // Export project frames cleanly off the MainActor while publishing real frame progress
        for frameIndex in 0..<totalFrames {
            if isCancelledFlag || Task.isCancelled {
                writer.cancelWriting()
                throw ExportEngineError.cancelled
            }

            while !videoInput.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 5_000_000)
                if isCancelledFlag || Task.isCancelled {
                    writer.cancelWriting()
                    throw ExportEngineError.cancelled
                }
            }

            let timestamp = Double(frameIndex) / fps
            let presentationTime = CMTime(value: CMTimeValue(frameIndex), timescale: CMTimeScale(config.frameRate.rawValue))

            guard let pool = adaptor.pixelBufferPool else {
                throw ExportEngineError.writingFailed("Pixel buffer pool unavailable.")
            }
            var rawBuffer: CVPixelBuffer?
            let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &rawBuffer)
            guard status == kCVReturnSuccess, let pixelBuffer = rawBuffer else {
                throw ExportEngineError.writingFailed("Failed to allocate CVPixelBuffer.")
            }

            await Task.detached(priority: .userInitiated) {
                renderCompositor.renderToPixelBuffer(
                    project: project,
                    at: timestamp,
                    outputSize: size,
                    targetBuffer: pixelBuffer,
                    mediaURLResolver: { asset, _ in mediaURLResolver(asset, false) }, // Always full-res media on export!
                    includeSubtitles: config.burnInSubtitles
                )
            }.value

            if !adaptor.append(pixelBuffer, withPresentationTime: presentationTime) {
                throw ExportEngineError.writingFailed(writer.error?.localizedDescription ?? "Failed appending video frame.")
            }

            let progress = Double(frameIndex + 1) / Double(totalFrames)
            let elapsed = Date().timeIntervalSince(startWallTime)
            let eta = progress > 0.01 ? max(0, (elapsed / progress) - elapsed) : 0
            self.state = .rendering(
                progress: progress,
                currentFrame: frameIndex + 1,
                totalFrames: totalFrames,
                estimatedRemainingSeconds: eta
            )
        }

        videoInput.markAsFinished()

        // Pump mixed audio samples into writer
        if let aInput = audioWriterInput, let aOutput = audioReaderOutput {
            while let sampleBuffer = aOutput.copyNextSampleBuffer() {
                if isCancelledFlag || Task.isCancelled {
                    writer.cancelWriting()
                    throw ExportEngineError.cancelled
                }
                while !aInput.isReadyForMoreMediaData {
                    try await Task.sleep(nanoseconds: 5_000_000)
                }
                aInput.append(sampleBuffer)
            }
            aInput.markAsFinished()
        }

        state = .finalizing
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }

        if writer.status != .completed {
            throw ExportEngineError.writingFailed(writer.error?.localizedDescription ?? "AssetWriter failed to finalize.")
        }
        return outputURL
    }

    // MARK: - Audio-Only Export (.m4a)

    private func exportAudioOnly(
        project: StudioProject,
        mediaURLResolver: @escaping @Sendable (MediaAsset, Bool) -> URL
    ) async throws -> URL {
        guard let (composition, audioMix) = try await buildAudioComposition(for: project, mediaURLResolver: mediaURLResolver),
              let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            throw ExportEngineError.cannotAddAudioInput
        }
        let fileName = "\(project.name.replacingOccurrences(of: "/", with: "_"))_audio.m4a"
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: outURL)

        session.outputURL = outURL
        session.outputFileType = .m4a
        session.audioMix = audioMix
        await session.export()

        guard session.status == .completed else {
            throw ExportEngineError.writingFailed(session.error?.localizedDescription ?? "Audio export failed.")
        }
        return outURL
    }

    // MARK: - Multi-Track Audio Composition Builder

    private func buildAudioComposition(
        for project: StudioProject,
        mediaURLResolver: @escaping @Sendable (MediaAsset, Bool) -> URL
    ) async throws -> (AVMutableComposition, AVMutableAudioMix)? {
        let composition = AVMutableComposition()
        var mixParams: [AVMutableAudioMixInputParameters] = []
        let hasSoloTrack = project.timeline.tracks.contains(where: \.isSolo)

        for track in project.timeline.tracks {
            if track.isMuted { continue }
            if hasSoloTrack && !track.isSolo { continue }

            for clip in track.clips {
                guard !clip.audioSettings.isMuted,
                      let assetID = clip.assetID,
                      let asset = project.mediaLibrary.first(where: { $0.id == assetID }),
                      asset.hasAudio else { continue }

                let url = mediaURLResolver(asset, false)
                let avAsset = AVURLAsset(url: url)
                let sourceAudioTracks = try await avAsset.loadTracks(withMediaType: .audio)
                guard let srcTrack = sourceAudioTracks.first,
                      let compTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                    continue
                }

                let srcRange = CMTimeRange(
                    start: CMTime(seconds: clip.sourceStart, preferredTimescale: 600),
                    duration: CMTime(seconds: clip.sourceDuration, preferredTimescale: 600)
                )
                let atTime = CMTime(seconds: clip.timelineStart, preferredTimescale: 600)
                try? compTrack.insertTimeRange(srcRange, of: srcTrack, at: atTime)

                if abs(clip.speed - 1.0) > 0.01 {
                    let insertedRange = CMTimeRange(start: atTime, duration: srcRange.duration)
                    compTrack.scaleTimeRange(insertedRange, toDuration: CMTime(seconds: clip.timelineDuration, preferredTimescale: 600))
                }

                let params = AVMutableAudioMixInputParameters(track: compTrack)
                let baseVol = Float(clip.audioSettings.volume * track.volume * project.masterAudioSettings.volume)
                params.setVolume(baseVol, at: atTime)

                if clip.audioSettings.fadeInDuration > 0.01 {
                    params.setVolumeRamp(
                        fromStartVolume: 0,
                        toEndVolume: baseVol,
                        timeRange: CMTimeRange(start: atTime, duration: CMTime(seconds: clip.audioSettings.fadeInDuration, preferredTimescale: 600))
                    )
                }
                if clip.audioSettings.fadeOutDuration > 0.01 {
                    let fadeOutStart = CMTime(seconds: max(clip.timelineStart, clip.timelineEnd - clip.audioSettings.fadeOutDuration), preferredTimescale: 600)
                    params.setVolumeRamp(
                        fromStartVolume: baseVol,
                        toEndVolume: 0,
                        timeRange: CMTimeRange(start: fadeOutStart, duration: CMTime(seconds: clip.audioSettings.fadeOutDuration, preferredTimescale: 600))
                    )
                }
                mixParams.append(params)
            }
        }

        guard !mixParams.isEmpty else { return nil }
        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = mixParams
        return (composition, audioMix)
    }

    private func saveVideoToPhotos(url: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }

    private func endBackgroundTaskIfNeeded() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }
}
