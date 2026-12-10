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
