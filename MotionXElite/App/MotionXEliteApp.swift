import SwiftUI

@main
struct MotionXEliteApp: App {
    @StateObject private var coordinator = AppCoordinator()
    @StateObject private var localization = LocalizationManager.shared

    var body: some Scene {
        WindowGroup {
            MainStudioShellView()
                .environmentObject(coordinator)
                .environmentObject(localization)
                .environment(\.layoutDirection, localization.language.layoutDirection)
                .environment(\.locale, localization.language.locale)
                .preferredColorScheme(.dark)
        }
    }
}
