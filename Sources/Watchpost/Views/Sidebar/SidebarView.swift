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
                newFolderDropZone.padding(.vertical, Style.space8)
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
