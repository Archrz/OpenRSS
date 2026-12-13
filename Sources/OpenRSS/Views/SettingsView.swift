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
    }
}
import SwiftUI

extension SettingsView {
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.frame(height: 28)
            searchField
            ForEach(SettingsCategory.allCases, id: \.self) { item in
                categoryRow(item)
                if expanded.contains(item) {
                    ForEach(item.subsections, id: \.self) { name in
                        subsectionRow(item, name)
                    }
                }
            }
            Spacer()
        }
        .padding(16)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Search settings…", text: $query).textFieldStyle(.plain)
        }
        .padding(8)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        .padding(.bottom, 8)
    }

    private func subsectionRow(_ item: SettingsCategory, _ name: String)
        -> some View
    {
        Button {
            open(item, name)
        } label: {
            Text(name)
                .foregroundStyle(
                    query.isEmpty && category == item && target == name
                        ? .primary : .secondary
                )
                .padding(.vertical, 4)
                .padding(.leading, Style.space32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func categoryRow(_ item: SettingsCategory) -> some View {
        let isExpanded = expanded.contains(item)
        return Button {
            open(item, "")
            if isExpanded {
                expanded.remove(item)
            } else {
                expanded.insert(item)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.right")
                    .font(.ui(11))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                Text(item.rawValue)
                Spacer()
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                query.isEmpty && category == item && target.isEmpty
                    ? Color.accentColor.opacity(0.18) : .clear,
                in: RoundedRectangle(cornerRadius: 6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ item: SettingsCategory, _ name: String) {
        query = ""
        category = item
        target = name
    }
}
import SwiftUI

extension SettingsView {
    var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        Text(query.isEmpty ? category.rawValue : "Results")
                            .font(.ui(22, .semibold)).padding(.bottom, 16)
                            .id("top")
                        if let problem = settingsFile.error {
                            Text(problem).font(.ui(12)).foregroundStyle(.red)
                                .padding(.bottom, 16)
                        }
                        generalSection
                        appearanceSection
                        readingSection
                        librarySection
                    }
                    .padding(.horizontal, Style.space24)
                    .padding(.bottom, Style.space24)
                }
                .task(id: "\(category.rawValue)/\(target)") {
                    try? await Task.sleep(for: .milliseconds(60))
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(
                        target.isEmpty ? "top" : target, anchor: .top)
                }
            }
        }
    }

    func choice<T: Hashable>(
        _ selection: Binding<T>, _ options: [(String, T)], width: CGFloat = 150
    ) -> some View {
        Picker("", selection: selection) {
            ForEach(options, id: \.1) { Text($0.0).tag($0.1) }
        }
        .frame(width: width)
    }

    func switchToggle(_ isOn: Binding<Bool>) -> some View {
        Toggle("", isOn: isOn).toggleStyle(.switch)
    }

    @ViewBuilder
    func heading(_ owner: SettingsCategory, _ title: String) -> some View {
        if query.isEmpty && category == owner {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).foregroundStyle(.secondary).padding(
                    .top, Style.space32)
                Hairline()
            }
            .id(title)
        }
    }

    @ViewBuilder
    func row<Control: View>(
        _ owner: SettingsCategory, _ title: String, _ detail: String,
        @ViewBuilder control: () -> Control
    ) -> some View {
        if query.isEmpty
            ? category == owner : fuzzyMatches(query, title + " " + detail)
        {
            HStack(alignment: .center, spacing: Style.space24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                    Text(detail).font(.ui(12)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 16)
                control().labelsHidden()
            }
            .padding(.vertical, 16)
            Hairline().opacity(0.5)
        }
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
        if !message.isEmpty {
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
