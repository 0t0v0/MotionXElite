import SwiftUI
import UniformTypeIdentifiers

/// Workspace 3: Motion Graphics, Keyframe Graph Editor, Parenting, Arabic & English Typography,
/// Custom Font Importer, and UTF-8 SRT Subtitle Editor.
public struct MotionGraphicsWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    @State private var selectedProp: AnimatableProperty = .positionX
    @State private var curve = CubicBezierCurve()
    @State private var selectedEasing: EasingType = .easeInOut
    @State private var showingSRTImporter = false
    @State private var showingFontImporter = false
    @State private var newSubtitleText = ""

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PreviewCanvasView()

                // Keyframe & Graph Editor Section
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(localization.localized("motion.graphEditor"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(StudioTheme.gold)
                        Spacer()
                        Picker("", selection: $selectedProp) {
                            ForEach([AnimatableProperty.positionX, .positionY, .scaleX, .rotationZ, .rotationX, .rotationY, .anchorX, .opacity]) { prop in
                                Text(localization.localized(prop.localizationKey)).tag(prop)
                            }
                        }
                        .tint(StudioTheme.gold)
                    }

                    GraphEditorView(curve: $curve)

                    HStack(spacing: 8) {
                        Picker("", selection: $selectedEasing) {
                            ForEach(EasingType.allCases) { ease in
                                Text(ease.rawValue).tag(ease)
                            }
                        }
                        .onChange(of: selectedEasing) { _, newValue in
                            curve = newValue.defaultControlPoints
                        }
                        .tint(StudioTheme.gold)

                        Spacer()

                        Button {
                            addKeyframeForSelectedClip()
                        } label: {
                            Label(localization.localized("motion.addKeyframe"), systemImage: "diamond.fill")
                                .font(.caption.weight(.bold))
                                .foregroundColor(StudioTheme.obsidian)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(StudioTheme.goldGradient)
                                .clipShape(Capsule())
                        }
                    }

                    if let clip = coordinator.selectedClip {
                        let count = clip.keyframes[selectedProp]?.count ?? 0
                        HStack {
                            Text("\(localization.localized("motion.keyframes")): \(count)")
                                .font(.caption)
                                .foregroundColor(StudioTheme.textSecondary)
                            Spacer()
                            Toggle(localization.localized("motion.motionBlur"), isOn: Binding(
                                get: { clip.transform.motionBlurEnabled },
                                set: { val in
                                    coordinator.commitEdit(actionName: "Motion Blur") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.transform.motionBlurEnabled = val }
                                    }
                                }
                            ))
                            .tint(StudioTheme.gold)
                            .font(.caption)
                        }

                        // Layer Parenting Picker
                        let allOtherClips = coordinator.project.timeline.tracks.flatMap(\.clips).filter { $0.id != clip.id }
                        HStack {
                            Text(localization.localized("motion.parenting"))
                                .font(.caption)
                                .foregroundColor(StudioTheme.textSecondary)
                            Spacer()
                            Picker("", selection: Binding<UUID?>(
                                get: { clip.parentClipID },
                                set: { parentID in
                                    coordinator.commitEdit(actionName: "Set Parent") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.parentClipID = parentID }
                                    }
                                }
                            )) {
                                Text("None").tag(UUID?.none)
                                ForEach(allOtherClips) { candidate in
                                    Text(candidate.name).tag(UUID?.some(candidate.id))
                                }
                            }
                            .tint(StudioTheme.gold)
                        }
                    }
                }
                .studioCard()

                // Arabic & English Typography Studio
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(localization.localized("motion.typography"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(StudioTheme.gold)
                        Spacer()
                        Button(localization.localized("action.addArabicTitle")) {
                            coordinator.addTitleClip(arabic: true)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(StudioTheme.gold)
                        .clipShape(Capsule())

                        Button(localization.localized("motion.importFont")) {
                            showingFontImporter = true
                        }
                        .font(.caption)
                        .foregroundColor(StudioTheme.gold)
                    }

                    if let clip = coordinator.selectedClip, let textLayer = clip.textLayer {
                        TextField("نص العنوان / Title Text", text: Binding(
                            get: { textLayer.text },
                            set: { val in
                                coordinator.commitEdit(actionName: "Edit Text") { proj in
                                    TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.text = val }
                                }
                            }
                        ))
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(StudioTheme.obsidian)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .foregroundColor(.white)

                        // Font, Direction & Numeral Style
                        HStack {
                            Picker("Font", selection: Binding(
                                get: { textLayer.fontName },
                                set: { f in
                                    coordinator.commitEdit(actionName: "Font") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.fontName = f }
                                    }
                                }
                            )) {
                                ForEach(TextAndArabicEngine.recommendedArabicFonts, id: \.postScriptName) { item in
                                    Text(item.displayName).tag(item.postScriptName)
                                }
                            }
                            .tint(StudioTheme.gold)

                            Picker("", selection: Binding(
                                get: { textLayer.direction },
                                set: { dir in
                                    coordinator.commitEdit(actionName: "Text Direction") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.direction = dir }
                                    }
                                }
                            )) {
                                ForEach(TextWritingDirection.allCases) { d in
                                    Text(localization.localized(d.localizationKey)).tag(d)
                                }
                            }
                            .tint(StudioTheme.gold)
                        }

                        HStack {
                            Picker("", selection: Binding(
                                get: { textLayer.numeralStyle },
                                set: { style in
                                    coordinator.commitEdit(actionName: "Numerals") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.numeralStyle = style }
                                    }
                                }
                            )) {
                                ForEach(NumeralFormatStyle.allCases) { ns in
                                    Text(localization.localized(ns.localizationKey)).tag(ns)
                                }
                            }
                            .tint(StudioTheme.gold)

                            Picker("", selection: Binding(
                                get: { textLayer.animationPreset },
                                set: { anim in
                                    coordinator.commitEdit(actionName: "Text Animation") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.animationPreset = anim }
                                    }
                                }
                            )) {
                                ForEach(TextAnimationPreset.allCases) { preset in
                                    Text(localization.localized(preset.localizationKey)).tag(preset)
                                }
                            }
                            .tint(StudioTheme.gold)
                        }

                        HStack {
                            Text("Size \(Int(textLayer.fontSize))pt")
                                .font(.caption)
                                .foregroundColor(StudioTheme.textSecondary)
                            Slider(value: Binding(
                                get: { textLayer.fontSize },
                                set: { v in
                                    coordinator.commitEdit(actionName: "Font Size") { proj in
                                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.fontSize = v }
                                    }
                                }
                            ), in: 18...160)
                            .tint(StudioTheme.gold)
                        }

                        HStack(spacing: 12) {
                            Toggle("Gradient", isOn: Binding(
                                get: { textLayer.useGradient },
                                set: { v in coordinator.commitEdit(actionName: "Text Gradient") { proj in TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.useGradient = v } } }
                            ))
                            Toggle("Outline", isOn: Binding(
                                get: { textLayer.outlineEnabled },
                                set: { v in coordinator.commitEdit(actionName: "Text Outline") { proj in TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.outlineEnabled = v } } }
                            ))
                            Toggle("Glow", isOn: Binding(
                                get: { textLayer.glowEnabled },
                                set: { v in coordinator.commitEdit(actionName: "Text Glow") { proj in TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.textLayer?.glowEnabled = v } } }
                            ))
                        }
                        .font(.caption)
                        .tint(StudioTheme.gold)
                    }
                }
                .studioCard()

                // Arabic & English SRT Subtitle Editor
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(localization.localized("motion.subtitles"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(StudioTheme.gold)
                        Spacer()
                        Button(localization.localized("motion.importSRT")) {
                            showingSRTImporter = true
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(StudioTheme.gold)

                        Button(localization.localized("motion.exportSRT")) {
                            let srt = TextAndArabicEngine.exportSRT(cues: coordinator.project.subtitles)
                            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(coordinator.project.name).srt")
                            try? srt.write(to: url, atomically: true, encoding: .utf8)
                            coordinator.showToast("SRT -> \(url.lastPathComponent)")
                        }
                        .font(.caption)
                        .foregroundColor(.white)
                    }

                    HStack {
                        TextField("أضف سطر ترجمة / Add subtitle cue...", text: $newSubtitleText)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(StudioTheme.obsidian)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .foregroundColor(.white)

                        Button(localization.localized("action.create")) {
                            guard !newSubtitleText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                            let now = coordinator.previewEngine.currentTime
                            let cue = SubtitleCue(
                                index: coordinator.project.subtitles.count + 1,
                                startTime: now,
                                endTime: now + 3.0,
                                text: newSubtitleText,
                                languageCode: TextAndArabicEngine.containsArabic(newSubtitleText) ? "ar" : "en"
                            )
                            coordinator.commitEdit(actionName: "Add Subtitle") { $0.subtitles.append(cue) }
                            newSubtitleText = ""
                        }
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.gold)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    ForEach(coordinator.project.subtitles) { cue in
                        HStack {
                            Text(String(format: "%.1fs–%.1fs", cue.startTime, cue.endTime))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(StudioTheme.gold)
                            Text(cue.text)
                                .font(.caption)
                                .foregroundColor(.white)
                                .lineLimit(2)
                            Spacer()
                            Button {
                                coordinator.commitEdit(actionName: "Delete Subtitle") { $0.subtitles.removeAll { $0.id == cue.id } }
                            } label: {
                                Image(systemName: "trash").font(.caption).foregroundColor(StudioTheme.danger)
                            }
                        }
                        .padding(6)
                        .background(StudioTheme.obsidian)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }
                .studioCard()
            }
            .padding(12)
        }
        .fileImporter(isPresented: $showingSRTImporter, allowedContentTypes: [.plainText, .data]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let content = try? String(contentsOf: url, encoding: .utf8) {
                    let parsed = TextAndArabicEngine.parseSRT(content)
                    coordinator.commitEdit(actionName: "Import SRT") { $0.subtitles = parsed }
                }
            }
        }
        .fileImporter(isPresented: $showingFontImporter, allowedContentTypes: [.font]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let psName = TextAndArabicEngine.registerCustomFont(at: url),
                   let clipID = coordinator.selectedClipID {
                    coordinator.commitEdit(actionName: "Apply Custom Font") { proj in
                        TimelineEngine.mutateClip(clipID: clipID, in: &proj.timeline) {
                            $0.textLayer?.fontName = psName
                            $0.textLayer?.customFontFileName = url.lastPathComponent
                        }
                    }
                }
            }
        }
    }

    private func addKeyframeForSelectedClip() {
        guard let clip = coordinator.selectedClip else { return }
        let localTime = max(0, coordinator.previewEngine.currentTime - clip.timelineStart)
        let currentVal: Double
        switch selectedProp {
        case .positionX: currentVal = clip.transform.positionX
        case .positionY: currentVal = clip.transform.positionY
        case .positionZ: currentVal = clip.transform.positionZ
        case .scaleX: currentVal = clip.transform.scaleX
        case .scaleY: currentVal = clip.transform.scaleY
        case .rotationX: currentVal = clip.transform.rotationX
        case .rotationY: currentVal = clip.transform.rotationY
        case .rotationZ: currentVal = clip.transform.rotationZ
        case .anchorX: currentVal = clip.transform.anchorX
        case .anchorY: currentVal = clip.transform.anchorY
        case .opacity: currentVal = clip.transform.opacity
        default: currentVal = 1.0
        }
        let kf = Keyframe(time: localTime, value: currentVal, easing: selectedEasing, bezier: curve)
        coordinator.commitEdit(actionName: "Add Keyframe") { proj in
            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                var arr = $0.keyframes[selectedProp] ?? []
                arr.removeAll { abs($0.time - localTime) < 0.03 }
                arr.append(kf)
                $0.keyframes[selectedProp] = arr.sorted { $0.time < $1.time }
            }
        }
    }
}
