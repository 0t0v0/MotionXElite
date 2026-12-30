import SwiftUI
import PhotosUI

/// Workspace 1: Home Studio — Cinema onboarding, quick aspect templates, Arabic title starter,
/// unsaved session crash recovery, and recent project launcher.
public struct HomeStudioView: View {
    @EnvironmentObject private var coordinator: AppCoordinator
    @EnvironmentObject private var localization: LocalizationManager
    @State private var newProjectTitle: String = ""
    @State private var selectedAspect: AspectRatioPreset = .landscape16x9
    @State private var homePhotoItems: [PhotosPickerItem] = []

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Hero Studio Card
                VStack(alignment: .leading, spacing: 8) {
                    Text(localization.localized("home.welcome"))
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(StudioTheme.goldGradient)
                    Text(localization.localized("home.tagline"))
                        .font(.subheadline)
                        .foregroundColor(StudioTheme.textSecondary)

                    // Direct 1-Tap Video/Photo Import from iPhone Photos Library
                    PhotosPicker(
                        selection: $homePhotoItems,
                        maxSelectionCount: 10,
                        matching: .any(of: [.videos, .images]),
                        photoLibrary: .shared()
                    ) {
                        HStack {
                            Image(systemName: "video.badge.plus")
                                .font(.system(size: 18, weight: .bold))
                            Text("\(localization.localized("action.importMedia")) — \(localization.localized("action.importFromPhotos"))")
                                .font(.subheadline.weight(.bold))
                        }
                        .foregroundColor(StudioTheme.obsidian)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(StudioTheme.goldGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .onChange(of: homePhotoItems) { _, newItems in
                        guard !newItems.isEmpty else { return }
                        coordinator.importPhotosItems(newItems)
                        homePhotoItems = []
                    }
                    .padding(.top, 4)

                    HStack(spacing: 10) {
                        TextField(localization.localized("home.newProject"), text: $newProjectTitle)
                            .textFieldStyle(.plain)
                            .padding(10)
                            .background(StudioTheme.obsidian)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .foregroundColor(.white)

                        Picker("", selection: $selectedAspect) {
                            ForEach(AspectRatioPreset.allCases) { ratio in
                                Text(ratio.rawValue).tag(ratio)
                            }
                        }
                        .tint(StudioTheme.gold)

                        Button {
                            let name = newProjectTitle.isEmpty ? "Project \(coordinator.projectManager.projects.count + 1)" : newProjectTitle
                            coordinator.createNewProject(name: name, aspectRatio: selectedAspect)
                            newProjectTitle = ""
                        } label: {
                            Text(localization.localized("action.create"))
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(StudioTheme.obsidian)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(StudioTheme.goldGradient)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.top, 4)
                }
                .studioCard()

                // Crash Recovery Banner
                if coordinator.projectManager.hasRecoverableSession {
                    HStack {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .foregroundColor(StudioTheme.goldBright)
                        Text(localization.localized("home.recoverSession"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Button(localization.localized("action.apply")) {
                            if let recovered = try? coordinator.projectManager.recoverLastSession() {
                                coordinator.project = recovered
                                coordinator.activeWorkspace = .editor
                                coordinator.previewEngine.renderCurrentFrame()
                            }
                        }
                        .foregroundColor(StudioTheme.gold)
                    }
                    .studioCard()
                }

                // Quick Templates (Simple & Pro)
                Text(localization.localized("home.quickTemplates"))
                    .font(.headline)
                    .foregroundColor(.white)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    templateCard(
                        title: localization.localized("home.template.cinematic"),
                        icon: "film",
                        ratio: .landscape16x9,
                        arabicSample: false
                    )
                    templateCard(
                        title: localization.localized("home.template.reels"),
                        icon: "iphone",
                        ratio: .portrait9x16,
                        arabicSample: false
                    )
                    templateCard(
                        title: localization.localized("home.template.square"),
                        icon: "square.fill",
                        ratio: .square1x1,
                        arabicSample: false
                    )
                    templateCard(
                        title: localization.localized("home.template.arabicTitle"),
                        icon: "character.textbox.ar",
                        ratio: .landscape16x9,
                        arabicSample: true
                    )
                }

                // Recent Projects
                Text(localization.localized("home.recentProjects"))
                    .font(.headline)
                    .foregroundColor(.white)

                VStack(spacing: 10) {
                    ForEach(coordinator.projectManager.projects) { summary in
                        Button {
                            coordinator.openProject(id: summary.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(summary.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundColor(.white)
                                    Text("\(summary.aspectRatio.rawValue) • \(String(format: "%.1fs", summary.duration)) • \(summary.clipCount) clips")
                                        .font(.caption)
                                        .foregroundColor(StudioTheme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.forward")
                                    .foregroundColor(StudioTheme.gold)
                            }
                            .studioCard()
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
    }

    private func templateCard(title: String, icon: String, ratio: AspectRatioPreset, arabicSample: Bool) -> some View {
        Button {
            coordinator.createNewProject(name: title, aspectRatio: ratio, addArabicSampleTitle: arabicSample)
        } label: {
            VStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 26))
                    .foregroundStyle(StudioTheme.goldGradient)
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .studioCard()
        }
        .buttonStyle(.plain)
    }
}
