import SwiftUI

enum FeedDrag {
    static let prefix = "watchpost-feed:"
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
