import SwiftUI

/// Workspace 6: Professional Audio Studio — Multi-track mixer, real-time 10-band EQ,
/// Compressor/Limiter, Reverb/Echo, Noise Reduction, Voice Isolation, Auto Audio Ducking,
/// vDSP Beat Detection & Waveform Visualization, and Live Voice-Over Recording.
public struct AudioStudioWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Waveform & Beat Sync Monitor
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(localization.localized("audio.mixer"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(StudioTheme.gold)
                        Spacer()
                        Button(localization.localized("audio.beatDetect")) {
                            runBeatDetection()
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(StudioTheme.gold)
                        .clipShape(Capsule())
                    }

                    WaveformView(
                        samples: coordinator.audioEngine.waveformSamples,
                        beats: coordinator.project.beatMarkers,
                        duration: coordinator.project.duration
                    )
                }
                .studioCard()

                // Voice-Over Recording Studio
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(localization.localized("audio.voiceover"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.white)
                        Text(coordinator.audioEngine.isRecordingVoiceOver ? "Recording 48kHz AAC..." : "48 kHz Studio Voice Track")
                            .font(.caption2)
                            .foregroundColor(StudioTheme.textSecondary)
                    }
                    Spacer()
                    Button {
                        toggleVoiceOver()
                    } label: {
                        Label(
                            coordinator.audioEngine.isRecordingVoiceOver ? localization.localized("action.stop") : localization.localized("action.record"),
                            systemImage: coordinator.audioEngine.isRecordingVoiceOver ? "stop.circle.fill" : "mic.circle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(coordinator.audioEngine.isRecordingVoiceOver ? StudioTheme.danger : StudioTheme.emerald)
                        .clipShape(Capsule())
                    }
                }
                .studioCard()

                // 10-Band Parametric Equalizer
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(localization.localized("audio.eq"), isOn: masterAudioBinding(\.eqEnabled))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                        .tint(StudioTheme.gold)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(coordinator.project.masterAudioSettings.eqBands.indices, id: \.self) { idx in
                                let band = coordinator.project.masterAudioSettings.eqBands[idx]
                                VStack(spacing: 4) {
                                    Text(String(format: "%+.0f", band.gainDB))
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(StudioTheme.gold)
                                    Slider(value: Binding(
                                        get: { coordinator.project.masterAudioSettings.eqBands[idx].gainDB },
                                        set: { val in
                                            coordinator.commitEdit(actionName: "EQ Band") {
                                                $0.masterAudioSettings.eqBands[idx].gainDB = val
                                            }
                                            coordinator.audioEngine.applyAudioSettings(coordinator.project.masterAudioSettings)
                                        }
                                    ), in: -12...12)
                                    .frame(width: 90)
                                    .rotationEffect(.degrees(-90))
                                    .frame(width: 34, height: 96)
                                    .tint(StudioTheme.gold)
                                    Text(band.frequencyHz >= 1000 ? "\(Int(band.frequencyHz / 1000))k" : "\(Int(band.frequencyHz))")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundColor(StudioTheme.textSecondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .studioCard()

                // Dynamics, Reverb, Echo, Noise Reduction & Ducking
                VStack(alignment: .leading, spacing: 10) {
                    Text(localization.localized("audio.dynamics"))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(StudioTheme.gold)

                    Toggle("Compressor", isOn: masterAudioBinding(\.compressor.isEnabled)).font(.caption).tint(StudioTheme.gold)
                    Toggle("Brickwall Limiter (-1dB)", isOn: masterAudioBinding(\.limiter.isEnabled)).font(.caption).tint(StudioTheme.gold)
                    Toggle("Studio Reverb", isOn: masterAudioBinding(\.reverb.isEnabled)).font(.caption).tint(StudioTheme.gold)
                    Toggle("Stereo Echo", isOn: masterAudioBinding(\.echo.isEnabled)).font(.caption).tint(StudioTheme.gold)
                    Toggle(localization.localized("audio.voiceIsolation"), isOn: masterAudioBinding(\.voiceIsolationEnabled)).font(.caption).tint(StudioTheme.emerald)
                    Toggle(localization.localized("audio.ducking"), isOn: masterAudioBinding(\.ducking.isEnabled)).font(.caption).tint(StudioTheme.gold)

                    HStack {
                        Text(localization.localized("audio.noiseReduction"))
                            .font(.caption)
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(value: masterAudioBinding(\.noiseReductionAmount), in: 0...1)
                            .tint(StudioTheme.gold)
                    }
                    HStack {
                        Text("Master Volume")
                            .font(.caption)
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(value: masterAudioBinding(\.volume), in: 0...2.0)
                            .tint(StudioTheme.gold)
                    }
                }
                .studioCard()
            }
            .padding(12)
        }
    }

    private func masterAudioBinding<T>(_ keyPath: WritableKeyPath<AudioClipSettings, T>) -> Binding<T> {
        Binding(
            get: { coordinator.project.masterAudioSettings[keyPath: keyPath] },
            set: { val in
                coordinator.commitEdit(actionName: "Audio DSP") {
                    $0.masterAudioSettings[keyPath: keyPath] = val
                }
                coordinator.audioEngine.applyAudioSettings(coordinator.project.masterAudioSettings)
            }
        )
    }

    private func toggleVoiceOver() {
        if coordinator.audioEngine.isRecordingVoiceOver {
            if let recordedURL = coordinator.audioEngine.stopVoiceOverRecording() {
                coordinator.importMediaURL(recordedURL)
                coordinator.showToast("Voice-over added to timeline")
            }
        } else {
            let fileURL = coordinator.projectManager.mediaDirectory.appendingPathComponent("VO_\(Int(Date().timeIntervalSince1970)).m4a")
            do {
                try coordinator.audioEngine.startVoiceOverRecording(destinationURL: fileURL)
            } catch {
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    private func runBeatDetection() {
        guard let asset = coordinator.project.mediaLibrary.first(where: \.hasAudio) else {
            coordinator.showToast(localization.localized("error.noMedia"))
            return
        }
        let url = coordinator.projectManager.mediaURL(for: asset)
        Task {
            if let beats = try? await coordinator.audioEngine.detectBeats(in: url) {
                coordinator.commitEdit(actionName: "Detect Beats") { $0.beatMarkers = beats }
                coordinator.showToast("\(beats.count) beats synced")
            }
        }
    }
}
