import SwiftUI

enum SettingsCategory: String, CaseIterable {
}

struct SettingsView: View {
    @Environment(Library.self) var library
    @Environment(SettingsFile.self) var settingsFile
    @State var confirmingClear = false
    @State var message = ""
    @State var query = ""
    @AppStorage(Prefs.appearanceKey) var appearance = Prefs.Default.appearance
    @AppStorage(Prefs.compactListKey) var compact = Prefs.Default.compactList
    @AppStorage(Prefs.showSummariesKey) var showSummaries = Prefs.Default
        .showSummaries
    @AppStorage(Prefs.mutedWordsKey) var mutedWords = Prefs.Default.mutedWords
    @AppStorage(Prefs.refreshMinutes) var refreshMinutes = Prefs.Default
        .refreshMinutes
    @AppStorage(Prefs.readerTextSize) var textSize = Prefs.Default.textSize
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
    }
}
import SwiftUI

extension SettingsView {
    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search settings…", text: $query).textFieldStyle(.plain)
        }
        .padding(8)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        .padding(.bottom, 8)
    }

}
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
    }
}
import AppKit
import SwiftUI

extension SettingsView {
        @Bindable var library = library

        Form {
            Section("Library") {
                LabeledContent("Feeds", value: "\(library.feeds.count)")
                LabeledContent("Articles cached", value: "\(library.articleTotal)")
                TextField("Max articles per feed (0 = unlimited)", value: $library.articleCap, format: .number)
            }
            Section("OPML") {
                Button("Import OPML…", action: importOPML)
                Button("Export OPML…", action: exportOPML)
                if !message.isEmpty {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Storage") {
                Button("Clear article cache…", role: .destructive) { confirmingClear = true }
                Text("Clears cached articles. Feeds are preserved.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .confirmationDialog("Clear all cached articles?", isPresented: $confirmingClear) {
            Button("Clear", role: .destructive) { library.clearArticles() }
        }
    }

    private func importOPML() {
        Task {
            guard let count = await library.importFromPanel() else { return }
            message = "Imported \(count) feed\(count == 1 ? "" : "s")."
        }
    }

    private func exportOPML() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "openrss-export.opml"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try library.exportOPML().write(
                to: url, atomically: true, encoding: .utf8)
            message = "Exported to \(url.lastPathComponent)."
        } catch {
            message = error.localizedDescription
        }
    }
}

extension Library {
    func importFromPanel() async -> Int? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.xml, .init(filenameExtension: "opml")]
            .compactMap { $0 }
        guard panel.runModal() == .OK, let url = panel.url,
            let data = try? Data(contentsOf: url)
        else { return nil }
        return await importOPML(data)
    }
}
