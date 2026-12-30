import SwiftUI
import UniformTypeIdentifiers

/// Workspace 10: Project Manager & Studio Settings — Instant Arabic / English language selector,
/// Project CRUD (Create, Open, Duplicate, Rename, Delete, Export/Import `.mxelite`),
/// and Apple Silicon Hardware Diagnostics.
public struct ProjectManagerWorkspaceView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager

    @State private var showingProjectImporter = false
    @State private var renamingProjectID: UUID?
    @State private var renameDraft: String = ""

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Instant Language Switcher (العربية / English)
                VStack(alignment: .leading, spacing: 8) {
                    Text(localization.localized("lang.selector"))
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(StudioTheme.gold)

                    Picker("", selection: $localization.language) {
                        Text("العربية").tag(AppLanguage.arabic)
                        Text("English").tag(AppLanguage.english)
                    }
                    .pickerStyle(.segmented)
                }
                .studioCard()

                // Project Actions Bar
                HStack {
                    Button {
                        coordinator.createNewProject(
                            name: "Studio Project \(coordinator.projectManager.projects.count + 1)",
                            aspectRatio: .landscape16x9
                        )
                    } label: {
                        Label(localization.localized("home.newProject"), systemImage: "plus.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundColor(StudioTheme.obsidian)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(StudioTheme.gold)
                            .clipShape(Capsule())
                    }

                    Button {
                        showingProjectImporter = true
                    } label: {
                        Label(localization.localized("action.import"), systemImage: "square.and.arrow.down")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(StudioTheme.panel)
                            .clipShape(Capsule())
                    }
                    Spacer()
                }

                // Projects List
                ForEach(coordinator.projectManager.projects) { summary in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(summary.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(summary.id == coordinator.project.id ? StudioTheme.goldBright : .white)
                                Text("\(summary.aspectRatio.rawValue) • \(String(format: "%.1fs", summary.duration)) • \(ByteCountFormatter.string(fromByteCount: summary.fileSizeBytes, countStyle: .file))")
                                    .font(.caption2)
                                    .foregroundColor(StudioTheme.textSecondary)
                            }
                            Spacer()
                            Button("Open") {
                                coordinator.openProject(id: summary.id)
                            }
                            .font(.caption.weight(.bold))
                            .foregroundColor(StudioTheme.gold)
                        }

                        if renamingProjectID == summary.id {
                            HStack {
                                TextField("New Name", text: $renameDraft)
                                    .textFieldStyle(.plain)
                                    .padding(6)
                                    .background(StudioTheme.obsidian)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .foregroundColor(.white)
                                Button(localization.localized("action.save")) {
                                    if let updated = try? coordinator.projectManager.renameProject(id: summary.id, newName: renameDraft) {
                                        if coordinator.project.id == updated.id { coordinator.project = updated }
                                    }
                                    renamingProjectID = nil
                                }
                                .font(.caption.weight(.bold))
                                .foregroundColor(StudioTheme.gold)
                            }
                        }

                        HStack(spacing: 14) {
                            Button(localization.localized("action.rename")) {
                                renamingProjectID = summary.id
                                renameDraft = summary.name
                            }
                            Button(localization.localized("action.duplicate")) {
                                _ = try? coordinator.projectManager.duplicateProject(id: summary.id)
                            }
                            Button(localization.localized("action.export")) {
                                if let proj = try? coordinator.projectManager.loadProject(id: summary.id),
                                   let url = try? coordinator.projectManager.exportProjectArchive(proj) {
                                    coordinator.showToast("Exported \(url.lastPathComponent)")
                                }
                            }
                            Spacer()
                            Button(localization.localized("action.delete")) {
                                try? coordinator.projectManager.deleteProject(id: summary.id)
                            }
                            .foregroundColor(StudioTheme.danger)
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(StudioTheme.textSecondary)
                    }
                    .studioCard()
                }

                // Apple Silicon Performance & Thermal Telemetry
                VStack(alignment: .leading, spacing: 6) {
                    Text("Apple Silicon Engine Telemetry")
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.gold)
                    Text("GPU: \(coordinator.performanceMonitor.gpuDeviceName)")
                        .font(.caption2).foregroundColor(.white)
                    Text("Recommended Active Layers: \(coordinator.performanceMonitor.recommendedMaxActiveLayers) • Preview Quality: \(coordinator.performanceMonitor.adaptiveQuality.rawValue.uppercased())")
                        .font(.caption2).foregroundColor(StudioTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .studioCard()
            }
            .padding(12)
        }
        .fileImporter(isPresented: $showingProjectImporter, allowedContentTypes: [.json, .data]) { result in
            if case .success(let url) = result {
                if let imported = try? coordinator.projectManager.importProjectArchive(from: url) {
                    coordinator.project = imported
                    coordinator.showToast("Imported \(imported.name)")
                }
            }
        }
    }
}
