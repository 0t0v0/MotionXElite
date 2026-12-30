import Foundation
import Combine

public struct ProjectSummary: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var modifiedAt: Date
    public var aspectRatio: AspectRatioPreset
    public var duration: Double
    public var clipCount: Int
    public var fileSizeBytes: Int64
}

/// Manages structured `.mxelite` project persistence, autosave, rolling backups, crash recovery, and import/export.
@MainActor
public final class ProjectManager: ObservableObject {
    @Published public private(set) var projects: [ProjectSummary] = []
    @Published public private(set) var lastAutosaveDate: Date?
    @Published public private(set) var hasRecoverableSession: Bool = false
    @Published public private(set) var customPresets: [StudioPreset] = []

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var autosaveTimer: Timer?

    public let rootDirectory: URL
    public let projectsDirectory: URL
    public let backupsDirectory: URL
    public let recoveryFileURL: URL
    public let presetsFileURL: URL
    public let mediaDirectory: URL
    public let customFontsDirectory: URL
    public let lutsDirectory: URL

    public init(baseDirectory: URL? = nil) {
        let base = baseDirectory ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("MotionXElite", isDirectory: true)
        self.rootDirectory = base
        self.projectsDirectory = base.appendingPathComponent("Projects", isDirectory: true)
        self.backupsDirectory = base.appendingPathComponent("Backups", isDirectory: true)
        self.mediaDirectory = base.appendingPathComponent("Media", isDirectory: true)
        self.customFontsDirectory = base.appendingPathComponent("CustomFonts", isDirectory: true)
        self.lutsDirectory = base.appendingPathComponent("LUTs", isDirectory: true)
        self.recoveryFileURL = base.appendingPathComponent("Recovery/active_session.mxelite")
        self.presetsFileURL = base.appendingPathComponent("Presets/custom_presets.json")

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        ensureDirectories()
        refreshProjectList()
        loadPresets()
        checkRecoverableSession()
    }

    private func ensureDirectories() {
        let dirs = [
            rootDirectory, projectsDirectory, backupsDirectory,
            mediaDirectory, customFontsDirectory, lutsDirectory,
            recoveryFileURL.deletingLastPathComponent(),
            presetsFileURL.deletingLastPathComponent()
        ]
        for dir in dirs {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    public func projectFileURL(for id: UUID) -> URL {
        projectsDirectory.appendingPathComponent("\(id.uuidString).mxelite")
    }

    public nonisolated func mediaURL(for asset: MediaAsset, preferProxy: Bool = false) -> URL {
        if preferProxy, let proxy = asset.proxyRelativePath {
            let proxyURL = rootDirectory.appendingPathComponent(proxy)
            if FileManager.default.fileExists(atPath: proxyURL.path) {
                return proxyURL
            }
        }
        return rootDirectory.appendingPathComponent(asset.relativePath)
    }

    // MARK: - CRUD Operations

    @discardableResult
    public func createProject(
        name: String,
        aspectRatio: AspectRatioPreset = .landscape16x9,
        frameRate: Double = 30.0,
        colorSpace: ColorSpaceMode = .rec709
    ) throws -> StudioProject {
        var project = StudioProject(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Project" : name,
            aspectRatio: aspectRatio,
            frameRate: frameRate,
            colorSpace: colorSpace
        )
        project.modifiedAt = Date()
        try saveProject(project, createBackup: false)
        return project
    }

    public func saveProject(_ project: StudioProject, createBackup: Bool = true) throws {
        var updated = project
        updated.modifiedAt = Date()
        let data = try encoder.encode(updated)
        let targetURL = projectFileURL(for: updated.id)
        try data.write(to: targetURL, options: [.atomic])

        if createBackup {
            try createRollingBackup(for: updated, encodedData: data)
        }
        lastAutosaveDate = Date()
        refreshProjectList()
    }

    public func loadProject(id: UUID) throws -> StudioProject {
        let data = try Data(contentsOf: projectFileURL(for: id))
        return try decoder.decode(StudioProject.self, from: data)
    }

    @discardableResult
    public func duplicateProject(id: UUID, copySuffix: String = "Copy") throws -> StudioProject {
        var duplicated = try loadProject(id: id)
        duplicated.id = UUID()
        duplicated.name = "\(duplicated.name) \(copySuffix)"
        duplicated.createdAt = Date()
        duplicated.modifiedAt = Date()
        try saveProject(duplicated, createBackup: false)
        return duplicated
    }

    public func renameProject(id: UUID, newName: String) throws -> StudioProject {
        var project = try loadProject(id: id)
        project.name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        try saveProject(project, createBackup: false)
        return project
    }

    public func deleteProject(id: UUID) throws {
        let url = projectFileURL(for: id)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        refreshProjectList()
    }

    // MARK: - Autosave & Crash Recovery

    public func startAutosave(interval: TimeInterval = 20.0, provider: @escaping () -> StudioProject?) {
        autosaveTimer?.invalidate()
        autosaveTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let active = provider() else { return }
                try? self.writeRecoverySnapshot(active)
                try? self.saveProject(active, createBackup: true)
            }
        }
    }

    public func stopAutosave() {
        autosaveTimer?.invalidate()
        autosaveTimer = nil
    }

    public func writeRecoverySnapshot(_ project: StudioProject) throws {
        let data = try encoder.encode(project)
        try data.write(to: recoveryFileURL, options: [.atomic])
        hasRecoverableSession = true
    }

    public func recoverLastSession() throws -> StudioProject {
        let data = try Data(contentsOf: recoveryFileURL)
        return try decoder.decode(StudioProject.self, from: data)
    }

    public func clearRecoverySnapshot() {
        try? fileManager.removeItem(at: recoveryFileURL)
        hasRecoverableSession = false
    }

    private func checkRecoverableSession() {
        hasRecoverableSession = fileManager.fileExists(atPath: recoveryFileURL.path)
    }

    private func createRollingBackup(for project: StudioProject, encodedData: Data) throws {
        let projectBackupDir = backupsDirectory.appendingPathComponent(project.id.uuidString, isDirectory: true)
        try fileManager.createDirectory(at: projectBackupDir, withIntermediateDirectories: true)
        let timestamp = Int(Date().timeIntervalSince1970)
        let backupURL = projectBackupDir.appendingPathComponent("backup_\(timestamp).mxelite")
        try encodedData.write(to: backupURL, options: [.atomic])

        // Keep only the 10 most recent backups per project
        let existing = (try? fileManager.contentsOfDirectory(
            at: projectBackupDir,
            includingPropertiesForKeys: [.creationDateKey],
            options: .skipsHiddenFiles
        )) ?? []
        let sorted = existing.sorted { $0.lastPathComponent > $1.lastPathComponent }
        if sorted.count > 10 {
            for obsolete in sorted.dropFirst(10) {
                try? fileManager.removeItem(at: obsolete)
            }
        }
    }

    // MARK: - Project File Import / Export

    public func exportProjectArchive(_ project: StudioProject) throws -> URL {
        let safeName = project.name.replacingOccurrences(of: "/", with: "_")
        let exportURL = fileManager.temporaryDirectory.appendingPathComponent("\(safeName).mxelite")
        let data = try encoder.encode(project)
        try data.write(to: exportURL, options: [.atomic])
        return exportURL
    }

    public func importProjectArchive(from url: URL) throws -> StudioProject {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        var imported = try decoder.decode(StudioProject.self, from: data)
        imported.id = UUID()
        imported.modifiedAt = Date()
        try saveProject(imported, createBackup: false)
        return imported
    }

    // MARK: - Custom Presets

    public func savePreset(_ preset: StudioPreset) {
        if let idx = customPresets.firstIndex(where: { $0.id == preset.id }) {
            customPresets[idx] = preset
        } else {
            customPresets.insert(preset, at: 0)
        }
        persistPresets()
    }

    public func duplicatePreset(_ preset: StudioPreset) {
        var copy = preset
        copy.id = UUID()
        copy.name = "\(preset.name) Copy"
        copy.createdAt = Date()
        savePreset(copy)
    }

    public func deletePreset(id: UUID) {
        customPresets.removeAll { $0.id == id }
        persistPresets()
    }

    public func exportPreset(_ preset: StudioPreset) throws -> URL {
        let url = fileManager.temporaryDirectory.appendingPathComponent("\(preset.name).mxpreset")
        let data = try encoder.encode(preset)
        try data.write(to: url, options: [.atomic])
        return url
    }

    public func importPreset(from url: URL) throws -> StudioPreset {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        var preset = try decoder.decode(StudioPreset.self, from: data)
        preset.id = UUID()
        savePreset(preset)
        return preset
    }

    private func loadPresets() {
        guard let data = try? Data(contentsOf: presetsFileURL),
              let decoded = try? decoder.decode([StudioPreset].self, from: data) else {
            customPresets = []
            return
        }
        customPresets = decoded
    }

    private func persistPresets() {
        if let data = try? encoder.encode(customPresets) {
            try? data.write(to: presetsFileURL, options: [.atomic])
        }
    }

    public func refreshProjectList() {
        let urls = (try? fileManager.contentsOfDirectory(
            at: projectsDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: .skipsHiddenFiles
        )) ?? []

        var summaries: [ProjectSummary] = []
        for url in urls where url.pathExtension == "mxelite" {
            guard let data = try? Data(contentsOf: url),
                  let project = try? decoder.decode(StudioProject.self, from: data) else { continue }
            let attrs = try? fileManager.attributesOfItem(atPath: url.path)
            let size = (attrs?[.size] as? Int64) ?? Int64(data.count)
            let clips = project.timeline.tracks.reduce(0) { $0 + $1.clips.count }
            summaries.append(ProjectSummary(
                id: project.id,
                name: project.name,
                modifiedAt: project.modifiedAt,
                aspectRatio: project.aspectRatio,
                duration: project.duration,
                clipCount: clips,
                fileSizeBytes: size
            ))
        }
        projects = summaries.sorted { $0.modifiedAt > $1.modifiedAt }
    }
}
