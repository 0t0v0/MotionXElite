import SwiftUI
import PhotosUI

public enum KozaToolTab: String, CaseIterable, Identifiable {
    case beatSync
    case captions
    case faceTrack
    case sceneDetect
    case layers
    case automation

    public var id: String { rawValue }
    public var localizationKey: String { "koza.tab.\(rawValue)" }

    public var icon: String {
        switch self {
        case .beatSync: return "waveform.badge.magnifyingglass"
        case .captions: return "captions.bubble.fill"
        case .faceTrack: return "faceid"
        case .sceneDetect: return "film.stack.fill"
        case .layers: return "square.3.layers.3d"
        case .automation: return "bolt.fill"
        }
    }
}

/// Dedicated KOZA PRO STUDIO Workspace inside MOTION X ELITE.
/// Engineered with a full Landscape-first dual-pane pro console (Preview + Inspector above full-width Timeline)
/// and responsive Portrait fallback on iPhone. Every button executes live GPU/Vision/Speech/vDSP engines.
public struct KozaProStudioWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager
    @Binding public var showingMediaImporter: Bool

    @State private var selectedTab: KozaToolTab = .beatSync
    @State private var pickedPhotos: [PhotosPickerItem] = []

    // Beat Sync State
    @State private var beatSensitivity: Double = 1.45
    @State private var beatGranularity: BeatSyncGranularity = .strongBeatsOnly
    @State private var addBeatTransitions: Bool = true
    @State private var manualMarkerLabel: String = ""

    // Auto Captions State
    @State private var captionWordsPerCue: Int = 4

    // Smart Face Tracking State
    @State private var faceSettings = SmartFaceTrackingSettings()

    // Scene Detection State
    @State private var sceneCutThreshold: Double = 13.5
    @State private var sceneSampleFPS: Double = 2.0

    public init(showingMediaImporter: Binding<Bool>) {
        self._showingMediaImporter = showingMediaImporter
    }

    public var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            if isLandscape {
                landscapeStudioLayout(size: geo.size)
            } else {
                portraitStudioLayout
            }
        }
        .background(StudioTheme.obsidian)
    }

    // MARK: - Landscape Pro Console Layout (Primary KOZA PRO Experience)

    private func landscapeStudioLayout(size: CGSize) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                // Left Pane: Live Metal Preview + Quick Import & Marker Bar
                VStack(spacing: 6) {
                    kozaHeaderBar(isLandscape: true)
                    PreviewCanvasView()
                }
                .frame(width: size.width * 0.46)

                // Right Pane: Tabbed Koza Pro Tool Inspector
                VStack(spacing: 8) {
                    kozaTabBar
                    ScrollView {
                        activeTabPanel
                            .padding(.horizontal, 2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: max(220, size.height * 0.56))

            // Bottom Full-Width Multi-Track Pro Timeline with Colored Beat/Scene Markers
            MultiTrackTimelineView()
                .frame(maxHeight: .infinity)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // MARK: - Portrait Adaptive Layout

    private var portraitStudioLayout: some View {
        ScrollView {
            VStack(spacing: 10) {
                kozaHeaderBar(isLandscape: false)
                PreviewCanvasView()
                MultiTrackTimelineView()
                kozaTabBar
                activeTabPanel
            }
            .padding(10)
        }
    }

    // MARK: - Header & Tab Bar

    private func kozaHeaderBar(isLandscape: Bool) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.badge.film.fill")
                    .foregroundStyle(StudioTheme.goldGradient)
                Text(localization.localized("koza.title"))
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(StudioTheme.goldGradient)
            }

            if let bpm = coordinator.project.detectedBPM, bpm > 0 {
                Text("\(Int(bpm.rounded())) BPM")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(StudioTheme.goldBright)
                    .clipShape(Capsule())
            }

            Spacer()

            if !isLandscape {
                Label(localization.localized("koza.landscapeHint"), systemImage: "iphone.landscape")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(StudioTheme.textSecondary)
            }

            PhotosPicker(
                selection: $pickedPhotos,
                maxSelectionCount: 10,
                matching: .any(of: [.videos, .images]),
                photoLibrary: .shared()
            ) {
                Label(localization.localized("action.importFromPhotos"), systemImage: "photo.on.rectangle.angled")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudioTheme.goldGradient)
                    .clipShape(Capsule())
            }
            .onChange(of: pickedPhotos) { _, items in
                guard !items.isEmpty else { return }
                coordinator.importPhotosItems(items)
                pickedPhotos = []
            }

            Button {
                showingMediaImporter = true
            } label: {
                Image(systemName: "folder.badge.plus")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(StudioTheme.gold)
                    .padding(6)
                    .background(StudioTheme.panel)
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(StudioTheme.graphite)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var kozaTabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(KozaToolTab.allCases) { tab in
                    let active = selectedTab == tab
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedTab = tab
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 12, weight: .semibold))
                            Text(localization.localized(tab.localizationKey))
                                .font(.system(size: 11, weight: .bold))
                        }
                        .foregroundColor(active ? StudioTheme.obsidian : StudioTheme.textPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(active ? StudioTheme.gold : StudioTheme.panel)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(active ? StudioTheme.goldBright : StudioTheme.panelBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private var activeTabPanel: some View {
        switch selectedTab {
        case .beatSync: beatSyncPanel
        case .captions: autoCaptionsPanel
        case .faceTrack: smartFaceTrackingPanel
        case .sceneDetect: sceneDetectionPanel
        case .layers: layerToolsPanel
        case .automation: automationPanel
        }
    }

    // MARK: - 1. SMART BEAT SYNC PANEL

    private var beatSyncPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localization.localized("koza.beat.title"))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(StudioTheme.gold)
                Spacer()
                if let bpm = coordinator.project.detectedBPM, bpm > 0 {
                    Text("\(String(format: "%.0f", bpm)) BPM • \(coordinator.project.beatMarkers.count) beats")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(StudioTheme.emerald)
                }
            }

            WaveformView(
                samples: coordinator.beatSyncEngine.lastAnalysis?.waveform ?? coordinator.audioEngine.waveformSamples,
                beats: coordinator.project.beatMarkers,
                duration: coordinator.project.duration
            )

            HStack {
                Text("\(localization.localized("koza.beat.sensitivity")): \(String(format: "%.2f", beatSensitivity))")
                    .font(.caption)
                    .foregroundColor(StudioTheme.textSecondary)
                Slider(value: $beatSensitivity, in: 1.1...2.4)
                    .tint(StudioTheme.gold)
            }

            Picker("", selection: $beatGranularity) {
                ForEach(BeatSyncGranularity.allCases) { g in
                    Text(localization.localized(g.localizationKey)).tag(g)
                }
            }
            .pickerStyle(.segmented)

            Toggle(localization.localized("koza.beat.addTransitions"), isOn: $addBeatTransitions)
                .font(.caption)
                .tint(StudioTheme.gold)

            if coordinator.beatSyncEngine.isAnalyzing {
                ProgressView(value: coordinator.beatSyncEngine.progress).tint(StudioTheme.gold)
            }

            HStack(spacing: 8) {
                Button {
                    runBeatAnalysis(autoSyncCuts: false)
                } label: {
                    Label(localization.localized("koza.beat.analyze"), systemImage: "waveform.path.ecg")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.goldGradient)
                        .clipShape(Capsule())
                }

                Button {
                    runBeatAnalysis(autoSyncCuts: true)
                } label: {
                    Label(localization.localized("koza.beat.syncCuts"), systemImage: "scissors")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.emerald.opacity(0.85))
                        .clipShape(Capsule())
                }
            }

            // Manual Marker Editor
            Divider().background(StudioTheme.panelBorder)
            HStack(spacing: 8) {
                TextField(localization.localized("koza.marker.placeholder"), text: $manualMarkerLabel)
                    .textFieldStyle(.plain)
                    .padding(7)
                    .background(StudioTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .foregroundColor(.white)
                    .font(.caption)

                Button(localization.localized("koza.marker.addAtPlayhead")) {
                    let t = coordinator.previewEngine.currentTime
                    let label = manualMarkerLabel.isEmpty ? String(format: "M %.1fs", t) : manualMarkerLabel
                    coordinator.commitEdit(actionName: "Add Marker") { proj in
                        proj.timelineMarkers.append(TimelineMarker(time: t, kind: .manual, label: label))
                        proj.timelineMarkers.sort { $0.time < $1.time }
                    }
                    manualMarkerLabel = ""
                }
                .font(.caption.weight(.bold))
                .foregroundColor(StudioTheme.obsidian)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(StudioTheme.gold)
                .clipShape(Capsule())
            }

            if !coordinator.project.timelineMarkers.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(coordinator.project.timelineMarkers.prefix(30)) { marker in
                            HStack(spacing: 4) {
                                Button {
                                    coordinator.previewEngine.seek(to: marker.time)
                                } label: {
                                    Text("\(marker.label) (\(String(format: "%.1fs", marker.time)))")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(.white)
                                }
                                Button {
                                    coordinator.commitEdit(actionName: "Delete Marker") { proj in
                                        proj.timelineMarkers.removeAll { $0.id == marker.id }
                                    }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 10))
                                        .foregroundColor(StudioTheme.danger)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(StudioTheme.obsidian)
                            .clipShape(Capsule())
                        }
                    }
                }
            }
        }
        .studioCard()
    }

    // MARK: - 2. AI AUTO CAPTIONS PANEL (Word-Level Arabic & English)

    private var autoCaptionsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localization.localized("koza.caption.title"))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(StudioTheme.gold)
                Spacer()
                Stepper("\(captionWordsPerCue) w/cue", value: $captionWordsPerCue, in: 1...8)
                    .font(.caption2)
                    .fixedSize()
            }

            if coordinator.aiEngine.isProcessing {
                ProgressView(value: coordinator.aiEngine.progress).tint(StudioTheme.gold)
            }

            HStack(spacing: 8) {
                Button {
                    runWordLevelCaptions(locale: "ar-SA")
                } label: {
                    Label(localization.localized("ai.autoCaptionsAr"), systemImage: "captions.bubble.fill")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(StudioTheme.goldGradient)
                        .clipShape(Capsule())
                }

                Button {
                    runWordLevelCaptions(locale: "en-US")
                } label: {
                    Label(localization.localized("ai.autoCaptionsEn"), systemImage: "captions.bubble")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 8)
                        .background(StudioTheme.obsidian)
                        .clipShape(Capsule())
                }
            }

            // Subtitle Templates Strip
            Text(localization.localized("koza.caption.templates"))
                .font(.caption.weight(.bold))
                .foregroundColor(StudioTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SubtitleTemplatePreset.allCases) { preset in
                        let selected = coordinator.project.subtitleStyle.template == preset
                        Button(localization.localized(preset.localizationKey)) {
                            coordinator.commitEdit(actionName: "Subtitle Template") { proj in
                                proj.subtitleStyle = preset.makeStyle()
                            }
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(selected ? StudioTheme.obsidian : .white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(selected ? StudioTheme.gold : StudioTheme.obsidian)
                        .clipShape(Capsule())
                    }
                }
            }

            // Active Word Highlight, Animation & Positioning
            Toggle(localization.localized("koza.caption.highlightWord"), isOn: subtitleStyleBinding(\.highlightActiveWord))
                .font(.caption)
                .tint(StudioTheme.gold)

            HStack {
                Text(localization.localized("koza.caption.animation")).font(.caption).foregroundColor(StudioTheme.textSecondary)
                Spacer()
                Picker("", selection: subtitleStyleBinding(\.animationStyle)) {
                    ForEach(SubtitleAnimationStyle.allCases) { anim in
                        Text(localization.localized(anim.localizationKey)).tag(anim)
                    }
                }
                .tint(StudioTheme.gold)
            }

            HStack {
                Text("Y Pos").font(.caption2).foregroundColor(StudioTheme.textSecondary).frame(width: 44, alignment: .leading)
                Slider(value: subtitleStyleBinding(\.verticalOffsetNormalized), in: 0.12...0.92).tint(StudioTheme.gold)
                Text("X Pos").font(.caption2).foregroundColor(StudioTheme.textSecondary).frame(width: 44, alignment: .leading)
                Slider(value: subtitleStyleBinding(\.horizontalOffsetNormalized), in: 0.15...0.85).tint(StudioTheme.gold)
            }

            HStack {
                Text("Size \(Int(coordinator.project.subtitleStyle.fontSize))pt").font(.caption2).foregroundColor(StudioTheme.textSecondary)
                Slider(value: subtitleStyleBinding(\.fontSize), in: 24...96).tint(StudioTheme.gold)
            }

            // Editable Word-Level Cues List
            if !coordinator.project.subtitles.isEmpty {
                ForEach(coordinator.project.subtitles.prefix(8)) { cue in
                    HStack {
                        Text(String(format: "%.1fs", cue.startTime))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(StudioTheme.gold)
                        Text(cue.text)
                            .font(.caption)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text("\(cue.words.count)w")
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundColor(StudioTheme.emerald)
                    }
                    .padding(6)
                    .background(StudioTheme.obsidian)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onTapGesture {
                        coordinator.previewEngine.seek(to: cue.startTime + 0.05)
                    }
                }
            }
        }
        .studioCard()
    }

    // MARK: - 3. SMART FACE TRACKING PANEL

    private var smartFaceTrackingPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(localization.localized("koza.face.title"))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(StudioTheme.gold)
                Spacer()
                if let result = coordinator.faceTrackingEngine.lastResult {
                    Text("\(result.keyframesX.count) keys")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(StudioTheme.emerald)
                }
            }

            if coordinator.faceTrackingEngine.isTracking {
                ProgressView(value: coordinator.faceTrackingEngine.progress).tint(StudioTheme.gold)
            }

            kozaSlider(localization.localized("koza.face.zoom"), value: $faceSettings.zoomFactor, range: 1.05...2.2)
            kozaSlider(localization.localized("koza.face.smoothing"), value: $faceSettings.smoothing, range: 0.05...0.95)
            kozaSlider(localization.localized("koza.face.manualX"), value: $faceSettings.manualOffsetX, range: -300...300)
            kozaSlider(localization.localized("koza.face.manualY"), value: $faceSettings.manualOffsetY, range: -300...300)

            Toggle(localization.localized("koza.face.lockScale"), isOn: $faceSettings.lockScale)
                .font(.caption)
                .tint(StudioTheme.gold)

            HStack(spacing: 8) {
                Button {
                    runSmartFaceTracking()
                } label: {
                    Label(localization.localized("koza.face.run"), systemImage: "faceid")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.goldGradient)
                        .clipShape(Capsule())
                }

                if coordinator.faceTrackingEngine.lastResult != nil {
                    Button(localization.localized("koza.face.reapplyOffsets")) {
                        reapplyFaceManualAdjustments()
                    }
                    .font(.caption.weight(.bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(StudioTheme.obsidian)
                    .clipShape(Capsule())
                }
            }
        }
        .studioCard()
    }

    // MARK: - 4. SCENE DETECTION PANEL

    private var sceneDetectionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("koza.scene.title"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            kozaSlider(localization.localized("koza.scene.threshold"), value: $sceneCutThreshold, range: 6.0...24.0)
            kozaSlider("Sample FPS", value: $sceneSampleFPS, range: 1.0...5.0)

            if coordinator.sceneDetectionEngine.isAnalyzing {
                ProgressView(value: coordinator.sceneDetectionEngine.progress).tint(StudioTheme.gold)
            }

            if let report = coordinator.sceneDetectionEngine.lastReport {
                HStack(spacing: 8) {
                    statPill(title: localization.localized("koza.marker.sceneCut"), value: "\(report.sceneCuts.count)", color: .cyan)
                    statPill(title: localization.localized("koza.marker.blackFrame"), value: "\(report.blackFrames.count)", color: StudioTheme.danger)
                    statPill(title: localization.localized("koza.marker.duplicateFrame"), value: "\(report.duplicateFrames.count)", color: .purple)
                }
            }

            HStack(spacing: 8) {
                Button {
                    runSceneDetection(autoSplit: false)
                } label: {
                    Label(localization.localized("koza.scene.analyze"), systemImage: "film.stack.fill")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.goldGradient)
                        .clipShape(Capsule())
                }

                Button {
                    runSceneDetection(autoSplit: true)
                } label: {
                    Label(localization.localized("koza.scene.autoSplit"), systemImage: "scissors")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(StudioTheme.emerald.opacity(0.85))
                        .clipShape(Capsule())
                }
            }
        }
        .studioCard()
    }

    // MARK: - 5. PROFESSIONAL LAYER TOOLS PANEL

    private var layerToolsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("koza.layers.title"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    StudioActionChip(title: localization.localized("koza.layers.addAdjustment"), systemImage: "slider.horizontal.below.square.filled.and.square") {
                        coordinator.commitEdit(actionName: "Add Adjustment Layer") { proj in
                            var grade = ColorGrade()
                            grade.contrast = 1.12
                            grade.saturation = 1.15
                            let clip = TimelineEngine.addAdjustmentLayer(
                                startTime: coordinator.previewEngine.currentTime,
                                duration: min(4.0, max(1.0, proj.duration)),
                                colorGrade: grade,
                                in: &proj.timeline
                            )
                            TimelineEngine.normalizeTrackZIndices(in: &proj.timeline)
                            coordinator.selectedClipID = clip.id
                        }
                    }

                    StudioActionChip(title: localization.localized("koza.layers.duplicateLayer"), systemImage: "square.on.square") {
                        guard let id = coordinator.selectedClipID else { return }
                        coordinator.commitEdit(actionName: "Duplicate Overlay Layer") { proj in
                            if let dup = TimelineEngine.duplicateClipAsOverlayLayer(clipID: id, in: &proj.timeline) {
                                coordinator.selectedClipID = dup.id
                            }
                        }
                    }

                    StudioActionChip(title: localization.localized("editor.precomp"), systemImage: "square.stack.3d.up") {
                        guard let id = coordinator.selectedClipID else { return }
                        coordinator.commitEdit(actionName: "Pre-Compose") { proj in
                            _ = TimelineEngine.createPreComposition(from: [id], name: "Koza Pre-Comp", in: &proj)
                        }
                    }

                    StudioActionChip(title: localization.localized("editor.group"), systemImage: "rectangle.3.group") {
                        let ids = coordinator.project.timeline.tracks.flatMap(\.clips).prefix(2).map(\.id)
                        guard ids.count >= 2 else { return }
                        coordinator.commitEdit(actionName: "Group Layers") { proj in
                            _ = TimelineEngine.groupClips(Array(ids), name: "Koza Group", in: &proj.timeline)
                        }
                    }
                }
            }

            // Quick Blend Mode & Opacity on Selected Layer
            if let clip = coordinator.selectedClip {
                HStack {
                    Text("Blend").font(.caption).foregroundColor(StudioTheme.textSecondary)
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

                    Spacer()

                    Text("Mask").font(.caption).foregroundColor(StudioTheme.textSecondary)
                    Button(localization.localized("mask.shape.circle")) {
                        coordinator.commitEdit(actionName: "Circle Mask") { proj in
                            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                $0.masks = [MaskLayer(name: "Koza Mask", shape: .circle)]
                            }
                        }
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(StudioTheme.gold)
                    .clipShape(Capsule())
                }
            }

            // Layer Stack Reorder / Lock / Visibility List
            ForEach(coordinator.project.timeline.tracks) { track in
                HStack(spacing: 8) {
                    Text(track.name)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(track.type == .adjustment ? .purple : StudioTheme.gold)
                        .frame(width: 44, alignment: .leading)
                    Text("\(track.clips.count) clips")
                        .font(.caption2)
                        .foregroundColor(StudioTheme.textSecondary)
                    Spacer()
                    Button {
                        coordinator.commitEdit(actionName: "Move Layer Up") { proj in
                            TimelineEngine.reorderTrack(trackID: track.id, moveHigher: true, in: &proj.timeline)
                        }
                    } label: { Image(systemName: "arrow.up.circle").foregroundColor(.white) }
                    Button {
                        coordinator.commitEdit(actionName: "Move Layer Down") { proj in
                            TimelineEngine.reorderTrack(trackID: track.id, moveHigher: false, in: &proj.timeline)
                        }
                    } label: { Image(systemName: "arrow.down.circle").foregroundColor(.white) }
                    Button {
                        coordinator.commitEdit(actionName: "Toggle Visibility") { proj in
                            TimelineEngine.toggleTrackVisibility(trackID: track.id, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: track.isHidden ? "eye.slash.fill" : "eye.fill")
                            .foregroundColor(track.isHidden ? StudioTheme.danger : StudioTheme.emerald)
                    }
                    Button {
                        coordinator.commitEdit(actionName: "Toggle Lock") { proj in
                            TimelineEngine.toggleTrackLock(trackID: track.id, in: &proj.timeline)
                        }
                    } label: {
                        Image(systemName: track.isLocked ? "lock.fill" : "lock.open.fill")
                            .foregroundColor(track.isLocked ? StudioTheme.goldBright : StudioTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(StudioTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .studioCard()
    }

    // MARK: - 6. KOZA PRO INTELLIGENT AUTOMATION PANEL

    private var automationPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localized("koza.auto.title"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(StudioTheme.gold)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                autoCard(title: localization.localized("koza.auto.beatEdit"), icon: "music.note.list") {
                    runBeatAnalysis(autoSyncCuts: true)
                }
                autoCard(title: localization.localized("koza.auto.beatPulseFX"), icon: "sparkles.tv") {
                    coordinator.commitEdit(actionName: "Koza Beat Pulse ADJ") { proj in
                        let adj = KozaAutomationEngine.createBeatPulseAdjustmentLayer(
                            beatMarkers: proj.timelineMarkers,
                            projectDuration: proj.duration,
                            in: &proj.timeline
                        )
                        TimelineEngine.normalizeTrackZIndices(in: &proj.timeline)
                        coordinator.selectedClipID = adj.id
                    }
                    coordinator.showToast("Beat Pulse Adjustment Layer created")
                }
                autoCard(title: localization.localized("koza.auto.sceneSplit"), icon: "scissors.badge.ellipsis") {
                    runSceneDetection(autoSplit: true)
                }
                autoCard(title: localization.localized("koza.auto.centerSubject"), icon: "person.crop.rectangle") {
                    runSmartFaceTracking()
                }
                autoCard(title: localization.localized("koza.auto.smartCaptionsPos"), icon: "text.bubble.fill") {
                    coordinator.commitEdit(actionName: "Auto Position Captions") { proj in
                        KozaAutomationEngine.autoPositionSubtitlesSafely(
                            faceTrackResult: coordinator.faceTrackingEngine.lastResult,
                            in: &proj
                        )
                    }
                    coordinator.showToast(localization.localized("koza.auto.captionsPositioned"))
                }
            }
        }
        .studioCard()
    }

    // MARK: - Action Handlers (Real Async Engine Execution)

    private func activeVideoOrAudioURL(preferAudio: Bool = false) -> (URL, UUID?)? {
        if let clip = coordinator.selectedClip,
           let assetID = clip.assetID,
           let asset = coordinator.project.mediaLibrary.first(where: { $0.id == assetID }) {
            return (coordinator.projectManager.mediaURL(for: asset, preferProxy: false), clip.id)
        }
        if preferAudio, let audioAsset = coordinator.project.mediaLibrary.first(where: \.hasAudio) {
            return (coordinator.projectManager.mediaURL(for: audioAsset, preferProxy: false), coordinator.selectedClipID)
        }
        if let firstVideo = coordinator.project.mediaLibrary.first(where: { $0.kind == .video }) {
            let clipID = coordinator.project.timeline.tracks.flatMap(\.clips).first(where: { $0.assetID == firstVideo.id })?.id
            return (coordinator.projectManager.mediaURL(for: firstVideo, preferProxy: false), clipID)
        }
        return nil
    }

    private func runBeatAnalysis(autoSyncCuts: Bool) {
        guard let (url, clipID) = activeVideoOrAudioURL(preferAudio: true) else {
            coordinator.showToast(localization.localized("error.noMedia"))
            return
        }
        let sensitivity = beatSensitivity
        let granularity = beatGranularity
        let withTransitions = addBeatTransitions

        Task {
            do {
                let analysis = try await coordinator.beatSyncEngine.analyzeMedia(at: url, sensitivity: sensitivity)
                var summary: KozaAutomationSummary?
                coordinator.commitEdit(actionName: autoSyncCuts ? "Koza Beat Sync Edit" : "Beat Analysis") { proj in
                    if autoSyncCuts {
                        summary = KozaAutomationEngine.applyAutoBeatEdit(
                            analysis: analysis,
                            granularity: granularity,
                            selectedClipID: clipID,
                            addBeatTransitions: withTransitions,
                            in: &proj
                        )
                    } else {
                        proj.detectedBPM = analysis.bpm
                        proj.beatMarkers = analysis.beats
                        proj.timelineMarkers.removeAll { $0.kind == .beat || $0.kind == .strongBeat || $0.kind == .downbeat }
                        proj.timelineMarkers.append(contentsOf: SmartBeatSyncEngine.generateTimelineMarkers(from: analysis))
                        proj.timelineMarkers.sort { $0.time < $1.time }
                    }
                }
                if let s = summary {
                    coordinator.showToast(s.detail)
                } else {
                    coordinator.showToast("\(Int(analysis.bpm)) BPM • \(analysis.beats.count) beats")
                }
            } catch {
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    private func runWordLevelCaptions(locale: String) {
        guard let (url, _) = activeVideoOrAudioURL(preferAudio: true) else {
            coordinator.showToast(localization.localized("error.noMedia"))
            return
        }
        let wordsPerCue = captionWordsPerCue
        Task {
            do {
                let cues = try await coordinator.aiEngine.transcribeAudioToSubtitles(
                    mediaURL: url,
                    localeIdentifier: locale,
                    maxWordsPerCue: wordsPerCue
                )
                coordinator.commitEdit(actionName: "Koza Word Captions") { proj in
                    proj.subtitles = cues
                    KozaAutomationEngine.autoPositionSubtitlesSafely(
                        faceTrackResult: coordinator.faceTrackingEngine.lastResult,
                        in: &proj
                    )
                }
                coordinator.showToast("\(cues.count) word-synced captions")
            } catch {
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    private func runSmartFaceTracking() {
        guard let (url, clipID) = activeVideoOrAudioURL(preferAudio: false), let targetClipID = clipID else {
            coordinator.showToast(localization.localized("error.noMedia"))
            return
        }
        let settings = faceSettings
        let canvas = coordinator.project.renderSize
        Task {
            do {
                let result = try await coordinator.faceTrackingEngine.trackFaceAndGenerateKeyframes(
                    in: url,
                    clipID: targetClipID,
                    canvasSize: canvas,
                    settings: settings
                )
                coordinator.commitEdit(actionName: "Smart Face Track") { proj in
                    proj.trackedTargets.append(result.trackedTarget)
                    SmartFaceTrackingEngine.applyToClip(result, clipID: targetClipID, in: &proj.timeline)
                    KozaAutomationEngine.autoPositionSubtitlesSafely(faceTrackResult: result, in: &proj)
                }
                coordinator.showToast("\(result.keyframesX.count) face keyframes generated")
            } catch {
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    private func reapplyFaceManualAdjustments() {
        guard let prev = coordinator.faceTrackingEngine.lastResult,
              let clipID = coordinator.selectedClipID ?? coordinator.project.timeline.tracks.flatMap(\.clips).first?.id else { return }
        let updated = SmartFaceTrackingEngine.buildKeyframes(
            from: prev.trackedTarget,
            canvasSize: coordinator.project.renderSize,
            settings: faceSettings
        )
        coordinator.commitEdit(actionName: "Adjust Face Track Offsets") { proj in
            SmartFaceTrackingEngine.applyToClip(updated, clipID: clipID, in: &proj.timeline)
        }
    }

    private func runSceneDetection(autoSplit: Bool) {
        guard let (url, clipID) = activeVideoOrAudioURL(preferAudio: false), let targetClipID = clipID else {
            coordinator.showToast(localization.localized("error.noMedia"))
            return
        }
        let cutThresh = sceneCutThreshold
        let fps = sceneSampleFPS
        Task {
            do {
                let report = try await coordinator.sceneDetectionEngine.analyzeVideo(
                    at: url,
                    sampleFPS: fps,
                    cutThreshold: cutThresh
                )
                var summary: KozaAutomationSummary?
                coordinator.commitEdit(actionName: autoSplit ? "Koza Scene Split" : "Scene Detection") { proj in
                    summary = KozaAutomationEngine.applySceneAnalysis(
                        report: report,
                        clipID: targetClipID,
                        autoSplit: autoSplit,
                        in: &proj
                    )
                }
                if let s = summary {
                    coordinator.showToast(s.detail)
                }
            } catch {
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    // MARK: - Small UI Helpers

    private func subtitleStyleBinding<T>(_ keyPath: WritableKeyPath<SubtitleStyle, T>) -> Binding<T> {
        Binding(
            get: { coordinator.project.subtitleStyle[keyPath: keyPath] },
            set: { val in
                coordinator.commitEdit(actionName: "Subtitle Style") { $0.subtitleStyle[keyPath: keyPath] = val }
            }
        )
    }

    private func kozaSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(StudioTheme.textSecondary)
                .frame(width: 96, alignment: .leading)
            Slider(value: value, in: range)
                .tint(StudioTheme.gold)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 44, alignment: .trailing)
        }
    }

    private func statPill(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.subheadline.weight(.heavy)).foregroundColor(color)
            Text(title).font(.system(size: 9)).foregroundColor(StudioTheme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(StudioTheme.obsidian)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func autoCard(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(StudioTheme.goldGradient)
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 6)
            .background(StudioTheme.obsidian)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(StudioTheme.panelBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
