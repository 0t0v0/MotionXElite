import Foundation
import SwiftUI
import PhotosUI
import Combine

public enum StudioWorkspace: String, CaseIterable, Identifiable, Sendable {
    case home
    case editor
    case kozaPro
    case motion
    case vfx
    case color
    case audio
    case studio3d
    case ai
    case export
    case projects

    public var id: String { rawValue }

    public var localizationKey: String { "workspace.\(rawValue)" }

    public var systemImage: String {
        switch self {
        case .home: return "house.fill"
        case .editor: return "film.stack"
        case .kozaPro: return "bolt.badge.film.fill"
        case .motion: return "point.topleft.down.to.point.bottomright.curvepath.fill"
        case .vfx: return "sparkles"
        case .color: return "paintpalette.fill"
        case .audio: return "waveform.circle.fill"
        case .studio3d: return "cube.transparent.fill"
        case .ai: return "wand.and.stars"
        case .export: return "square.and.arrow.up.circle.fill"
        case .projects: return "folder.fill"
        }
    }
}

public enum EditingExperienceMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case simple
    case pro

    public var id: String { rawValue }
    public var localizationKey: String { "mode.\(rawValue)" }
}

/// Central reactive studio coordinator connecting all 11 workspaces (including KOZA PRO STUDIO),
/// all engines, Undo/Redo, Autosave, Media Import, Preview Playback, and Hardware Export.
@MainActor
public final class AppCoordinator: ObservableObject {
    @Published public var activeWorkspace: StudioWorkspace = .home
    @Published public var editingMode: EditingExperienceMode = .pro
    @Published public var project: StudioProject
    @Published public var selectedClipID: UUID?
    @Published public var multiSelectedClipIDs: Set<UUID> = []
    @Published public var isImportingMedia: Bool = false
    @Published public var toastMessage: String?

    public let projectManager: ProjectManager
    public let undoManager = UndoRedoManager()
    public let mediaImporter: MediaImportManager
    public let previewEngine = PreviewPlayerEngine()
    public let performanceMonitor = PerformanceMonitor()
    public let trackingEngine = MotionTrackingEngine()
    public let colorEngine = ColorGradingEngine()
    public let audioEngine = AudioStudioEngine()
    public let aiEngine = AIStudioEngine()
    public let exportEngine = ExportEngine()
    public let beatSyncEngine = SmartBeatSyncEngine()
    public let sceneDetectionEngine = SceneDetectionEngine()
    public let faceTrackingEngine = SmartFaceTrackingEngine()

    private var cancellables = Set<AnyCancellable>()

    public init() {
        let pm = ProjectManager()
        self.projectManager = pm
        self.mediaImporter = MediaImportManager(projectManager: pm)
        if let firstSummary = pm.projects.first, let loaded = try? pm.loadProject(id: firstSummary.id) {
            self.project = loaded
        } else {
            self.project = StudioProject(name: "Studio Project 1")
            try? pm.saveProject(self.project, createBackup: false)
        }

        previewEngine.configure(
            projectProvider: { [weak self] in self?.project ?? StudioProject() },
            mediaURLResolver: { [weak self] asset, preferProxy in
                self?.projectManager.mediaURL(for: asset, preferProxy: preferProxy) ?? URL(fileURLWithPath: asset.relativePath)
            },
            qualityProvider: { [weak self] in self?.performanceMonitor.adaptiveQuality ?? .full }
        )

        forwardChildUpdates()
        projectManager.startAutosave { [weak self] in self?.project }
        previewEngine.renderCurrentFrame()
    }

    private func forwardChildUpdates() {
        let publishers: [AnyPublisher<Void, Never>] = [
            projectManager.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            undoManager.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            mediaImporter.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            previewEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            performanceMonitor.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            trackingEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            audioEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            aiEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            exportEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            beatSyncEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            sceneDetectionEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            faceTrackingEngine.objectWillChange.map { _ in () }.eraseToAnyPublisher()
        ]
        for pub in publishers {
            pub.sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
        }
    }

    public var selectedClip: TimelineClip? {
        guard let id = selectedClipID else { return nil }
        return TimelineEngine.clip(byID: id, in: project.timeline)
    }

    // MARK: - Transactional Editing with Undo/Redo & Live Preview Refresh

    public func commitEdit(actionName: String, _ mutation: (inout StudioProject) -> Void) {
        undoManager.recordState(project, actionName: actionName)
        mutation(&project)
        project.modifiedAt = Date()
        previewEngine.renderCurrentFrame()
    }

    public func undo() {
        if let prev = undoManager.undo(current: project) {
            project = prev
            previewEngine.renderCurrentFrame()
        }
    }

    public func redo() {
        if let next = undoManager.redo(current: project) {
            project = next
            previewEngine.renderCurrentFrame()
        }
    }

    public func saveActiveProject() {
        do {
            try projectManager.saveProject(project, createBackup: true)
            showToast(LocalizationManager.shared.localized("status.saved"))
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func createNewProject(name: String, aspectRatio: AspectRatioPreset, addArabicSampleTitle: Bool = false) {
        do {
            var created = try projectManager.createProject(name: name, aspectRatio: aspectRatio)
            if addArabicSampleTitle {
                var arabicTitle = TextLayer(
                    text: "موشن إكس إيليت — استوديو المونتاج الاحترافي",
                    fontName: "GeezaPro-Bold",
                    fontSize: 64,
                    direction: .rightToLeft,
                    fillColor: .gold,
                    useGradient: true,
                    gradientEndColor: .white,
                    animationPreset: .arabicCalligraphyReveal
                )
                arabicTitle.shadowEnabled = true
                let clip = TimelineClip(
                    name: "عنوان عربي",
                    kind: .graphic,
                    timelineStart: 0,
                    sourceDuration: 5.0,
                    textLayer: arabicTitle
                )
                if let textTrack = created.timeline.tracks.first(where: { $0.type == .text }) {
                    TimelineEngine.addClip(clip, toTrack: textTrack.id, in: &created.timeline)
                }
                try projectManager.saveProject(created, createBackup: false)
            }
            project = created
            undoManager.clear()
            selectedClipID = created.timeline.tracks.flatMap(\.clips).first?.id
            activeWorkspace = .editor
            previewEngine.seek(to: 0)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func openProject(id: UUID) {
        do {
            project = try projectManager.loadProject(id: id)
            undoManager.clear()
            selectedClipID = project.timeline.tracks.flatMap(\.clips).first?.id
            activeWorkspace = .editor
            previewEngine.seek(to: 0)
        } catch {
            showToast(error.localizedDescription)
        }
    }

    public func importPhotosItems(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        isImportingMedia = true
        Task {
            defer { isImportingMedia = false }
            var addedCount = 0
            for item in items {
                do {
                    let asset = try await mediaImporter.importPhotosItem(item)
                    appendImportedAsset(asset)
                    addedCount += 1
                } catch {
                    showToast(error.localizedDescription)
                }
            }
            if addedCount > 0 {
                if activeWorkspace == .home {
                    activeWorkspace = .editor
                }
                showToast(LocalizationManager.shared.localized("status.mediaAdded"))
            }
        }
    }

    public func importMediaURL(_ url: URL) {
        // Stage security-scoped URL synchronously before async Task begins
        let stagedURL: URL
        let shouldDeleteStaged: Bool
        if let staged = try? MediaImportManager.stageSecurityScopedFile(from: url) {
            stagedURL = staged
            shouldDeleteStaged = true
        } else {
            stagedURL = url
            shouldDeleteStaged = false
        }

        isImportingMedia = true
        Task {
            defer { isImportingMedia = false }
            do {
                let asset = try await mediaImporter.importFile(from: stagedURL, deleteSourceAfterCopy: shouldDeleteStaged)
                appendImportedAsset(asset)
                if activeWorkspace == .home {
                    activeWorkspace = .editor
                }
                showToast(LocalizationManager.shared.localized("status.mediaAdded"))
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func appendImportedAsset(_ asset: MediaAsset) {
        let trackType: TrackType = asset.kind == .audio ? .audio : .video
        var addedClipStart = 0.0
        commitEdit(actionName: "Import Media") { proj in
            proj.mediaLibrary.append(asset)
            let clip = TimelineEngine.appendAsset(asset, toTrackType: trackType, in: &proj.timeline)
            self.selectedClipID = clip.id
            addedClipStart = clip.timelineStart
        }
        previewEngine.seek(to: addedClipStart)

        let mediaURL = projectManager.mediaURL(for: asset, preferProxy: false)
        if asset.hasAudio {
            Task {
                _ = try? await audioEngine.extractWaveform(from: mediaURL)
            }
        }
        // Generate 720p editing proxy in background for 4K videos without blocking UI
        if asset.kind == .video && max(asset.naturalWidth, asset.naturalHeight) >= 2160 {
            Task {
                if let proxyPath = try? await mediaImporter.generateProxy(for: mediaURL, assetID: asset.id) {
                    if let idx = self.project.mediaLibrary.firstIndex(where: { $0.id == asset.id }) {
                        self.project.mediaLibrary[idx].proxyRelativePath = proxyPath
                    }
                }
            }
        }
    }

    public func addTitleClip(arabic: Bool) {
        let layer = TextLayer(
            text: arabic ? "موشن إكس إيليت — ١٢٣" : "MOTION X ELITE",
            fontName: arabic ? "GeezaPro-Bold" : "SFProDisplay-Bold",
            fontSize: 68,
            direction: arabic ? .rightToLeft : .leftToRight,
            numeralStyle: arabic ? .easternArabic : .westernArabic,
            fillColor: .white,
            useGradient: true,
            gradientEndColor: .gold,
            animationPreset: arabic ? .arabicCalligraphyReveal : .cinematicFadeUp
        )
        commitEdit(actionName: "Add Title") { proj in
            let textTrackID = proj.timeline.tracks.first(where: { $0.type == .text })?.id
                ?? TimelineEngine.addTrack(to: &proj.timeline, type: .text).id
            let clip = TimelineClip(
                name: arabic ? "عنوان عربي" : "Title Layer",
                kind: .graphic,
                timelineStart: previewEngine.currentTime,
                sourceDuration: 4.0,
                textLayer: layer
            )
            TimelineEngine.addClip(clip, toTrack: textTrackID, in: &proj.timeline)
            selectedClipID = clip.id
        }
    }

    public func startHardwareExport() {
        let pm = self.projectManager
        exportEngine.startExport(project: project) { asset, preferProxy in
            pm.mediaURL(for: asset, preferProxy: preferProxy)
        }
    }

    public func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if self.toastMessage == message {
                self.toastMessage = nil
            }
        }
    }
}
