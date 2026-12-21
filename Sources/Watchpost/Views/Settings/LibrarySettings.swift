import AppKit
import SwiftUI

extension SettingsView {
    @ViewBuilder
    var librarySection: some View {
        @Bindable var library = library

        heading(.library, "Storage")
        if query.isEmpty && category == .library {
            Text(
                "\(library.feeds.count) feeds · \(library.articleTotal) articles"
            )
            .font(.ui(12)).padding(.top, 8)
        }
        row(
            .library, "Keep Per Feed",
            "Older articles are removed on refresh. Starred articles are kept."
        ) {
            let caps = Set(
                [100, 250, 500, 1000, library.articleCap].filter { $0 > 0 }
            ).sorted()
            choice(
                $library.articleCap,
                [("Everything", 0)] + caps.map { ("Latest \($0)", $0) })
        }
        row(
            .library, "Mark Older Than",
            "Mark articles older than this as read. Starred articles are skipped."
        ) {
            HStack(spacing: 8) {
                choice(
                    $olderDays, [("1 day", 1), ("1 week", 7), ("1 month", 30)],
                    width: 100)
                Button("Mark Read") {
                    library.markOlderRead(days: olderDays)
                    message = "Marked older articles as read."
                }
                .buttonStyle(.bordered)
            }
        }
        feedRows
    }

    @ViewBuilder
    private var feedRows: some View {
        heading(.library, "Feeds")
        row(
            .library, "Import Feeds", "Add feeds and folders from an OPML file."
        ) {
            Button("Import…", action: importOPML).buttonStyle(.bordered)
        }
        row(
            .library, "Export Feeds",
            "Save your feeds and folders as an OPML file."
        ) {
            Button("Export…", action: exportOPML).buttonStyle(.bordered)
        }
        row(
            .library, "Clear Articles",
            "Delete stored articles. Feeds and starred articles stay."
        ) {
            Button("Clear…", role: .destructive) { confirmingClear = true }
                .buttonStyle(.bordered)
        }
        row(
            .library, "Remove All Feeds",
            "Remove every feed and its articles. Saved Pages stay."
        ) {
            Button("Remove…", role: .destructive) {
                confirmingRemoveFeeds = true
            }
            .buttonStyle(.bordered)
        }
        if !message.isEmpty && (query.isEmpty ? category == .library : true) {
            Text(message).font(.ui(12)).foregroundStyle(.secondary)
                .padding(.top, 8)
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
        panel.nameFieldStringValue = "watchpost-export.opml"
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
