import AppKit
import SwiftUI

struct ArticleListView: View {
    @Environment(Library.self) private var library
    @AppStorage(Prefs.sortOrderKey) private var sortOrder = Prefs.Default
        .sortOrder
    var leadingInset: CGFloat = 0

    var body: some View {
        @Bindable var library = library

        List(selection: $library.selectedArticle) {
            if library.isSearching {
                rows(library.visibleArticles)
            } else {
                ForEach(library.daySections, id: \.title) { section in
                    sectionHeader(section)
                    if !library.isCollapsed(section.title) {
                        rows(section.articles)
                    }
                }
                moreRow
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
        if library.isSearching {
            let count = library.results.count == 1 ? "1 result" : "\(library.results.count) results"
            return library.correction.map { "\(count) for \"\($0)\"" } ?? count
        }
        return library.unreadCount == 0
            ? "All read" : "\(library.unreadCount) unread"
    }

    @ViewBuilder
    private func sectionHeader(_ section: (title: String, articles: [Article]))
        -> some View
    {
        let title = Text(section.title)
            .font(.ui(12, .semibold))
            .foregroundStyle(.secondary)
        if library.selectedFeed == Library.digestID {
            let collapsed = library.isCollapsed(section.title)
            Button {
                if collapsed {
                    library.collapsedDigest.remove(section.title)
                } else {
                    library.collapsedDigest.insert(section.title)
                }
            } label: {
                HStack(spacing: Style.space4) {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                        .font(.ui(9, .semibold)).frame(width: 12)
                    title.lineLimit(1)
                    Spacer()
                    Text("\(section.articles.count)").font(.ui(11))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
            .selectionDisabled()
            .listRowSeparator(.hidden)
            .contextMenu {
                Button("Collapse All") {
                    library.collapsedDigest = Set(
                        library.daySections.map(\.title))
                }
                Button("Expand All") { library.collapsedDigest = [] }
            }
        } else {
            title.padding(.top, 8).selectionDisabled()
                .listRowSeparator(.hidden)
        }
    }

    @ViewBuilder
    private var moreRow: some View {
        let hidden = library.hiddenCount
        if hidden > 0 {
            Button("Show \(min(hidden, Library.pageSize)) more · \(hidden) not shown") {
                library.listLimit += Library.pageSize
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .selectionDisabled()
            .listRowSeparator(.hidden)
        }
    }

    private func rows(_ articles: [Article]) -> some View {
        ForEach(articles) { article in
            ArticleRow(article: article, badge: library.matchBadges[article.id])
                .contextMenu {
                    Button(article.read ? "Mark as Unread" : "Mark as Read") {
                        library.setRead(article.id, !article.read)
                    }
                    Button(article.starred ? "Remove Star" : "Star") {
                        library.setStarred(article.id, !article.starred)
                    }
                    Divider()
                    Button("Mark Above as Read") {
                        library.markAbove(article.id)
                    }
                    Button("Mark Below as Read") {
                        library.markBelow(article.id)
                    }
                    Divider()
                    Button("Open in Browser", action: article.openInBrowser)
                    Button("Copy Link", action: article.copyLink)
                    if library.selectedFeed == library.savedFeed?.id {
                        Divider()
                        Button("Remove Saved Page", role: .destructive) {
                            library.removeSavedArticle(article.id)
                        }
                    }
                }
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if library.feeds.isEmpty {
            ContentUnavailableView {
                Label("Welcome to Watchpost", systemImage: "newspaper")
            } description: {
                Text(
                    "Type a feed or website address in the sidebar, or bring your feeds from another reader."
                )
            } actions: {
                Button("Import OPML…") {
                    Task { _ = await library.importFromPanel() }
                }
            }
        } else if library.isSearching && library.results.isEmpty {
            ContentUnavailableView.search(text: library.query)
        } else if library.visibleArticles.isEmpty {
            switch (library.isRefreshing, library.unreadOnly && !library.articles.isEmpty) {
            case (true, _):
                ContentUnavailableView(
                    "Loading articles", systemImage: "arrow.clockwise")
            case (false, true):
                ContentUnavailableView(
                    "You're all caught up", systemImage: "checkmark.circle",
                    description: Text("No unread articles here."))
            case (false, false):
                ContentUnavailableView(
                    "No articles", systemImage: "tray",
                    description: Text("Refresh to check for new articles."))
            }
        }
    }
}
