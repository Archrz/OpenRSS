import SwiftUI

enum SettingsCategory: String, CaseIterable {
}

struct SettingsView: View {
    @AppStorage(Prefs.mutedWordsKey) var mutedWords = Prefs.Default.mutedWords
    @AppStorage(Prefs.refreshMinutes) var refreshMinutes = Prefs.Default
        .refreshMinutes
    @AppStorage(Prefs.markReadOnOpenKey) var markReadOnOpen = Prefs.Default
        .markReadOnOpen
    @AppStorage(Prefs.browserFallbackKey) var browserFallback = Prefs.Default
        .browserFallback

}
import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(Library.self) private var library
    @State private var confirmingClear = false
    @State private var message = ""

    var body: some View {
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
            try library.exportOPML().write(to: url, atomically: true, encoding: .utf8)
            message = "Exported to \(url.lastPathComponent)."
        } catch {
            message = error.localizedDescription
        }
    }
}

extension Library {
    func importFromPanel() async -> Int? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.xml, .init(filenameExtension: "opml")].compactMap { $0 }
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return nil }
        return await importOPML(data)
    }
}
