import SwiftUI
import PhotosUI

/// Workspace 2: Video Editor — Full multi-track editing studio supporting Simple & Pro modes,
/// Split, Trim, Ripple, Reverse, Freeze Frame, Speed & Speed Ramping + Optical Flow,
/// Grouping, Pre-Compositions, Aspect Ratio, Transitions, Crop, Position, Scale, and Rotation.
public struct VideoEditorWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager
    @Binding public var showingMediaImporter: Bool

    @State private var selectedTransition: TransitionType = .crossDissolve
    @State private var selectedPhotoItems: [PhotosPickerItem] = []

    public init(showingMediaImporter: Binding<Bool>) {
        self._showingMediaImporter = showingMediaImporter
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                PreviewCanvasView()

                MultiTrackTimelineView()

                // Primary Editing Toolstrip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        PhotosPicker(
                            selection: $selectedPhotoItems,
                            maxSelectionCount: 10,
                            matching: .any(of: [.videos, .images]),
                            photoLibrary: .shared()
                        ) {
                            VStack(spacing: 4) {
                                Image(systemName: "photo.on.rectangle.angled")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(localization.localized("action.importFromPhotos"))
                                    .font(.system(size: 11, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundColor(StudioTheme.obsidian)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(StudioTheme.goldGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .onChange(of: selectedPhotoItems) { _, newItems in
                            guard !newItems.isEmpty else { return }
                            coordinator.importPhotosItems(newItems)
                            selectedPhotoItems = []
                        }

                        StudioActionChip(title: localization.localized("action.importFromFiles"), systemImage: "folder.badge.plus") {
                            showingMediaImporter = true
                        }
                        StudioActionChip(title: localization.localized("action.addArabicTitle"), systemImage: "textformat.alt") {
                            coordinator.addTitleClip(arabic: localization.language == .arabic)
                        }
                        StudioActionChip(title: localization.localized("editor.split"), systemImage: "scissors") {
                            guard let id = coordinator.selectedClipID else { return }
                            coordinator.commitEdit(actionName: "Split Clip") { proj in
                                _ = TimelineEngine.splitClip(clipID: id, at: coordinator.previewEngine.currentTime, in: &proj.timeline)
                            }
                        }
                        StudioActionChip(title: localization.localized("action.duplicate"), systemImage: "doc.on.doc") {
                            guard let id = coordinator.selectedClipID else { return }
                            coordinator.commitEdit(actionName: "Duplicate Clip") { proj in
                                _ = TimelineEngine.duplicateClip(clipID: id, in: &proj.timeline)
                            }
                        }
                        StudioActionChip(title: localization.localized("editor.reverse"), systemImage: "arrow.uturn.backward.circle", isActive: coordinator.selectedClip?.isReversed == true) {
                            guard let id = coordinator.selectedClipID else { return }
                            coordinator.commitEdit(actionName: "Reverse Clip") { proj in
                                TimelineEngine.toggleReverse(clipID: id, in: &proj.timeline)
                            }
                        }
                        StudioActionChip(title: localization.localized("editor.freeze"), systemImage: "snowflake") {
                            guard let id = coordinator.selectedClipID else { return }
                            coordinator.commitEdit(actionName: "Freeze Frame") { proj in
                                _ = TimelineEngine.insertFreezeFrame(clipID: id, at: coordinator.previewEngine.currentTime, in: &proj.timeline)
                            }
                        }
                        StudioActionChip(title: localization.localized("editor.ripple"), systemImage: "arrow.left.and.right.square", isActive: coordinator.project.timeline.rippleEditEnabled) {
                            coordinator.commitEdit(actionName: "Toggle Ripple") { proj in
                                proj.timeline.rippleEditEnabled.toggle()
                            }
                        }
                        StudioActionChip(title: localization.localized("editor.proxyMedia"), systemImage: "bolt.shield", isActive: coordinator.project.timeline.useProxyMedia) {
                            coordinator.commitEdit(actionName: "Toggle Proxy") { proj in
                                proj.timeline.useProxyMedia.toggle()
                            }
                        }
                        if coordinator.editingMode == .pro {
                            StudioActionChip(title: localization.localized("editor.precomp"), systemImage: "square.stack.3d.up") {
                                guard let id = coordinator.selectedClipID else { return }
                                coordinator.commitEdit(actionName: "Pre-Compose") { proj in
                                    _ = TimelineEngine.createPreComposition(from: [id], name: "Pre-Comp", in: &proj)
                                }
                            }
                        }
                        StudioActionChip(title: localization.localized("action.delete"), systemImage: "trash") {
                            guard let id = coordinator.selectedClipID else { return }
                            coordinator.commitEdit(actionName: "Delete Clip") { proj in
                                TimelineEngine.deleteClip(clipID: id, in: &proj.timeline)
                            }
                            coordinator.selectedClipID = nil
                        }
                    }
                    .padding(.horizontal, 4)
                }

                // Aspect Ratio & Canvas Controls
                HStack {
                    Text(localization.localized("editor.aspectRatio"))
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { coordinator.project.aspectRatio },
                        set: { newRatio in
                            coordinator.commitEdit(actionName: "Aspect Ratio") { $0.aspectRatio = newRatio }
                        }
                    )) {
                        ForEach(AspectRatioPreset.allCases) { ratio in
                            Text(ratio.rawValue).tag(ratio)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                }
                .studioCard()

                // Selected Clip Inspector (Speed, Speed Ramp, Transitions, Transform & Crop)
                if let clip = coordinator.selectedClip {
                    clipInspector(clip: clip)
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
    }

    private func clipInspector(clip: TimelineClip) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Speed & Speed Ramp + Optical Flow
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("\(localization.localized("editor.speed")): \(String(format: "%.2fx", clip.speed))")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                    Spacer()
                    Toggle(localization.localized("editor.opticalFlow"), isOn: Binding(
                        get: { clip.useOpticalFlow },
                        set: { val in
                            coordinator.commitEdit(actionName: "Optical Flow") { proj in
                                TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.useOpticalFlow = val }
                            }
                        }
                    ))
                    .labelsHidden()
                    Text(localization.localized("editor.opticalFlow"))
                        .font(.caption2)
                        .foregroundColor(StudioTheme.textSecondary)
                }
                Slider(value: Binding(
                    get: { clip.speed },
                    set: { newSpeed in
                        coordinator.commitEdit(actionName: "Clip Speed") { proj in
                            TimelineEngine.setSpeed(clipID: clip.id, speed: newSpeed, useOpticalFlow: clip.useOpticalFlow, in: &proj.timeline)
                        }
                    }
                ), in: 0.2...8.0)
                .tint(StudioTheme.gold)

                HStack(spacing: 8) {
                    Button(localization.localized("editor.speedRamp")) {
                        let ramp: [SpeedRampPoint] = [
                            SpeedRampPoint(normalizedTime: 0.0, speed: 1.0),
                            SpeedRampPoint(normalizedTime: 0.35, speed: 3.5),
                            SpeedRampPoint(normalizedTime: 0.65, speed: 0.4),
                            SpeedRampPoint(normalizedTime: 1.0, speed: 1.0)
                        ]
                        coordinator.commitEdit(actionName: "Speed Ramp") { proj in
                            TimelineEngine.applySpeedRamp(clipID: clip.id, points: ramp, useOpticalFlow: true, in: &proj.timeline)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudioTheme.gold)
                    .clipShape(Capsule())

                    Button(localization.localized("editor.trimStart")) {
                        coordinator.commitEdit(actionName: "Trim In") { proj in
                            TimelineEngine.trimClipLeading(clipID: clip.id, deltaSeconds: 0.25, in: &proj.timeline)
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudioTheme.obsidian)
                    .clipShape(Capsule())

                    Button(localization.localized("editor.trimEnd")) {
                        coordinator.commitEdit(actionName: "Trim Out") { proj in
                            TimelineEngine.trimClipTrailing(clipID: clip.id, deltaSeconds: -0.25, in: &proj.timeline)
                        }
                    }
                    .font(.caption)
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(StudioTheme.obsidian)
                    .clipShape(Capsule())
                }
            }
            .studioCard()

            // Transitions Library Selector
            VStack(alignment: .leading, spacing: 8) {
                Text(localization.localized("editor.transitions"))
                    .font(.caption.weight(.bold))
                    .foregroundColor(StudioTheme.gold)
                HStack {
                    Picker("", selection: $selectedTransition) {
                        ForEach(TransitionType.allCases) { t in
                            Text(localization.localized(t.localizationKey)).tag(t)
                        }
                    }
                    .tint(StudioTheme.gold)
                    Spacer()
                    Button(localization.localized("action.apply")) {
                        coordinator.commitEdit(actionName: "Apply Transition") { proj in
                            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                $0.transitionIn = TransitionPlacement(type: selectedTransition, duration: 0.6)
                            }
                        }
                    }
                    .font(.caption.weight(.bold))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(StudioTheme.gold)
                    .clipShape(Capsule())
                }
            }
            .studioCard()

            // Transform & Crop Sliders
            VStack(alignment: .leading, spacing: 8) {
                transformSlider(label: localization.localized("keyframe.prop.scaleX"), value: clip.transform.scaleX, range: 0.1...4.0) { v in
                    coordinator.commitEdit(actionName: "Scale") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                            $0.transform.scaleX = v; $0.transform.scaleY = v
                        }
                    }
                }
                transformSlider(label: localization.localized("keyframe.prop.rotationZ"), value: clip.transform.rotationZ, range: -180...180) { v in
                    coordinator.commitEdit(actionName: "Rotate") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.transform.rotationZ = v }
                    }
                }
                transformSlider(label: localization.localized("keyframe.prop.positionX"), value: clip.transform.positionX, range: -600...600) { v in
                    coordinator.commitEdit(actionName: "Position X") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.transform.positionX = v }
                    }
                }
                transformSlider(label: localization.localized("keyframe.prop.positionY"), value: clip.transform.positionY, range: -600...600) { v in
                    coordinator.commitEdit(actionName: "Position Y") { proj in
                        TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) { $0.transform.positionY = v }
                    }
                }
                if coordinator.editingMode == .pro {
                    transformSlider(label: localization.localized("editor.crop"), value: clip.transform.crop.left, range: 0...0.45) { v in
                        coordinator.commitEdit(actionName: "Crop") { proj in
                            TimelineEngine.mutateClip(clipID: clip.id, in: &proj.timeline) {
                                $0.transform.crop = CropRect(left: v, right: v, top: v, bottom: v)
                            }
                        }
                    }
                }
            }
            .studioCard()
        }
    }

    private func transformSlider(label: String, value: Double, range: ClosedRange<Double>, onChange: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(StudioTheme.textSecondary)
                .frame(width: 90, alignment: .leading)
            Slider(value: Binding(get: { value }, set: onChange), in: range)
                .tint(StudioTheme.gold)
            Text(String(format: "%.2f", value))
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(.white)
                .frame(width: 44, alignment: .trailing)
        }
    }
}
