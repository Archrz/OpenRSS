import SwiftUI

enum SettingsCategory: String, CaseIterable {
    case general = "General"
    case appearance = "Appearance"
    case reading = "Reading"
    case library = "Library"

    var subsections: [String] {
        switch self {
        case .general: ["Behavior"]
        case .appearance: ["Theme", "Article List", "Reader"]
        case .reading: ["Filtering"]
        case .library: ["Storage", "Feeds"]
        }
    }
}

struct SettingsView: View {
    @Environment(Library.self) var library
    @Environment(SettingsFile.self) var settingsFile
    @State var confirmingClear = false
    @State var confirmingRemoveFeeds = false
    @State var message = ""
    @State var query = ""
    @State var category = SettingsCategory.general
    @State var expanded: Set<SettingsCategory> = [.general]
    @State var target = ""
    @State var olderDays = 7
    @AppStorage(Prefs.appearanceKey) var appearance = Prefs.Default.appearance
    @AppStorage(Prefs.compactListKey) var compact = Prefs.Default.compactList
    @AppStorage(Prefs.showSummariesKey) var showSummaries = Prefs.Default
        .showSummaries
    @AppStorage(Prefs.mutedWordsKey) var mutedWords = Prefs.Default.mutedWords
    @AppStorage(Prefs.alertWordsKey) var alertWords = Prefs.Default.alertWords
    @AppStorage(Prefs.sortOrderKey) var sortOrder = Prefs.Default.sortOrder
    @AppStorage(Prefs.readerFontKey) var readerFont = Prefs.Default.readerFont
    @AppStorage(Prefs.refreshMinutes) var refreshMinutes = Prefs.Default
        .refreshMinutes
    @AppStorage(Prefs.readerTextSize) var textSize = Prefs.Default.textSize
    @AppStorage(Prefs.readerWidth) var readerWidth = Prefs.Default.readerWidth
    @AppStorage(Prefs.markReadOnOpenKey) var markReadOnOpen = Prefs.Default
        .markReadOnOpen
    @AppStorage(Prefs.browserFallbackKey) var browserFallback = Prefs.Default
        .browserFallback

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 220)
                .background(Style.pane)
            Rectangle().fill(Color.primary.opacity(Style.washSoft)).frame(
                width: 1)
            content
        }
        .background(Style.surface)
        .background(WindowConfigurator(resizable: true))
        .ignoresSafeArea(.container, edges: .top)
        .font(.ui())
        .frame(minWidth: 780, minHeight: 560)
        .confirmationDialog(
            "Clear all articles?", isPresented: $confirmingClear
        ) {
            Button("Clear Articles", role: .destructive) {
                library.clearArticles()
            }
        } message: {
            Text(
                "Feeds and starred articles stay. Articles are downloaded again on the next refresh."
            )
        }
        .confirmationDialog(
            "Remove all feeds?", isPresented: $confirmingRemoveFeeds
        ) {
            Button("Remove All Feeds", role: .destructive) {
                library.removeAllFeeds()
            }
        } message: {
            Text("All feeds and their articles are removed, starred included. Saved Pages stay.")
        }
    }
}
