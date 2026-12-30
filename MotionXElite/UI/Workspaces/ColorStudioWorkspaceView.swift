import SwiftUI
import UniformTypeIdentifiers

/// Workspace 5: DaVinci Resolve-inspired Color Studio — Color Space (Rec.709 / Apple Log / HDR),
/// Lift/Gamma/Gain Wheels, Primary Sliders, RGB Curves, HSL Qualifier, Skin Tone Protection,
/// Film Emulation Stocks, and `.cube` 3D LUT Import & Custom LUT Export.
public struct ColorStudioWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    @State private var selectedTab: Int = 0
    @State private var showingLUTImporter = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PreviewCanvasView()

                Picker("", selection: $selectedTab) {
                    Text(localization.localized("color.wheels")).tag(0)
                    Text(localization.localized("color.curves")).tag(1)
                    Text(localization.localized("color.hsl")).tag(2)
                    Text(localization.localized("color.luts")).tag(3)
                }
                .pickerStyle(.segmented)

                if let clip = coordinator.selectedClip {
                    switch selectedTab {
                    case 0: primaryAndWheelsPanel(clip: clip)
                    case 1: curvesPanel(clip: clip)
                    case 2: hslAndSkinPanel(clip: clip)
                    default: lutsAndFilmPanel(clip: clip)
                    }
                } else {
                    Text(localization.localized("editor.noClipSelected"))
                        .font(.caption)
                        .foregroundColor(StudioTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .studioCard()
                }
            }
            .padding(12)
        }
        .fileImporter(isPresented: $showingLUTImporter, allowedContentTypes: [.data, .plainText]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                let dest = coordinator.projectManager.lutsDirectory.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                try? FileManager.default.copyItem(at: url, to: dest)
                if let lut = coordinator.colorEngine.registerCubeLUT(fileURL: dest),
                   let clipID = coordinator.selectedClipID {
                    coordinator.commitEdit(actionName: "Apply LUT") { proj in
                        TimelineEngine.mutateClip(clipID: clipID, in: &proj.timeline) { $0.colorGrade.activeLUT = lut }
                    }
                    coordinator.showToast("LUT: \(lut.name)")
                }
            }
        }
    }

    private func primaryAndWheelsPanel(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Color Space").font(.caption.weight(.bold)).foregroundColor(StudioTheme.gold)
                Spacer()
                Picker("", selection: gradeBinding(clip: clip, keyPath: \.inputColorSpace)) {
                    ForEach(ColorSpaceMode.allCases) { space in
                        Text(localization.localized(space.localizationKey)).tag(space)
                    }
                }
                .tint(StudioTheme.gold)
            }

            gradeSlider(localization.localized("color.exposure"), value: gradeBinding(clip: clip, keyPath: \.exposure), range: -3...3)
            gradeSlider(localization.localized("color.contrast"), value: gradeBinding(clip: clip, keyPath: \.contrast), range: 0.4...2.0)
            gradeSlider(localization.localized("color.saturation"), value: gradeBinding(clip: clip, keyPath: \.saturation), range: 0...2.0)
            gradeSlider(localization.localized("color.temperature"), value: gradeBinding(clip: clip, keyPath: \.temperature), range: -1...1)
            gradeSlider(localization.localized("color.tint"), value: gradeBinding(clip: clip, keyPath: \.tint), range: -1...1)
            gradeSlider(localization.localized("color.lift"), value: gradeBinding(clip: clip, keyPath: \.liftWheel.luminance), range: -0.4...0.4)
            gradeSlider(localization.localized("color.gamma"), value: gradeBinding(clip: clip, keyPath: \.gammaWheel.luminance), range: -0.4...0.4)
            gradeSlider(localization.localized("color.gain"), value: gradeBinding(clip: clip, keyPath: \.gainWheel.luminance), range: -0.4...0.4)

            Button(localization.localized("action.reset")) {
                coordinator.commitEdit(actionName: "Reset Color Grade") { proj in
                    TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.colorGrade = ColorGrade() }
                }
            }
            .font(.caption.weight(.bold))
            .foregroundColor(StudioTheme.danger)
        }
        .studioCard()
    }

    private func curvesPanel(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("color.curves"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)
            gradeSlider("Shadows", value: gradeBinding(clip: clip, keyPath: \.shadows), range: -1...1)
            gradeSlider("Midtones", value: gradeBinding(clip: clip, keyPath: \.midtones), range: -1...1)
            gradeSlider("Highlights", value: gradeBinding(clip: clip, keyPath: \.highlights), range: -1...1)
            gradeSlider("Red Lift", value: gradeBinding(clip: clip, keyPath: \.liftWheel.red), range: -0.35...0.35)
            gradeSlider("Green Gamma", value: gradeBinding(clip: clip, keyPath: \.gammaWheel.green), range: -0.35...0.35)
            gradeSlider("Blue Gain", value: gradeBinding(clip: clip, keyPath: \.gainWheel.blue), range: -0.35...0.35)
        }
        .studioCard()
    }

    private func hslAndSkinPanel(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("color.hsl"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            Toggle("Enable HSL Qualifier", isOn: gradeBinding(clip: clip, keyPath: \.hslQualifier.isEnabled))
                .tint(StudioTheme.gold)
                .font(.caption)

            gradeSlider("Target Hue", value: gradeBinding(clip: clip, keyPath: \.hslQualifier.hueCenter), range: 0...1)
            gradeSlider("Hue Shift", value: gradeBinding(clip: clip, keyPath: \.hslQualifier.targetHueShift), range: -1...1)
            gradeSlider("Sat Shift", value: gradeBinding(clip: clip, keyPath: \.hslQualifier.targetSaturationShift), range: -1...1)
            gradeSlider(localization.localized("color.skinTone"), value: gradeBinding(clip: clip, keyPath: \.skinToneProtection), range: 0...1)
            gradeSlider("Skin Hue Fix", value: gradeBinding(clip: clip, keyPath: \.skinToneHueShift), range: -1...1)
        }
        .studioCard()
    }

    private func lutsAndFilmPanel(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("color.luts"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            Picker("Film Stock", selection: gradeBinding(clip: clip, keyPath: \.filmEmulation)) {
                ForEach(FilmEmulationStock.allCases) { stock in
                    Text(localization.localized(stock.localizationKey)).tag(stock)
                }
            }
            .tint(StudioTheme.gold)

            gradeSlider(localization.localized("vfx.effect.filmGrain"), value: gradeBinding(clip: clip, keyPath: \.filmGrainAmount), range: 0...1)

            HStack(spacing: 10) {
                Button(localization.localized("color.importLUT")) {
                    showingLUTImporter = true
                }
                .font(.caption.weight(.bold))
                .foregroundColor(StudioTheme.obsidian)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.gold)
                .clipShape(Capsule())

                Button(localization.localized("color.exportLUT")) {
                    let cubeText = ColorGradingEngine.generateCubeLUTText(from: clip.colorGrade, title: "\(coordinator.project.name)_Grade", dimension: 17)
                    let url = coordinator.projectManager.lutsDirectory.appendingPathComponent("\(coordinator.project.name)_Custom.cube")
                    try? cubeText.write(to: url, atomically: true, encoding: .utf8)
                    coordinator.showToast("Exported \(url.lastPathComponent)")
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.obsidian)
                .clipShape(Capsule())
            }
        }
        .studioCard()
    }

    private func gradeBinding<T>(clip: TimelineClip, keyPath: WritableKeyPath<ColorGrade, T>) -> Binding<T> {
        Binding(
            get: { clip.colorGrade[keyPath: keyPath] },
            set: { newValue in
                coordinator.commitEdit(actionName: "Color Grade") { proj in
                    TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                        $0.colorGrade[keyPath: keyPath] = newValue
                    }
                }
            }
        )
    }

    private func gradeSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(StudioTheme.textSecondary)
                .frame(width: 112, alignment: .leading)
            Slider(value: value, in: range)
                .tint(StudioTheme.gold)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 42, alignment: .trailing)
        }
    }
}
