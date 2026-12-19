import SwiftUI

extension SettingsView {
    @ViewBuilder
    var generalSection: some View {
        heading(.general, "Behavior")
        row(
            .general, "Refresh", "How often feeds are checked for new articles."
        ) {
            choice(
                $refreshMinutes,
                [
                    ("Manual", 0), ("15 minutes", 15), ("30 minutes", 30),
                    ("1 hour", 60), ("3 hours", 180),
                ])
        }
        row(
            .general, "Mark Read On Open",
            "Opening an article marks it as read."
        ) { switchToggle($markReadOnOpen) }
        row(
            .general, "Hidden Browser",
            "Load sites that block automatic downloads in an invisible window."
        ) { switchToggle($browserFallback) }
    }

    @ViewBuilder
    var readingSection: some View {
        heading(.reading, "Filtering")
        row(
            .reading, "Muted Words",
            "Hide articles with these words in the title or summary. Separate with commas."
        ) {
            TextField("giveaway, deal", text: $mutedWords)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
        }
        row(
            .reading, "Alert Words",
            "Notify when a new article in any feed has these words in the title or summary. Separate with commas."
        ) {
            TextField("election, outage", text: $alertWords)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
                .onSubmit { Notifier.requestAuthorization() }
        }
    }
}
