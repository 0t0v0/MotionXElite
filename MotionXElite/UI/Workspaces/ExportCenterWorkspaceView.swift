import SwiftUI

/// Workspace 9: Hardware Export Center driving `ExportEngine` (AVAssetWriter + VideoToolbox).
/// Configures MP4/MOV/M4A, H.264/HEVC/ProRes, 1080p/2K/4K/Custom, 24–60 FPS, Bitrate,
/// 10-bit HDR HLG, Arabic/English subtitle burn-in, real progress/ETA, and cancellation.
public struct ExportCenterWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(localization.localized("workspace.export"))
                        .font(.headline.weight(.bold))
                        .foregroundStyle(StudioTheme.goldGradient)

                    HStack {
                        Text(localization.localized("export.format")).font(.caption).foregroundColor(StudioTheme.textSecondary)
                        Spacer()
                        Picker("", selection: binding(\.container)) {
                            ForEach(ExportContainerFormat.allCases) { f in
                                Text(f.rawValue.uppercased()).tag(f)
                            }
                        }
                        .tint(StudioTheme.gold)
                    }

                    HStack {
                        Text(localization.localized("export.codec")).font(.caption).foregroundColor(StudioTheme.textSecondary)
                        Spacer()
                        Picker("", selection: binding(\.codec)) {
                            ForEach(ExportVideoCodec.allCases) { c in
                                Text(c.displayName).tag(c)
                            }
                        }
                        .tint(StudioTheme.gold)
                    }

                    HStack {
                        Text(localization.localized("export.resolution")).font(.caption).foregroundColor(StudioTheme.textSecondary)
                        Spacer()
                        Picker("", selection: binding(\.resolution)) {
                            ForEach(ExportResolutionPreset.allCases) { r in
                                Text(r.displayName).tag(r)
                            }
                        }
                        .tint(StudioTheme.gold)
                    }

                    HStack {
                        Text(localization.localized("export.frameRate")).font(.caption).foregroundColor(StudioTheme.textSecondary)
                        Spacer()
                        Picker("", selection: binding(\.frameRate)) {
                            ForEach(ExportFrameRate.allCases) { fps in
                                Text(fps.displayName).tag(fps)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 230)
                    }

                    HStack {
                        Text("\(localization.localized("export.bitrate")): \(Int(coordinator.project.exportConfig.bitrateMbps)) Mbps")
                            .font(.caption)
                            .foregroundColor(StudioTheme.textSecondary)
                        Slider(value: binding(\.bitrateMbps), in: 4...120, step: 2)
                            .tint(StudioTheme.gold)
                    }

                    Toggle(localization.localized("export.hdr"), isOn: binding(\.enableHDR)).font(.caption).tint(StudioTheme.gold)
                    Toggle(localization.localized("export.burnSubtitles"), isOn: binding(\.burnInSubtitles)).font(.caption).tint(StudioTheme.gold)
                    Toggle(localization.localized("export.saveToPhotos"), isOn: binding(\.saveToPhotoLibrary)).font(.caption).tint(StudioTheme.gold)

                    let outDims = coordinator.project.exportConfig.outputDimensions(for: coordinator.project.aspectRatio)
                    Text("Output: \(Int(outDims.width))×\(Int(outDims.height)) • \(String(format: "%.1fs", coordinator.project.duration))")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(StudioTheme.gold)
                }
                .studioCard()

                // Real Export Progress & Actions
                exportProgressCard
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private var exportProgressCard: some View {
        VStack(spacing: 12) {
            switch coordinator.exportEngine.state {
            case .idle, .cancelled:
                Button {
                    coordinator.startHardwareExport()
                } label: {
                    Label(localization.localized("export.start"), systemImage: "film.circle.fill")
                        .font(.subheadline.weight(.heavy))
                        .foregroundColor(StudioTheme.obsidian)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(StudioTheme.goldGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

            case .preparing, .finalizing:
                ProgressView()
                    .tint(StudioTheme.gold)
                Text("Encoding via VideoToolbox...")
                    .font(.caption)
                    .foregroundColor(StudioTheme.gold)

            case .rendering(let progress, let current, let total, let eta):
                ProgressView(value: progress)
                    .tint(StudioTheme.gold)
                HStack {
                    Text("\(Int(progress * 100))% (\(current)/\(total))")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Spacer()
                    Text(String(format: "ETA %.1fs", eta))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(StudioTheme.textSecondary)
                }
                Button(localization.localized("export.cancel")) {
                    coordinator.exportEngine.cancelExport()
                }
                .font(.caption.weight(.bold))
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(StudioTheme.danger)
                .clipShape(Capsule())

            case .completed(let url, let bytes):
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 32))
                    .foregroundColor(StudioTheme.emerald)
                Text(localization.localized("export.complete"))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                Text("\(url.lastPathComponent) • \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))")
                    .font(.caption)
                    .foregroundColor(StudioTheme.textSecondary)
                HStack(spacing: 12) {
                    ShareLink(item: url) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.bold))
                            .foregroundColor(StudioTheme.obsidian)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(StudioTheme.gold)
                            .clipShape(Capsule())
                    }
                    Button(localization.localized("export.start")) {
                        coordinator.startHardwareExport()
                    }
                    .font(.caption)
                    .foregroundColor(.white)
                }

            case .failed(let message):
                Text(message)
                    .font(.caption)
                    .foregroundColor(StudioTheme.danger)
                Button(localization.localized("export.start")) {
                    coordinator.startHardwareExport()
                }
                .font(.caption.weight(.bold))
                .foregroundColor(StudioTheme.gold)
            }
        }
        .frame(maxWidth: .infinity)
        .studioCard()
    }

    private func binding<T>(_ keyPath: WritableKeyPath<ExportConfiguration, T>) -> Binding<T> {
        Binding(
            get: { coordinator.project.exportConfig[keyPath: keyPath] },
            set: { val in
                coordinator.project.exportConfig[keyPath: keyPath] = val
            }
        )
    }
}
