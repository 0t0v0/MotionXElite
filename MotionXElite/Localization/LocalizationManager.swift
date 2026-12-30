import Foundation
import SwiftUI

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case arabic = "ar"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .arabic: return "العربية"
        }
    }

    public var layoutDirection: LayoutDirection {
        self == .arabic ? .rightToLeft : .leftToRight
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }
}

/// Manages instant runtime switching between Arabic (RTL) and English (LTR)
/// without restarting or reinstalling the application.
@MainActor
public final class LocalizationManager: ObservableObject {
    public static let shared = LocalizationManager()

    private let defaultsKey = "motionxelite.selectedLanguage"

    @Published public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: defaultsKey)
            reloadBundle()
        }
    }

    private var activeBundle: Bundle = .main

    private init() {
        if let saved = UserDefaults.standard.string(forKey: defaultsKey),
           let lang = AppLanguage(rawValue: saved) {
            self.language = lang
        } else if Locale.preferredLanguages.first?.hasPrefix("ar") == true {
            self.language = .arabic
        } else {
            self.language = .english
        }
        reloadBundle()
    }

    private func reloadBundle() {
        if let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            activeBundle = bundle
        } else {
            activeBundle = .main
        }
    }

    public func toggleLanguage() {
        language = (language == .arabic) ? .english : .arabic
    }

    public func localized(_ key: String) -> String {
        let value = activeBundle.localizedString(forKey: key, value: nil, table: "Localizable")
        if value != key {
            return value
        }
        return Bundle.main.localizedString(forKey: key, value: key, table: "Localizable")
    }
}

public func L(_ key: String) -> String {
    MainActor.assumeIsolated {
        LocalizationManager.shared.localized(key)
    }
}
