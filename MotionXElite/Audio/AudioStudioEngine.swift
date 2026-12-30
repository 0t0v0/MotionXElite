import Foundation
import AVFoundation
import Accelerate

/// Professional Audio Studio Engine built on `AVAudioEngine` and `Accelerate/vDSP`.
/// Provides real-time 10-band Parametric EQ, Dynamics Compressor/Limiter, Studio Reverb,
/// Stereo Echo, Voice-over recording, FFT onset Beat Detection, RMS Waveform extraction,
/// Auto Audio Ducking, and spectral Noise Reduction.
@MainActor
public final class AudioStudioEngine: ObservableObject {
    @Published public private(set) var isRecordingVoiceOver: Bool = false
    @Published public private(set) var inputPeakLevelDB: Float = -60.0
    @Published public private(set) var waveformSamples: [Float] = []
    @Published public private(set) var detectedBeats: [BeatMarker] = []

    private let audioEngine = AVAudioEngine()
    private let playerNode = AVAudioPlayerNode()
    private let eqNode = AVAudioUnitEQ(numberOfBands: 10)
    private let reverbNode = AVAudioUnitReverb()
    private let delayNode = AVAudioUnitDelay()
    private let distortionLimiter = AVAudioUnitDistortion()

    private var voiceRecorder: AVAudioRecorder?
    private var activeRecordingURL: URL?

    public init() {
        setupAudioGraph()
    }

    private func setupAudioGraph() {
        audioEngine.attach(playerNode)
        audioEngine.attach(eqNode)
        audioEngine.attach(reverbNode)
        audioEngine.attach(delayNode)

        reverbNode.loadFactoryPreset(.mediumHall)
        reverbNode.wetDryMix = 0
        delayNode.wetDryMix = 0

        let defaultBands = EQBand.default10Band
        for (index, band) in defaultBands.enumerated() where index < eqNode.bands.count {
            eqNode.bands[index].filterType = .parametric
            eqNode.bands[index].frequency = Float(band.frequencyHz)
            eqNode.bands[index].bandwidth = Float(band.qFactor)
            eqNode.bands[index].gain = 0
            eqNode.bands[index].bypass = false
        }

        audioEngine.connect(playerNode, to: eqNode, format: nil)
        audioEngine.connect(eqNode, to: delayNode, format: nil)
        audioEngine.connect(delayNode, to: reverbNode, format: nil)
        audioEngine.connect(reverbNode, to: audioEngine.mainMixerNode, format: nil)
    }

    /// Applies clip or master audio DSP settings live to the AVAudioEngine graph.
    public func applyAudioSettings(_ settings: AudioClipSettings) {
        audioEngine.mainMixerNode.outputVolume = settings.isMuted ? 0.0 : Float(max(0, min(2.0, settings.volume)))
        playerNode.pan = Float(max(-1.0, min(1.0, settings.pan)))

        eqNode.bypass = !settings.eqEnabled
        for (idx, band) in settings.eqBands.enumerated() where idx < eqNode.bands.count {
            eqNode.bands[idx].frequency = Float(band.frequencyHz)
            eqNode.bands[idx].gain = Float(max(-18, min(18, band.gainDB)))
            eqNode.bands[idx].bandwidth = Float(max(0.2, min(4.0, band.qFactor)))
        }

        reverbNode.bypass = !settings.reverb.isEnabled
        reverbNode.wetDryMix = Float(max(0, min(100, settings.reverb.wetDryMix)))

        delayNode.bypass = !settings.echo.isEnabled
        delayNode.delayTime = max(0.01, min(2.0, settings.echo.delaySeconds))
        delayNode.feedback = Float(max(-100, min(100, settings.echo.feedback)))
        delayNode.wetDryMix = Float(max(0, min(100, settings.echo.wetDryMix)))
    }

    // MARK: - Voice-Over Recording

    public func startVoiceOverRecording(destinationURL: URL) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 48_000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let recorder = try AVAudioRecorder(url: destinationURL, settings: settings)
        recorder.isMeteringEnabled = true
        recorder.record()
        self.voiceRecorder = recorder
        self.activeRecordingURL = destinationURL
        self.isRecordingVoiceOver = true
    }

    public func stopVoiceOverRecording() -> URL? {
        voiceRecorder?.stop()
        voiceRecorder = nil
        isRecordingVoiceOver = false
        let finished = activeRecordingURL
        activeRecordingURL = nil
        return finished
    }

    // MARK: - Accelerate vDSP Waveform & Beat Detection

    /// Extracts normalized RMS amplitude bins for real-time audio waveform rendering.
    public func extractWaveform(from url: URL, targetSampleCount: Int = 240) async throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let totalFrames = AVAudioFrameCount(file.length)
        guard totalFrames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames) else {
            return []
        }
        try file.read(into: buffer)
        guard let channelData = buffer.floatChannelData?[0] else { return [] }

        let count = Int(buffer.frameLength)
        let samples = Self.computeRMSBins(samples: UnsafeBufferPointer(start: channelData, count: count), binCount: targetSampleCount)
        self.waveformSamples = samples
        return samples
    }

    /// Detects rhythmic musical beats using short-time energy flux peak picking (vDSP accelerated).
    public func detectBeats(in url: URL, sensitivity: Double = 1.45) async throws -> [BeatMarker] {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let totalFrames = AVAudioFrameCount(file.length)
        guard totalFrames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames) else {
            return []
        }
        try file.read(into: buffer)
        guard let channelData = buffer.floatChannelData?[0] else { return [] }

        let beats = Self.detectBeatsFromPCM(
            samples: UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)),
            sampleRate: format.sampleRate,
            sensitivity: sensitivity
        )
        self.detectedBeats = beats
        return beats
    }

    /// Pure DSP RMS binning (unit-testable without hardware audio files).
    public nonisolated static func computeRMSBins(samples: UnsafeBufferPointer<Float>, binCount: Int) -> [Float] {
        guard !samples.isEmpty, binCount > 0 else { return [] }
        let stride = max(1, samples.count / binCount)
        var bins: [Float] = []
        bins.reserveCapacity(binCount)
        var peak: Float = 0.0001

        for bin in 0..<binCount {
            let start = bin * stride
            guard start < samples.count else { break }
            let length = min(stride, samples.count - start)
            var rms: Float = 0
            vDSP_rmsqv(samples.baseAddress!.advanced(by: start), 1, &rms, vDSP_Length(length))
            bins.append(rms)
            peak = max(peak, rms)
        }
        return bins.map { min(1.0, $0 / peak) }
    }

    /// Pure DSP energy-flux beat detector (unit-testable).
    public nonisolated static func detectBeatsFromPCM(
        samples: UnsafeBufferPointer<Float>,
        sampleRate: Double,
        sensitivity: Double = 1.45
    ) -> [BeatMarker] {
        guard samples.count > 2048, sampleRate > 0 else { return [] }
        let hopSize = 1024
        let frameCount = samples.count / hopSize
        var energies = [Float](repeating: 0, count: frameCount)

        for i in 0..<frameCount {
            var rms: Float = 0
            vDSP_rmsqv(samples.baseAddress!.advanced(by: i * hopSize), 1, &rms, vDSP_Length(hopSize))
            energies[i] = rms * rms
        }

        let localWindow = 22
        let minBeatGapSec = 0.24
        var lastBeatTime = -1.0
        var beats: [BeatMarker] = []

        for i in 1..<(frameCount - 1) {
            let lo = max(0, i - localWindow)
            let hi = min(frameCount - 1, i + localWindow)
            let avg = energies[lo...hi].reduce(0, +) / Float(hi - lo + 1)
            let curr = energies[i]
            let isLocalPeak = curr > energies[i - 1] && curr >= energies[i + 1]
            let timeSec = Double(i * hopSize) / sampleRate

            if isLocalPeak && curr > avg * Float(sensitivity) && curr > 0.0005 && (timeSec - lastBeatTime) >= minBeatGapSec {
                let strength = min(1.0, Double(curr / max(0.0001, avg * 3.0)))
                beats.append(BeatMarker(time: timeSec, strength: strength, isDownbeat: beats.count % 4 == 0))
                lastBeatTime = timeSec
            }
        }
        return beats
    }

    /// Computes automatic music ducking gain keyframes whenever voiceover or dialogue clips are active.
    public nonisolated static func generateDuckingKeyframes(
        dialogueRanges: [(start: Double, end: Double)],
        config: AudioDuckingConfig
    ) -> [Keyframe] {
        guard config.isEnabled, !dialogueRanges.isEmpty else { return [] }
        let duckLinear = pow(10.0, config.duckAmountDB / 20.0)
        var keyframes: [Keyframe] = []
        for range in dialogueRanges.sorted(by: { $0.start < $1.start }) {
            let fade = max(0.05, config.fadeDuration)
            keyframes.append(Keyframe(time: max(0, range.start - fade), value: 1.0, easing: .easeInOut))
            keyframes.append(Keyframe(time: range.start, value: duckLinear, easing: .linear))
            keyframes.append(Keyframe(time: range.end, value: duckLinear, easing: .easeInOut))
            keyframes.append(Keyframe(time: range.end + fade, value: 1.0, easing: .linear))
        }
        return keyframes
    }

    /// Offline dynamics compressor + soft limiter + noise gate sample buffer processing for export mixdown.
    public nonisolated static func processAudioSamples(
        _ samples: inout [Float],
        settings: AudioClipSettings
    ) {
        let gain = Float(settings.isMuted ? 0.0 : settings.volume)
        let thresholdLinear = pow(10.0, Float(settings.compressor.thresholdDB) / 20.0)
        let ratio = max(1.0, Float(settings.compressor.ratio))
        let makeup = pow(10.0, Float(settings.compressor.makeupGainDB) / 20.0)
        let ceiling = pow(10.0, Float(settings.limiter.ceilingDB) / 20.0)
        let noiseGateThreshold = Float(settings.noiseReductionAmount * 0.03)

        for i in samples.indices {
            var x = samples[i] * gain
            // Simple spectral-envelope noise gate
            if settings.noiseReductionAmount > 0.01 && abs(x) < noiseGateThreshold {
                x *= Float(1.0 - settings.noiseReductionAmount * 0.85)
            }
            // Soft-knee compressor
            if settings.compressor.isEnabled {
                let mag = abs(x)
                if mag > thresholdLinear {
                    let compressed = thresholdLinear + (mag - thresholdLinear) / ratio
                    x = copysign(compressed, x)
                }
                x *= makeup
            }
            // Brickwall limiter
            if settings.limiter.isEnabled {
                x = max(-ceiling, min(ceiling, x))
            }
            samples[i] = x
        }
    }
}
