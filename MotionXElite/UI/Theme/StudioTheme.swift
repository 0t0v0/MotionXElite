import SwiftUI

public enum StudioTheme {
    // Dark Cinematic Obsidian, Graphite & Champagne Gold palette
    public static let obsidian = Color(red: 0.047, green: 0.051, blue: 0.059)
    public static let graphite = Color(red: 0.086, green: 0.094, blue: 0.114)
    public static let panel = Color(red: 0.122, green: 0.133, blue: 0.161)
    public static let panelBorder = Color.white.opacity(0.08)
    public static let gold = Color(red: 0.851, green: 0.686, blue: 0.298)
    public static let goldBright = Color(red: 0.96, green: 0.82, blue: 0.46)
    public static let textPrimary = Color.white
    public static let textSecondary = Color(white: 0.68)
    public static let danger = Color(red: 0.92, green: 0.28, blue: 0.30)
    public static let emerald = Color(red: 0.22, green: 0.78, blue: 0.56)

    public static var goldGradient: LinearGradient {
        LinearGradient(colors: [goldBright, gold], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

public struct StudioCardModifier: ViewModifier {
    public func body(content: Content) -> some View {
        content
            .padding(12)
            .background(StudioTheme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(StudioTheme.panelBorder, lineWidth: 1)
            )
    }
}

public extension View {
    func studioCard() -> some View {
        modifier(StudioCardModifier())
    }
}

public struct StudioActionChip: View {
    let title: String
    let systemImage: String
    var isActive: Bool = false
    let action: () -> Void

    public init(title: String, systemImage: String, isActive: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.isActive = isActive
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? StudioTheme.obsidian : StudioTheme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(isActive ? StudioTheme.gold : StudioTheme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isActive ? StudioTheme.goldBright : StudioTheme.panelBorder, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
