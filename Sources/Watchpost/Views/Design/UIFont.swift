import AppKit
import SwiftUI

extension Font {
    private static let family = [
        "JetBrainsMono Nerd Font Mono", "JetBrains Mono",
    ]
    .first { NSFontManager.shared.availableFontFamilies.contains($0) }

    static func ui(_ size: CGFloat = 13, _ weight: Font.Weight = .regular)
        -> Font
    {
        guard let family else {
            return .system(size: size, design: .monospaced).weight(weight)
        }
        return .custom(family, size: size).weight(weight)
    }
}
