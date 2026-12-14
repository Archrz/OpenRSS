import SwiftUI

extension SettingsView {
    @ViewBuilder
    var appearanceSection: some View {
        heading(.appearance, "Theme")
        row(
            .appearance, "Theme Mode",
            "Follow the system, or always use light or dark."
        ) {
            choice($appearance, [("System", 0), ("Light", 1), ("Dark", 2)])
        }
        heading(.appearance, "Article List")
        row(.appearance, "Compact List", "Smaller rows with one-line titles.") {
            switchToggle($compact)
        }
        row(.appearance, "Show Summaries", "A short preview under each title.")
        {
            switchToggle($showSummaries).disabled(compact)
        }
        row(.appearance, "Sort Order", "Which end of the list comes first.") {
            choice(
                $sortOrder,
                [("Newest first", "newest"), ("Oldest first", "oldest")])
        }
        readerRows
    }

    @ViewBuilder
    private var readerRows: some View {
        heading(.appearance, "Reader")
        row(
            .appearance, "Reader Font",
            "Typeface of the article text in the reader."
        ) {
            choice(
                $readerFont,
                [("Sans", "sans"), ("Serif", "serif"), ("Mono", "mono")])
        }
        row(.appearance, "Text Size", "Size of the article text in the reader.")
        {
            HStack(spacing: 8) {
                Button("Smaller", systemImage: "minus") {
                    textSize = max(13, textSize - 1)
                }
                .disabled(textSize <= 13)
                Text("\(textSize) pt").monospacedDigit().frame(width: 48)
                Button("Larger", systemImage: "plus") {
                    textSize = min(26, textSize + 1)
                }
                .disabled(textSize >= 26)
            }
            .buttonStyle(.bordered)
            .labelStyle(.iconOnly)
        }
        row(
            .appearance, "Article Width",
            "How wide the article text can grow. Full uses all the space."
        ) {
            choice(
                $readerWidth,
                [
                    ("Narrow", 560), ("Medium", 720), ("Wide", 900),
                    ("Wider", 1100), ("Full", 0),
                ])
        }
    }
}
