import AppKit
import SwiftUI

struct ArticleListView: View {
    @Environment(Library.self) private var library
    @AppStorage(Prefs.sortOrderKey) private var sortOrder = Prefs.Default
        .sortOrder

    var body: some View {
        @Bindable var library = library

        List(selection: $library.selectedArticle) {
            if library.isSearching {
                rows(library.visibleArticles)
            } else {
                ForEach(library.daySections, id: \.title) { section in
                    Text(section.title)
                        .font(.ui(12, .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                        .selectionDisabled()
                        .listRowSeparator(.hidden)
                    rows(section.articles)
                }
            }
        }
        .onKeyPress(characters: CharacterSet(charactersIn: "jkmso u/r")) {
            press in
            handle(press.characters)
        }
        .scrollContentBackground(.hidden)
        .background(Style.pane)
        .safeAreaInset(edge: .top) { header }
        .overlay { emptyState }
        .navigationTitle(library.title)
        .navigationSubtitle(subtitle)
    }

    private var header: some View {
        @Bindable var library = library

        return VStack(spacing: 0) {
            HStack(spacing: Style.space4) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(library.title).font(.ui(13, .semibold)).lineLimit(1)
                    Text(subtitle).font(.ui(11)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if library.isRefreshing {
                    ProgressView().controlSize(.small)
                        .frame(width: 28, height: 28)
                } else {
                    BarButton(icon: "arrow.clockwise", help: "Refresh All") {
                        Task { await library.refreshAll() }
                    }
                }
                BarButton(icon: "checkmark.circle", help: "Mark All as Read") {
                    library.markFeedRead(library.selectedFeed)
                }
                .disabled(library.isSearching || library.unreadCount == 0)
            }
            .padding(.leading, 16 + leadingInset)
            .padding(.trailing, 12)
            .frame(height: Style.titlebar, alignment: .center)
            SearchField()
            Picker("Show", selection: $library.unreadOnly) {
                Text("All").tag(false)
                Text("Unread").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(library.isSearching)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity)
        .background(Style.pane)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func handle(_ key: String) -> KeyPress.Result {
        _ = sortOrder
        let list = library.displayOrder
        let selected = library.selectedArticle
        let index = list.firstIndex { $0.id == selected }
        switch key {
        case "j":
            library.selectedArticle =
                list[safe: (index ?? -1) + 1]?.id ?? selected
        case "k":
            library.selectedArticle =
                index.flatMap { list[safe: $0 - 1]?.id } ?? selected
        case " ":
            if let next = nextUnread(in: list, after: selected) {
                library.selectedArticle = next.id
            }
        case "u": library.unreadOnly.toggle()
        case "r": Task { await library.refreshAll() }
        case "/":
            NotificationCenter.default.post(name: .focusSearch, object: nil)
        case "m", "s", "o":
            guard let index else { return .ignored }
            let article = list[index]
            switch key {
            case "m": library.setRead(article.id, !article.read)
            case "s": library.setStarred(article.id, !article.starred)
            default: article.openInBrowser()
            }
        default: return .ignored
        }
        return .handled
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
