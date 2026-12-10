import SwiftUI

struct SidebarView: View {
    @Environment(Library.self) var library
    @State var newFeedURL = ""
    @State var addError: String?
    @State var isAdding = false
    @State var feedToRemove: Feed?
    @State var feedToFile: Feed?
    @State var newFolderName = ""
    @State var feedToRename: Feed?
    @State var renameText = ""
    @State var collapsed: Set<String> = []
    @State var dropTarget: String?
    @FocusState var addFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: Style.titlebar)
            addFeedField
            list
            SidebarStatusBar()
        }
        .background(Style.pane)
        .onDrop(
            of: [.fileURL, .url, .plainText], isTargeted: nil,
            perform: handleDrop
        )
        .alert("Rename Feed", isPresented: isPresented($feedToRename)) {
            TextField("Name", text: $renameText)
            Button("Rename", action: commitRename)
            Button("Cancel", role: .cancel) { feedToRename = nil }
        }
        .alert("New Folder", isPresented: isPresented($feedToFile)) {
            TextField("Name", text: $newFolderName)
            Button("Create", action: commitNewFolder)
            Button("Cancel", role: .cancel) { feedToFile = nil }
        }
        .confirmationDialog(
            "Remove \(feedToRemove?.title ?? "feed")?",
            isPresented: isPresented($feedToRemove),
            presenting: feedToRemove
        ) { feed in
            Button("Remove Feed and Its Articles", role: .destructive) {
                library.removeFeed(feed.id)
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                smartRows
                savedSearchRows
                ForEach(sections, id: \.name) { section in
                    sectionHeader(section.name, folder: section.folder)
                        .padding(.top, Style.space16)
                    if !collapsed.contains(section.name) {
                        ForEach(section.feeds) { feed in
                            FeedRow(feed: feed)
                                .draggable(FeedDrag.prefix + String(feed.id))
                                .contextMenu { menu(for: feed) }
                        }
                    }
                }
                newFolderDropZone.padding(.top, Style.space16)
            }
            .padding(.horizontal, Style.space8)
            .padding(.bottom, Style.space8)
        }
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.downArrow) { step(1) }
        .onKeyPress(.upArrow) { step(-1) }
    }

    private func commitRename() {
        if let feed = feedToRename {
            library.renameFeed(
                feed.id, renameText.trimmingCharacters(in: .whitespaces))
        }
        feedToRename = nil
    }

    private func commitNewFolder() {
        if let feed = feedToFile,
            !newFolderName.trimmingCharacters(in: .whitespaces).isEmpty
        {
            library.setFolder(newFolderName, for: feed)
        }
        feedToFile = nil
    }

    private func isPresented<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } })
    }
}
import SwiftUI

extension SidebarView {
    var addFeedField: some View {
        VStack(alignment: .leading, spacing: Style.space4) {
            HStack(spacing: Style.space8) {
                Image(systemName: "plus").font(.ui(11))
                    .foregroundStyle(.secondary)
                TextField("Add feed or site…", text: $newFeedURL)
                    .textFieldStyle(.plain)
                    .font(.ui(12))
                    .focused($addFocused)
                    .onSubmit(addFeed)
                    .disabled(isAdding)
                if isAdding {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, Style.space8)
            .frame(height: Style.barHeight)
            .background(
                RoundedRectangle(cornerRadius: Style.radius)
                    .fill(Color.primary.opacity(Style.washSoft)))
            if let addError {
                Text(addError).font(.ui(11)).foregroundStyle(.red)
                    .padding(.horizontal, Style.space8)
            }
        }
        .padding(Style.space8)
    }

    func addFeed() {
        let input = newFeedURL
        guard !isAdding, !input.trimmingCharacters(in: .whitespaces).isEmpty
        else { return }
        isAdding = true
        addError = nil
        Task {
            addError = await library.addFeed(input)
            if addError == nil { newFeedURL = "" }
            isAdding = false
        }
    }

    func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var handled = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier("public.file-url") {
                handled = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url,
                        ["opml", "xml"].contains(
                            url.pathExtension.lowercased()),
                        let data = try? Data(contentsOf: url)
                    else { return }
                    Task { @MainActor in _ = await library.importOPML(data) }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                handled = true
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    guard let url = Style.clipboardURL(text) else { return }
                    Task { @MainActor in addError = await library.addFeed(url) }
                }
            }
        }
        return handled
    }
}
import SwiftUI

extension SidebarView {
    var sections: [(name: String, folder: String, feeds: [Feed])] {
        let loose = library.feeds.filter { $0.folder.isEmpty }
        let folders = library.folders.map { name in
            (
                name: name, folder: name,
                feeds: library.feeds.filter { $0.folder == name }
            )
        }
        let head = library.folders.isEmpty ? "Feeds" : "Other"
        return (loose.isEmpty ? [] : [(head, "", loose)]) + folders
    }

    func draggedFeeds(_ items: [String]) -> [Feed] {
        items.compactMap { item in
            guard item.hasPrefix(FeedDrag.prefix),
                let id = Int64(item.dropFirst(FeedDrag.prefix.count))
            else { return nil }
            return library.feeds.first { $0.id == id }
        }
    }

    func moveFeeds(_ items: [String], to folder: String) -> Bool {
        let moving = draggedFeeds(items).filter { $0.folder != folder }
        moving.forEach { library.setFolder(folder, for: $0) }
        return !moving.isEmpty
    }

    func targeting(_ key: String) -> (Bool) -> Void {
        { targeted in
            if targeted {
                dropTarget = key
            } else if dropTarget == key {
                dropTarget = nil
            }
        }
    }

    var newFolderDropZone: some View {
        HStack(spacing: Style.space8) {
            Image(systemName: "folder.badge.plus").font(.ui(11))
                .frame(width: Style.space16)
            Text("Drop a feed here for a new folder").font(.ui(11)).lineLimit(1)
            Spacer()
        }
        .foregroundStyle(.tertiary)
        .padding(.horizontal, Style.space8)
        .frame(height: Style.rowHeight)
        .background(
            dropTarget == "new"
                ? Color.accentColor.opacity(Style.washStrong) : .clear,
            in: RoundedRectangle(cornerRadius: Style.radius)
        )
        .dropDestination(for: String.self) { items, _ in
            guard let feed = draggedFeeds(items).first else { return false }
            promptNewFolder(for: feed)
            return true
        } isTargeted: {
            targeting("new")($0)
        }
    }

    func sectionHeader(_ name: String, folder: String) -> some View {
        let open = !collapsed.contains(name)
        let id = library.folders.firstIndex(of: folder).map(Library.folderID)
        let selected = id != nil && library.selectedFeed == id
        func toggle() {
            if open { collapsed.insert(name) } else { collapsed.remove(name) }
        }
        return HStack(spacing: Style.space4) {
            Button(action: toggle) {
                Image(systemName: "chevron.right")
                    .font(.ui(9, .semibold))
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: Style.space16, height: Style.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button {
                if let id { library.selectedFeed = id } else { toggle() }
            } label: {
                HStack {
                    Text(name).font(.ui(11, .medium))
                    Spacer()
                }
                .frame(height: Style.rowHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(selected ? .primary : .secondary)
        .padding(.horizontal, Style.space8)
        .background(
            dropTarget == name
                ? Color.accentColor.opacity(Style.washStrong)
                : (selected
                    ? Color.accentColor.opacity(Style.washSoft) : .clear),
            in: RoundedRectangle(cornerRadius: Style.radius)
        )
        .dropDestination(for: String.self) { items, _ in
            moveFeeds(items, to: folder)
        } isTargeted: {
            targeting(name)($0)
        }
    }
}
import SwiftUI

extension SidebarView {
    @ViewBuilder
    var smartRows: some View {
        smartRow("All Articles", "tray.full", 0)
        smartRow("Today", "sun.max", Library.todayID)
        smartRow(
            "Unread", "circle.dotted", Library.unreadID,
            count: library.totalUnread)
        smartRow("Digest", "text.justify.left", Library.digestID)
        smartRow("Starred", "star", Library.starredID)
    }

    @ViewBuilder
    var savedSearchRows: some View {
        if !library.savedSearches.isEmpty {
            Text("Saved searches")
                .font(.ui(11, .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Style.space8)
                .frame(height: Style.rowHeight)
                .padding(.top, Style.space16)
            ForEach(library.savedSearches, id: \.self) { savedSearchRow($0) }
        }
    }

    func iconRow(
        _ title: String, _ icon: String, selected: Bool,
        action: @escaping () -> Void, count: Int? = nil
    ) -> some View {
        SidebarRow(selected: selected, action: action) {
            HStack(spacing: Style.space8) {
                Image(systemName: icon).font(.ui(11))
                    .foregroundStyle(.secondary).frame(width: Style.space16)
                Text(title).font(.ui(12)).lineLimit(1)
                Spacer(minLength: Style.space8)
                if let count { CountText(count: count) }
            }
        }
    }

    func smartRow(
        _ title: String, _ icon: String, _ id: Int64, count: Int = 0
    ) -> some View {
        iconRow(
            title, icon, selected: library.selectedFeed == id,
            action: { library.selectedFeed = id }, count: count)
    }

    func savedSearchRow(_ text: String) -> some View {
        iconRow(
            text, "magnifyingglass", selected: library.query == text,
            action: { library.query = text }
        )
        .contextMenu {
            Button("Remove Saved Search", role: .destructive) {
                library.removeSavedSearch(text)
            }
        }
    }

    var navigationOrder: [Int64] {
        [
            0, Library.todayID, Library.unreadID, Library.digestID,
            Library.starredID,
        ]
            + sections.flatMap { section -> [Int64] in
                let header =
                    library.folders.firstIndex(of: section.folder).map {
                        [Library.folderID($0)]
                    } ?? []
                return header
                    + (collapsed.contains(section.name)
                        ? [] : section.feeds.map(\.id))
            }
    }

    func step(_ direction: Int) -> KeyPress.Result {
        let order = navigationOrder
        guard let index = order.firstIndex(of: library.selectedFeed) else {
            return .ignored
        }
        library.selectedFeed =
            order[max(0, min(order.count - 1, index + direction))]
        return .handled
    }
}
import SwiftUI

enum FeedDrag {
    static let prefix = "openrss-feed:"
}

struct FeedRow: View {
    @Environment(Library.self) private var library
    let feed: Feed

    var body: some View {
        SidebarRow(
            selected: library.selectedFeed == feed.id,
            action: { library.selectedFeed = feed.id }
        ) {
            HStack(spacing: Style.space8) {
                Text(feed.title).font(.ui(12)).lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: Style.space8)
                if let failure = library.failures[feed.id] {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.ui(11))
                        .foregroundStyle(.orange)
                        .help(failure)
                }
                CountText(count: library.unread[feed.id] ?? 0)
            }
        }
    }
}

extension SidebarView {
    @ViewBuilder
    func menu(for feed: Feed) -> some View {
        Button("Refresh") { Task { await library.refresh(feed) } }
        Button("Mark All as Read") { library.markFeedRead(feed.id) }
        Toggle(
            "Notify for New Articles",
            isOn: Binding(
                get: { feed.notify }, set: { library.setNotify($0, for: feed) })
        )
        Toggle(
            "Always Load Full Article",
            isOn: Binding(
                get: { feed.fullPage },
                set: { library.setFullPage($0, for: feed) }))
        Button("Rename…") {
            renameText = feed.title
            feedToRename = feed
        }
        Menu("Move to Folder") {
            ForEach(library.folders, id: \.self) { name in
                Button(name) { library.setFolder(name, for: feed) }
            }
            Button("New Folder…") { promptNewFolder(for: feed) }
            if !feed.folder.isEmpty {
                Divider()
                Button("Remove from Folder") {
                    library.setFolder("", for: feed)
                }
            }
        }
        Divider()
        Button("Remove…", role: .destructive) { feedToRemove = feed }
    }

    func promptNewFolder(for feed: Feed) {
        newFolderName = ""
        feedToFile = feed
    }
}
import SwiftUI

struct SidebarStatusBar: View {
    @Environment(Library.self) private var library

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: Style.space8) {
                SettingsLink { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless)
                    .help("Settings")
                status
                Spacer()
                Button {
                    Task { await library.refreshAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .disabled(library.isRefreshing)
                .help("Refresh All")
            }
            .font(.ui(11))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Style.space16)
            .frame(height: Style.barHeight)
        }
    }

    @ViewBuilder
    private var status: some View {
        if library.isRefreshing {
            ProgressView().controlSize(.small).scaleEffect(0.7)
            Text("Refreshing…")
        } else if let updated = library.lastRefreshed {
            Text("Updated \(updated, format: .relative(presentation: .named))")
        }
    }
}
