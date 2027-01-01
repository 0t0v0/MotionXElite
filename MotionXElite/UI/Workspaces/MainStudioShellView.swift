import SwiftUI
import UniformTypeIdentifiers

/// Top-level studio shell hosting the header toolbar (Undo/Redo, Save, Simple/Pro toggle,
/// Instant Arabic/English language switcher, Media Importer), active workspace content,
/// and the 10-workspace bottom navigation dock.
public struct MainStudioShellView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager
    @State private var showingMediaImporter = false

    public init() {}

    public var body: some View {
        ZStack(alignment: .top) {
            StudioTheme.obsidian.ignoresSafeArea()

            VStack(spacing: 0) {
                topStudioBar

                Divider().background(StudioTheme.panelBorder)

                Group {
                    switch coordinator.activeWorkspace {
                    case .home: HomeStudioView()
                    case .editor: VideoEditorWorkspaceView(showingMediaImporter: $showingMediaImporter)
                    case .kozaPro: KozaProStudioWorkspaceView(showingMediaImporter: $showingMediaImporter)
                    case .motion: MotionGraphicsWorkspaceView()
                    case .vfx: VFXStudioWorkspaceView()
                    case .color: ColorStudioWorkspaceView()
                    case .audio: AudioStudioWorkspaceView()
                    case .studio3d: Studio3DWorkspaceView()
                    case .ai: AIStudioWorkspaceView()
                    case .export: ExportCenterWorkspaceView()
                    case .projects: ProjectManagerWorkspaceView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().background(StudioTheme.panelBorder)

                workspaceDock
            }

            if coordinator.isImportingMedia {
                HStack(spacing: 8) {
                    ProgressView().tint(StudioTheme.obsidian)
                    Text(localization.localized("status.importingMedia"))
                        .font(.caption.weight(.bold))
                        .foregroundColor(StudioTheme.obsidian)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(StudioTheme.goldBright)
                .clipShape(Capsule())
                .shadow(radius: 8)
                .padding(.top, 56)
            } else if let toast = coordinator.toastMessage {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(StudioTheme.obsidian)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(StudioTheme.goldBright)
                    .clipShape(Capsule())
                    .shadow(radius: 8)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: coordinator.toastMessage)
        .fileImporter(
            isPresented: $showingMediaImporter,
            allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie, .image, .audio],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                for url in urls {
                    coordinator.importMediaURL(url)
                }
            case .failure(let error):
                coordinator.showToast(error.localizedDescription)
            }
        }
    }

    private var topStudioBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "aperture")
                    .foregroundStyle(StudioTheme.goldGradient)
                    .font(.system(size: 18, weight: .bold))
                Text("MOTION X")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                Text("ELITE")
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundColor(StudioTheme.gold)
            }

            Spacer()

            // Simple / Pro Mode Switcher
            Picker("", selection: $coordinator.editingMode) {
                Text(localization.localized("mode.simple")).tag(EditingExperienceMode.simple)
                Text(localization.localized("mode.pro")).tag(EditingExperienceMode.pro)
            }
            .pickerStyle(.segmented)
            .frame(width: 118)

            // Instant Arabic / English Switcher
            Button {
                localization.toggleLanguage()
            } label: {
                Text(localization.language == .arabic ? "EN" : "عربي")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(StudioTheme.goldBright)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(StudioTheme.panel)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(StudioTheme.gold.opacity(0.6), lineWidth: 1))
            }

            // Undo / Redo / Save
            Button { coordinator.undo() } label: {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(!coordinator.undoManager.canUndo)
            .foregroundColor(coordinator.undoManager.canUndo ? .white : StudioTheme.textSecondary.opacity(0.4))

            Button { coordinator.redo() } label: {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(!coordinator.undoManager.canRedo)
            .foregroundColor(coordinator.undoManager.canRedo ? .white : StudioTheme.textSecondary.opacity(0.4))

            Button { coordinator.saveActiveProject() } label: {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(StudioTheme.gold)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(StudioTheme.graphite)
    }

    private var workspaceDock: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(StudioWorkspace.allCases) { ws in
                    let isSelected = coordinator.activeWorkspace == ws
                    Button {
                        coordinator.activeWorkspace = ws
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: ws.systemImage)
                                .font(.system(size: 15, weight: .semibold))
                            Text(localization.localized(ws.localizationKey))
                                .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                                .lineLimit(1)
                        }
                        .foregroundColor(isSelected ? StudioTheme.obsidian : StudioTheme.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isSelected ? StudioTheme.gold : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(StudioTheme.graphite)
    }
}
