import SwiftUI

/// Live GPU-composited preview monitor with frame-accurate transport controls,
/// live timecode, aspect ratio framing, and adaptive thermal quality badge.
public struct PreviewCanvasView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    public init() {}

    public var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black)

                if let cgImage = coordinator.previewEngine.currentPreviewImage {
                    Image(decorative: cgImage, scale: 1.0)
                        .resizable()
                        .aspectRatio(coordinator.project.aspectRatio.ratio, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 32))
                            .foregroundColor(StudioTheme.gold.opacity(0.7))
                        Text(coordinator.project.name)
                            .font(.caption)
                            .foregroundColor(StudioTheme.textSecondary)
                    }
                }

                // Top-right HUD: aspect ratio, resolution, adaptive quality
                VStack {
                    HStack {
                        Text("\(coordinator.project.aspectRatio.rawValue) • \(Int(coordinator.project.frameRate)) FPS")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.65))
                            .foregroundColor(StudioTheme.gold)
                            .clipShape(Capsule())
                        Spacer()
                        if coordinator.performanceMonitor.adaptiveQuality != .full {
                            Text(localization.localized("status.thermalWarning"))
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(StudioTheme.danger.opacity(0.8))
                                .foregroundColor(.white)
                                .clipShape(Capsule())
                        }
                    }
                    .padding(8)
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 230)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(StudioTheme.panelBorder, lineWidth: 1)
            )

            // Precision Frame Transport Bar (always logical LTR playback flow)
            HStack(spacing: 14) {
                Text(formatTimecode(coordinator.previewEngine.currentTime, fps: coordinator.project.frameRate))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(StudioTheme.gold)
                    .frame(width: 92, alignment: .leading)

                Spacer()

                Button { coordinator.previewEngine.seek(to: 0) } label: {
                    Image(systemName: "backward.end.fill")
                }
                Button { coordinator.previewEngine.stepFrame(delta: -1) } label: {
                    Image(systemName: "backward.frame.fill")
                }
                Button { coordinator.previewEngine.togglePlayPause() } label: {
                    Image(systemName: coordinator.previewEngine.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(StudioTheme.goldGradient)
                }
                Button { coordinator.previewEngine.stepFrame(delta: 1) } label: {
                    Image(systemName: "forward.frame.fill")
                }
                Button { coordinator.previewEngine.seek(to: coordinator.project.duration) } label: {
                    Image(systemName: "forward.end.fill")
                }

                Spacer()

                Text(formatTimecode(coordinator.project.duration, fps: coordinator.project.frameRate))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(StudioTheme.textSecondary)
                    .frame(width: 92, alignment: .trailing)
            }
            .foregroundColor(StudioTheme.textPrimary)
            .padding(.horizontal, 10)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func formatTimecode(_ seconds: Double, fps: Double) -> String {
        let clamped = max(0, seconds)
        let mins = Int(clamped) / 60
        let secs = Int(clamped) % 60
        let frame = Int(((clamped - floor(clamped)) * max(1, fps)).rounded()) % max(1, Int(fps))
        return String(format: "%02d:%02d:%02d", mins, secs, frame)
    }
}
