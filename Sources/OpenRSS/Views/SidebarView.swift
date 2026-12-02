import SwiftUI

struct SidebarView: View {
    @Environment(Library.self) private var library
    @State private var newFeedURL = ""
    @State private var addError: String?
    @State private var isAdding = false
    @State private var feedToRemove: Feed?

    var body: some View {
        List(selection: Binding(get: { library.selectedFeed }, set: { library.selectedFeed = $0 ?? 0 })) {
            Label("All Articles", systemImage: "tray.full")
                .badge(library.unread.values.reduce(0, +))
                .tag(Int64(0))

            Section("Feeds") {
                ForEach(library.feeds) { feed in
                    FeedRow(feed: feed)
                        .tag(feed.id)
                        .contextMenu {
                            Button("Refresh") { Task { await library.refresh(feed) } }
                            Button("Mark All as Read") { library.markFeedRead(feed.id) }
                            Divider()
                            Button("Remove…", role: .destructive) { feedToRemove = feed }
                        }
                }
            }
        }
        .safeAreaInset(edge: .bottom) { addFeedBar }
        .confirmationDialog(
            "Remove \(feedToRemove?.title ?? "feed")?",
            isPresented: Binding(get: { feedToRemove != nil }, set: { if !$0 { feedToRemove = nil } }),
            presenting: feedToRemove
        ) { feed in
            Button("Remove Feed and Its Articles", role: .destructive) { library.removeFeed(feed.id) }
        }
    }

    private var addFeedBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let updated = library.lastRefreshed {
                Text("Updated \(updated, format: .relative(presentation: .named))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                TextField("Add a feed or website", text: $newFeedURL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addFeed)
                    .disabled(isAdding)
                if isAdding {
                    ProgressView().controlSize(.small)
                }
            }
            if let addError {
                Text(addError).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(16)
    }

    private func addFeed() {
        let input = newFeedURL
        guard !input.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isAdding = true
        addError = nil
        Task {
            addError = await library.addFeed(input)
            if addError == nil { newFeedURL = "" }
            isAdding = false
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

}
}

struct FeedRow: View {
    @Environment(Library.self) private var library
    let feed: Feed

    var body: some View {
        HStack(spacing: 8) {
            Label(feed.title, systemImage: "newspaper").lineLimit(1)
            Spacer()
            if let failure = library.failures[feed.id] {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(failure)
            }
        }
        .badge(library.unread[feed.id] ?? 0)
    }
}
