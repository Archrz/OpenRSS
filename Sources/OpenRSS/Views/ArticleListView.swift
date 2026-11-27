import AppKit
import SwiftUI

struct ArticleListView: View {
    @Environment(Library.self) private var library

    var body: some View {
        @Bindable var library = library

        List(selection: $library.selectedArticle) {
            if library.isSearching {
                rows(library.visibleArticles)
            } else {
                ForEach(sections, id: \.title) { section in
                    Text(section.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                        .selectionDisabled()
                        .listRowSeparator(.hidden)
                    rows(section.articles)
                }
            }
        }
        .safeAreaInset(edge: .top) { SearchField() }
        .overlay { emptyState }
        .navigationTitle(library.title)
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem {
                Picker("Show", selection: $library.unreadOnly) {
                    Text("All").tag(false)
                    Text("Unread").tag(true)
                }
                .pickerStyle(.segmented)
                .disabled(library.isSearching)
            }
            ToolbarItem {
                if library.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Button("Refresh All", systemImage: "arrow.clockwise") { Task { await library.refreshAll() } }
                }
            }
            ToolbarItem {
                Button("Mark All as Read", systemImage: "checkmark.circle") { library.markAllRead() }
                    .disabled(library.isSearching || library.unreadCount == 0)
            }
        }
    }

    private var subtitle: String {
        if library.isSearching { return "\(library.results.count) results" }
        return library.unreadCount == 0 ? "All read" : "\(library.unreadCount) unread"
    }

    private func rows(_ articles: [Article]) -> some View {
        ForEach(articles) { article in
            ArticleRow(article: article, badge: library.matchBadges[article.id])
                .contextMenu {
                    Button(article.read ? "Mark as Unread" : "Mark as Read") { library.setRead(article.id, !article.read) }
                    Button("Open in Browser") {
                        if let url = URL(string: article.link) { NSWorkspace.shared.open(url) }
                    }
                    Button("Copy Link") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(article.link, forType: .string)
                    }
                }
        }
    }

    private var sections: [(title: String, articles: [Article])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: library.visibleArticles) { article in
            article.pubDate.map { calendar.startOfDay(for: $0) } ?? Date.distantPast
        }
        return groups.keys.sorted(by: >).map { day in
            let title: String
            if day == .distantPast {
                title = "Undated"
            } else if calendar.isDateInToday(day) {
                title = "Today"
            } else if calendar.isDateInYesterday(day) {
                title = "Yesterday"
            } else {
                title = day.formatted(.dateTime.weekday(.wide).month(.wide).day())
            }
            return (title, groups[day] ?? [])
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if library.feeds.isEmpty {
            ContentUnavailableView {
                Label("Welcome to OpenRSS", systemImage: "newspaper")
            } description: {
                Text("Type a feed or website address in the sidebar, or bring your feeds from another reader.")
            } actions: {
                Button("Import OPML…") { Task { _ = await library.importFromPanel() } }
            }
        } else if library.isSearching && library.results.isEmpty {
            ContentUnavailableView.search(text: library.query)
        } else if library.visibleArticles.isEmpty {
            if library.isRefreshing {
                ContentUnavailableView("Loading articles", systemImage: "arrow.clockwise")
            } else if library.unreadOnly && !library.articles.isEmpty {
                ContentUnavailableView("You're all caught up", systemImage: "checkmark.circle", description: Text("No unread articles here."))
            } else {
                ContentUnavailableView("No articles", systemImage: "tray", description: Text("Refresh to check for new articles."))
            }
        }
    }
}
