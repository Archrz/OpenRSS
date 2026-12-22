import SwiftUI

enum Style {
    static let space4: CGFloat = 4
    static let space8: CGFloat = 8
    static let space16: CGFloat = 16
    static let space24: CGFloat = 24
    static let space32: CGFloat = 32
    static let radius: CGFloat = 8
    static let rowHeight: CGFloat = 24
    static let barHeight: CGFloat = 32
    static let titlebar: CGFloat = 52
    static let hairline: CGFloat = 1
    static let washSoft = 0.10
    static let washStrong = 0.18

    static func clipboardURL(_ text: String?) -> String? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isWhitespace),
            let url = URL(string: trimmed),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            url.host?.isEmpty == false
        else { return nil }
        return trimmed
    }
}

extension Style {
    private static func adaptive(dark: Int, light: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark =
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
    }

    static let surfaceDark = 0x1C1C1E
    static let surfaceLight = 0xFFFFFF
    static let surfaceColor = adaptive(dark: surfaceDark, light: surfaceLight)

    static func css(_ hex: Int) -> String { String(format: "#%06x", hex) }
    static let paneColor = adaptive(dark: 0x131315, light: 0xF3F3F5)
    static let surface = Color(nsColor: surfaceColor)
    static let pane = Color(nsColor: paneColor)
}

struct BarButton: View {
    let icon: String
    let help: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.ui(13))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(help)
    }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(Color.primary.opacity(Style.washSoft)).frame(
            height: Style.hairline)
    }
}

struct SidebarRow<Content: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            content
                .padding(.horizontal, Style.space8)
                .frame(
                    maxWidth: .infinity, minHeight: Style.rowHeight,
                    alignment: .leading
                )
                .background(
                    RoundedRectangle(cornerRadius: Style.radius)
                        .fill(
                            selected
                                ? Color.accentColor.opacity(Style.washStrong)
                                : hovering
                                    ? Color.accentColor.opacity(Style.washSoft)
                                    : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct CountText: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Text("\(count)").font(.ui(11)).monospacedDigit().foregroundStyle(
                .secondary)
        }
    }
}
