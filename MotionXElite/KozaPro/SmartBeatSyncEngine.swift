import Foundation
import AVFoundation
import Accelerate

/// Professional Smart Beat Sync Engine for KOZA PRO STUDIO.
/// Decodes audio tracks from both video and audio files via `AVAssetReader`,
/// performs vDSP-accelerated waveform extraction, onset flux beat detection,
/// octave-normalized BPM estimation, strong-beat & 4/4 downbeat classification,
/// timeline marker generation, and non-destructive beat-synchronized cutting.
@MainActor
public final class SmartBeatSyncEngine: ObservableObject {
    @Published public private(set) var isAnalyzing: Bool = false
    @Published public private(set) var progress: Double = 0.0
    @Published public private(set) var lastAnalysis: BeatAnalysisResult?

    public init() {}

    /// Extracts mono Float32 PCM from any video (.mov/.mp4) or audio (.m4a/.wav/.mp3) asset off the main thread.
    public func analyzeMedia(at url: URL, sensitivity: Double = 1.45) async throws -> BeatAnalysisResult {
        isAnalyzing = true
        progress = 0.1
        defer { isAnalyzing = false }

        let (samples, sampleRate) = try await Task.detached(priority: .userInitiated) {
            try Self.decodeMonoPCM(from: url)
        }.value

        progress = 0.65
        let result = await Task.detached(priority: .userInitiated) {
            Self.analyzePCM(samples: samples, sampleRate: sampleRate, sensitivity: sensitivity)
        }.value

        progress = 1.0
        lastAnalysis = result
        return result
    }

    // MARK: - Pure DSP Core (Background-Safe & Unit-Testable)

    public nonisolated static func decodeMonoPCM(from url: URL) throws -> ([Float], Double) {
        let asset = AVURLAsset(url: url)
        guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
            return ([], 44_100.0)
        }
        let reader = try AVAssetReader(asset: asset)
        let targetSampleRate = 22_050.0
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: targetSampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let trackOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        trackOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(trackOutput) else { return ([], targetSampleRate) }
        reader.add(trackOutput)
        reader.startReading()

        var pcm: [Float] = []
        // Cap at 10 minutes of mono 22.05kHz (~52 MB max) to keep iPhone memory footprint safe
        let maxSamples = Int(targetSampleRate * 600.0)

        while reader.status == .reading && pcm.count < maxSamples {
            guard let sampleBuffer = trackOutput.copyNextSampleBuffer(),
                  let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else {
                break
            }
            var length = 0
            var dataPointer: UnsafeMutablePointer<Int8>?
            let status = CMBlockBufferGetDataPointer(
                blockBuffer,
                atOffset: 0,
                lengthAtOffsetOut: nil,
                totalLengthOut: &length,
                dataPointerOut: &dataPointer
            )
            if status == kCMBlockBufferNoErr, let ptr = dataPointer, length > 0 {
                let floatCount = length / MemoryLayout<Float>.stride
                let floatPtr = ptr.withMemoryRebound(to: Float.self, capacity: floatCount) { $0 }
                pcm.append(contentsOf: UnsafeBufferPointer(start: floatPtr, count: floatCount))
            }
        }
        return (pcm, targetSampleRate)
    }

    public nonisolated static func analyzePCM(
        samples: [Float],
        sampleRate: Double,
        sensitivity: Double = 1.45,
        waveformBins: Int = 240
    ) -> BeatAnalysisResult {
        guard samples.count > 1024, sampleRate > 0 else {
            return BeatAnalysisResult(sensitivity: sensitivity)
        }

        let waveform = samples.withUnsafeBufferPointer { buf in
            AudioStudioEngine.computeRMSBins(samples: buf, binCount: waveformBins)
        }

        let hopSize = max(256, Int(sampleRate * 0.023)) // ~23ms analysis frame
        let frameCount = samples.count / hopSize
        guard frameCount > 4 else {
            return BeatAnalysisResult(waveform: waveform, sensitivity: sensitivity)
        }

        var energies = [Float](repeating: 0, count: frameCount)
        samples.withUnsafeBufferPointer { buf in
            for i in 0..<frameCount {
                var rms: Float = 0
                vDSP_rmsqv(buf.baseAddress!.advanced(by: i * hopSize), 1, &rms, vDSP_Length(hopSize))
                energies[i] = rms * rms
            }
        }

        // Half-wave rectified energy flux highlights percussive attacks (kick/snare transients)
        var flux = [Float](repeating: 0, count: frameCount)
        for i in 1..<frameCount {
            flux[i] = max(0, energies[i] - energies[i - 1])
        }

        let clampedSens = max(1.05, min(2.6, sensitivity))
        let localWindow = 20
        let minBeatGapSec = 0.24
        var lastBeatTime = -1.0
        var rawBeats: [(time: Double, strength: Double)] = []

        for i in 1..<(frameCount - 1) {
            let lo = max(0, i - localWindow)
            let hi = min(frameCount - 1, i + localWindow)
            let localMean = flux[lo...hi].reduce(0, +) / Float(hi - lo + 1)
            let val = flux[i]
            let isPeak = val > flux[i - 1] && val >= flux[i + 1]
            let timeSec = Double(i * hopSize) / sampleRate

            if isPeak && val > localMean * Float(clampedSens) && val > 0.00025 && (timeSec - lastBeatTime) >= minBeatGapSec {
                let ratio = Double(val / max(0.0001, localMean * 3.5))
                rawBeats.append((time: timeSec, strength: min(1.0, max(0.15, ratio))))
                lastBeatTime = timeSec
            }
        }

        // Estimate BPM from inter-onset interval (IOI) histogram normalized into [65...195] BPM
        let bpm = estimateBPM(fromBeatTimes: rawBeats.map(\.time))

        // Identify strong beats (top 40% energy) and phase-aligned 4/4 downbeats
        let sortedStrengths = rawBeats.map(\.strength).sorted()
        let strongThreshold = sortedStrengths.isEmpty ? 0.65 : sortedStrengths[Int(Double(sortedStrengths.count - 1) * 0.60)]

        // Find best bar phase (0..3) with highest summed onset energy
        var bestPhase = 0
        var bestPhaseEnergy = -1.0
        for phase in 0..<4 {
            var sum = 0.0
            for (idx, b) in rawBeats.enumerated() where idx % 4 == phase {
                sum += b.strength
            }
            if sum > bestPhaseEnergy {
                bestPhaseEnergy = sum
                bestPhase = phase
            }
        }

        var markers: [BeatMarker] = []
        var strongIndices: [Int] = []
        var downbeatIndices: [Int] = []

        for (idx, item) in rawBeats.enumerated() {
            let isDownbeat = (idx % 4 == bestPhase)
            let isStrong = isDownbeat || item.strength >= strongThreshold
            if isDownbeat { downbeatIndices.append(idx) }
            if isStrong { strongIndices.append(idx) }
            markers.append(BeatMarker(time: item.time, strength: item.strength, isDownbeat: isDownbeat))
        }

        return BeatAnalysisResult(
            bpm: bpm,
            beats: markers,
            strongBeatIndices: strongIndices,
            downbeatIndices: downbeatIndices,
            waveform: waveform,
            sensitivity: clampedSens
        )
    }

    public nonisolated static func estimateBPM(fromBeatTimes times: [Double]) -> Double {
        guard times.count >= 2 else { return 0.0 }
        var buckets: [Int: Int] = [:]
        for i in 1..<times.count {
            let dt = times[i] - times[i - 1]
            guard dt >= 0.18 && dt <= 2.2 else { continue }
            var candidateBPM = 60.0 / dt
            while candidateBPM < 65.0 { candidateBPM *= 2.0 }
            while candidateBPM > 195.0 { candidateBPM *= 0.5 }
            let roundedBin = Int(candidateBPM.rounded())
            for neighbor in (roundedBin - 1)...(roundedBin + 1) {
                buckets[neighbor, default: 0] += (neighbor == roundedBin ? 2 : 1)
            }
        }
        guard let best = buckets.max(by: { $0.value < $1.value })?.key else {
            return 120.0
        }
        return Double(best)
    }

    // MARK: - Timeline Marker Generation & Beat-Synchronized Editing

    public nonisolated static func generateTimelineMarkers(from result: BeatAnalysisResult) -> [TimelineMarker] {
        let strongSet = Set(result.strongBeatIndices)
        return result.beats.enumerated().map { idx, beat in
            let kind: TimelineMarkerKind
            let label: String
            if beat.isDownbeat {
                kind = .downbeat
                label = "Bar \((idx / 4) + 1)"
            } else if strongSet.contains(idx) {
                kind = .strongBeat
                label = "Hit \(idx + 1)"
            } else {
                kind = .beat
                label = "Beat \(idx + 1)"
            }
            return TimelineMarker(time: beat.time, kind: kind, label: label, strength: beat.strength)
        }
    }

    /// Selects target beat timestamps filtered by granularity (every beat, strong beats, or downbeats).
    public nonisolated static func filteredBeatTimes(
        from markers: [TimelineMarker],
        granularity: BeatSyncGranularity
    ) -> [Double] {
        let filtered = markers.filter { marker in
            switch granularity {
            case .everyBeat:
                return marker.kind == .beat || marker.kind == .strongBeat || marker.kind == .downbeat
            case .strongBeatsOnly:
                return marker.kind == .strongBeat || marker.kind == .downbeat
            case .downbeatsOnly:
                return marker.kind == .downbeat
            }
        }
        return filtered.map(\.time).sorted()
    }

    /// Splits a single clip automatically on all selected beat timestamps inside its range.
    @discardableResult
    public nonisolated static func splitClipOnBeats(
        clipID: UUID,
        beatTimes: [Double],
        in timeline: inout Timeline
    ) -> Int {
        guard let original = TimelineEngine.clip(byID: clipID, in: timeline) else { return 0 }
        let interiorTimes = beatTimes
            .filter { $0 > (original.timelineStart + 0.15) && $0 < (original.timelineEnd - 0.15) }
            .sorted()
        guard !interiorTimes.isEmpty else { return 0 }

        var currentID = clipID
        var splits = 0
        for cutTime in interiorTimes {
            if let (_, rightClip) = TimelineEngine.splitClip(clipID: currentID, at: cutTime, in: &timeline) {
                currentID = rightClip.id
                splits += 1
            }
        }
        return splits
    }

    /// Synchronizes all clips on the primary video track sequentially to beat intervals (editable & non-destructive).
    @discardableResult
    public nonisolated static func synchronizeVideoTrackClipsToBeats(
        beatTimes: [Double],
        in timeline: inout Timeline
    ) -> Int {
        guard beatTimes.count >= 2,
              let trackIdx = timeline.tracks.firstIndex(where: { $0.type == .video && !$0.isLocked }) else {
            return 0
        }
        var clips = timeline.tracks[trackIdx].clips.sorted { $0.timelineStart < $1.timelineStart }
        guard !clips.isEmpty else { return 0 }

        var synced = 0
        for idx in clips.indices {
            let beatStart = idx < beatTimes.count ? beatTimes[idx] : (clips[max(0, idx - 1)].timelineEnd)
            let beatEnd = (idx + 1) < beatTimes.count ? beatTimes[idx + 1] : (beatStart + clips[idx].timelineDuration)
            let targetDuration = max(0.2, beatEnd - beatStart)

            clips[idx].timelineStart = beatStart
            let neededSource = targetDuration * max(0.05, clips[idx].speed)
            clips[idx].sourceDuration = min(max(0.2, neededSource), max(clips[idx].sourceDuration, neededSource))
            synced += 1
        }
        timeline.tracks[trackIdx].clips = clips
        return synced
    }
}
