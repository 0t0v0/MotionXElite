import SwiftUI

/// Workspace 4: VFX Studio, Masking & Keying (Chroma/Luma/AI Subject), 16 Blend Modes,
/// Vision Motion Tracking & Stabilization, and Custom VFX Presets.
public struct VFXStudioWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    @State private var selectedCategory: EffectCategory = .cinematic
    @State private var selectedTrackingMode: TrackingMode = .object
    @State private var presetName: String = ""

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PreviewCanvasView()

                // Category Selector (Cinematic, Energy, Atmospheric, Digital, Advanced)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EffectCategory.allCases) { cat in
                            Button {
                                selectedCategory = cat
                            } label: {
                                Text(localization.localized(cat.localizationKey))
                                    .font(.caption.weight(.bold))
                                    .foregroundColor(selectedCategory == cat ? StudioTheme.obsidian : .white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(selectedCategory == cat ? StudioTheme.gold : StudioTheme.panel)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 41 GPU VFX Effect Grid
                let effectsInCategory = VFXEffectType.allCases.filter { $0.category == selectedCategory }
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(effectsInCategory) { fxType in
                        let isApplied = coordinator.selectedClip?.effects.contains(where: { $0.type == fxType }) == true
                        Button {
                            toggleEffect(fxType)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: isApplied ? "checkmark.seal.fill" : "sparkles")
                                    .foregroundColor(isApplied ? StudioTheme.obsidian : StudioTheme.gold)
                                Text(localization.localized(fxType.localizationKey))
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(isApplied ? StudioTheme.obsidian : .white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 4)
                            .background(isApplied ? StudioTheme.gold : StudioTheme.panel)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Active Effects Parameter Sliders
                if let clip = coordinator.selectedClip, !clip.effects.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(clip.effects) { fx in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(localization.localized(fx.type.localizationKey))
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(StudioTheme.gold)
                                    Spacer()
                                    Button {
                                        coordinator.commitEdit(actionName: "Remove VFX") { proj in
                                            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                                $0.effects.removeAll { $0.id == fx.id }
                                            }
                                        }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundColor(StudioTheme.danger)
                                    }
                                }
                                HStack {
                                    Text(localization.localized("vfx.intensity")).font(.caption2).foregroundColor(StudioTheme.textSecondary)
                                    Slider(value: Binding(
                                        get: { fx.intensity },
                                        set: { val in
                                            coordinator.commitEdit(actionName: "VFX Intensity") { proj in
                                                TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                                    if let idx = $0.effects.firstIndex(where: { $0.id == fx.id }) {
                                                        $0.effects[idx].intensity = val
                                                    }
                                                }
                                            }
                                        }
                                    ), in: 0...1.5)
                                    .tint(StudioTheme.gold)
                                }
                                ForEach(fx.parameters) { param in
                                    HStack {
                                        Text(localization.localized(param.nameKey)).font(.caption2).foregroundColor(StudioTheme.textSecondary)
                                        Slider(value: Binding(
                                            get: { param.value },
                                            set: { val in
                                                coordinator.commitEdit(actionName: "VFX Parameter") { proj in
                                                    TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                                        if let eIdx = $0.effects.firstIndex(where: { $0.id == fx.id }),
                                                           let pIdx = $0.effects[eIdx].parameters.firstIndex(where: { $0.key == param.key }) {
                                                            $0.effects[eIdx].parameters[pIdx].value = val
                                                        }
                                                    }
                                                }
                                            }
                                        ), in: param.minValue...param.maxValue)
                                        .tint(StudioTheme.gold)
                                    }
                                }
                            }
                            .studioCard()
                        }

                        // Save Custom Preset
                        HStack {
                            TextField(localization.localized("vfx.presets"), text: $presetName)
                                .textFieldStyle(.plain)
                                .padding(8)
                                .background(StudioTheme.obsidian)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .foregroundColor(.white)
                            Button(localization.localized("vfx.savePreset")) {
                                let name = presetName.isEmpty ? "VFX Preset \(coordinator.projectManager.customPresets.count + 1)" : presetName
                                coordinator.projectManager.savePreset(StudioPreset(name: name, category: "VFX", effects: clip.effects))
                                presetName = ""
                                coordinator.showToast(localization.localized("status.saved"))
                            }
                            .font(.caption.weight(.bold))
                            .foregroundColor(StudioTheme.obsidian)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(StudioTheme.gold)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .studioCard()
                    }
                }

                // Masking, Blend Modes & Chroma/Luma Keying
                if let clip = coordinator.selectedClip {
                    maskingAndKeyingSection(clip: clip)
                    trackingAndStabilizationSection(clip: clip)
                }
            }
            .padding(12)
        }
    }

    private func toggleEffect(_ type: VFXEffectType) {
        guard let clipID = coordinator.selectedClipID else {
            coordinator.showToast(localization.localized("editor.noClipSelected"))
            return
        }
        coordinator.commitEdit(actionName: "Toggle VFX") { proj in
            TimelineEngine.mutateClip(clipID: clipID, in: &proj.timeline) { clip in
                if let idx = clip.effects.firstIndex(where: { $0.type == type }) {
                    clip.effects.remove(at: idx)
                } else {
                    clip.effects.append(VFXEffect(type: type))
                }
            }
        }
    }

    private func maskingAndKeyingSection(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("vfx.masking"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            // 16 Blend Modes
            HStack {
                Text("Blend Mode").font(.caption).foregroundColor(StudioTheme.textSecondary)
                Spacer()
                Picker("", selection: Binding(
                    get: { clip.blendMode },
                    set: { mode in
                        coordinator.commitEdit(actionName: "Blend Mode") { proj in
                            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.blendMode = mode }
                        }
                    }
                )) {
                    ForEach(StudioBlendMode.allCases) { m in
                        Text(localization.localized(m.localizationKey)).tag(m)
                    }
                }
                .tint(StudioTheme.gold)
            }

            // Mask Shapes (Rect, Circle, Freeform, Bezier, AI Subject)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MaskShapeType.allCases) { shape in
                        Button(localization.localized(shape.localizationKey)) {
                            coordinator.commitEdit(actionName: "Apply Mask") { proj in
                                TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                    var mask = MaskLayer(shape: shape)
                                    if shape == .bezier || shape == .freeform {
                                        mask.vertices = [
                                            BezierMaskVertex(x: 0.2, y: 0.2),
                                            BezierMaskVertex(x: 0.8, y: 0.2),
                                            BezierMaskVertex(x: 0.8, y: 0.8),
                                            BezierMaskVertex(x: 0.2, y: 0.8)
                                        ]
                                    }
                                    $0.masks = [mask]
                                }
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(StudioTheme.obsidian)
                        .clipShape(Capsule())
                    }
                }
            }

            // Green Screen Chroma Key & Luma Key toggles
            Toggle(localization.localized("mask.chromaKey"), isOn: Binding(
                get: { clip.chromaKey?.isEnabled == true },
                set: { enabled in
                    coordinator.commitEdit(actionName: "Chroma Key") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                            $0.chromaKey = enabled ? ChromaKeyConfig(isEnabled: true) : nil
                        }
                    }
                }
            ))
            .font(.caption)
            .tint(StudioTheme.emerald)

            Toggle(localization.localized("mask.lumaKey"), isOn: Binding(
                get: { clip.lumaKey?.isEnabled == true },
                set: { enabled in
                    coordinator.commitEdit(actionName: "Luma Key") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                            $0.lumaKey = enabled ? LumaKeyConfig(isEnabled: true) : nil
                        }
                    }
                }
            ))
            .font(.caption)
            .tint(StudioTheme.gold)
        }
        .studioCard()
    }

    private func trackingAndStabilizationSection(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("vfx.tracking"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            Picker("", selection: $selectedTrackingMode) {
                ForEach(TrackingMode.allCases) { m in
                    Text(localization.localized(m.localizationKey)).tag(m)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 10) {
                Button(localization.localized("tracking.start")) {
                    guard let assetID = clip.assetID,
                          let asset = coordinator.project.mediaLibrary.first(where: { $0.id == assetID }) else {
                        coordinator.showToast(localization.localized("error.noMedia"))
                        return
                    }
                    let url = coordinator.projectManager.mediaURL(for: asset)
                    Task {
                        if let tracked = try? await coordinator.trackingEngine.trackTarget(
                            in: url,
                            clipID: clip.id,
                            mode: selectedTrackingMode,
                            initialRegion: CGRect(x: 0.35, y: 0.35, width: 0.3, height: 0.3)
                        ) {
                            coordinator.commitEdit(actionName: "Motion Tracking") {
                                $0.trackedTargets.append(tracked)
                            }
                            coordinator.showToast("\(tracked.samples.count) frames tracked")
                        }
                    }
                }
                .font(.caption.weight(.bold))
                .foregroundColor(StudioTheme.obsidian)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.gold)
                .clipShape(Capsule())

                Button(localization.localized("tracking.stabilize")) {
                    guard let assetID = clip.assetID,
                          let asset = coordinator.project.mediaLibrary.first(where: { $0.id == assetID }) else {
                        coordinator.showToast(localization.localized("error.noMedia"))
                        return
                    }
                    let url = coordinator.projectManager.mediaURL(for: asset)
                    Task {
                        if let stab = try? await coordinator.trackingEngine.analyzeStabilization(for: url) {
                            coordinator.commitEdit(actionName: "Stabilize Video") { proj in
                                TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.stabilization = stab }
                            }
                            coordinator.showToast("Stabilized (\(stab.computedOffsets.count) frames)")
                        }
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(StudioTheme.obsidian)
                .clipShape(Capsule())
            }

            if coordinator.trackingEngine.isTracking {
                ProgressView(value: coordinator.trackingEngine.progress)
                    .tint(StudioTheme.gold)
            }
        }
        .studioCard()
    }
}
