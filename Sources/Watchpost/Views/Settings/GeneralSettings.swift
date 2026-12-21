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
        wordsBox(
            "Muted Words",
            "Hide articles with these words in the title or summary. Separate with commas; join words with + to require all of them.",
            $mutedWords)
        wordsBox(
            "Alert Words",
            "Notify when a new article in any feed has these words in the title or summary. Separate with commas; join words with + to require all of them, like android+cve.",
            $alertWords, onEdit: Notifier.requestAuthorization)
    }

    @ViewBuilder
    private func wordsBox(
        _ title: String, _ detail: String, _ text: Binding<String>,
        onEdit: (() -> Void)? = nil
    ) -> some View {
        if query.isEmpty
            ? category == .reading : fuzzyMatches(query, title + " " + detail)
        {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                Text(detail).font(.ui(12)).foregroundStyle(.secondary)
                TextEditor(text: text)
                    .font(.ui(13))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 110)
                    .background(Color.primary.opacity(Style.washSoft))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .task(id: text.wrappedValue) {
                        guard onEdit != nil, !text.wrappedValue.isEmpty,
                            (try? await Task.sleep(for: .seconds(1.5))) != nil
                        else { return }
                        onEdit?()
                    }
            }
            .padding(.vertical, 16)
            Hairline().opacity(0.5)
        }
    }
}
