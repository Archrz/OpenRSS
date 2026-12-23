import AppKit
import Foundation

extension Library {
    func fullArticle(_ id: Int64) -> (article: Article, content: String)? {
        try? db.query(
            "SELECT \(Article.columns), a.content FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?",
            [id]
        ) { (Article(row: $0), $0.text(9)) }.first
    }

    private func update(_ id: Int64, _ change: (inout Article) -> Void) {
        if let index = articles.firstIndex(where: { $0.id == id }) {
            change(&articles[index])
        }
        if let index = results.firstIndex(where: { $0.article.id == id }) {
            change(&results[index].article)
        }
    }

    func setRead(_ id: Int64, _ read: Bool) {
        try? db.run(
            "UPDATE articles SET read = ? WHERE id = ?", [read ? 1 : 0, id])
        update(id) { $0.read = read }
        loadCounts()
    }

    private func setFeedFlag(_ column: String, _ on: Bool, for feed: Feed) {
        try? db.run(
            "UPDATE feeds SET \(column) = ? WHERE id = ?",
            [on ? 1 : 0, feed.id]
        )
        reload()
    }

    func setNotify(_ on: Bool, for feed: Feed) {
        if on { Notifier.requestAuthorization() }
        setFeedFlag("notify", on, for: feed)
    }

    func setFullPage(_ on: Bool, for feed: Feed) {
        setFeedFlag("full_page", on, for: feed)
    }

    func setStarred(_ id: Int64, _ starred: Bool) {
        try? db.run(
            "UPDATE articles SET starred = ? WHERE id = ?",
            [starred ? 1 : 0, id])
        update(id) { $0.starred = starred }
        if selectedFeed == Library.starredID { loadArticles() }
    }

    func markFeedRead(_ id: Int64) {
        let filter = scope(for: id)
        try? db.run(
            "UPDATE articles AS a SET read = 1 WHERE \(filter.sql)", filter.args
        )
        loadArticles()
    }

    var daySections: [(title: String, articles: [Article])] {
        if selectedFeed == Library.digestID && !isSearching {
            let groups = Dictionary(grouping: visibleArticles, by: \.feedTitle)
            let perFeed = max(20, listLimit / 15)
            return groups.keys.sorted().map {
                ($0, Array((groups[$0] ?? []).prefix(perFeed)))
            }
        }
        let calendar = Calendar.current
        let groups = Dictionary(grouping: visibleArticles.prefix(listLimit)) { article in
            article.pubDate.map { calendar.startOfDay(for: $0) }
                ?? Date.distantPast
        }
        let oldest = SortOrder.isOldestFirst()
        return groups.keys.sorted(by: oldest ? (<) : (>)).map { day in
            let title =
                switch day {
                case .distantPast: "Undated"
                case _ where calendar.isDateInToday(day): "Today"
                case _ where calendar.isDateInYesterday(day): "Yesterday"
                default:
                    day.formatted(.dateTime.weekday(.wide).month(.wide).day())
                }
            let articles = groups[day] ?? []
            return (title, oldest ? articles.reversed() : articles)
        }
    }

    func isCollapsed(_ section: String) -> Bool {
        selectedFeed == Library.digestID && collapsedDigest.contains(section)
    }

    var displayOrder: [Article] {
        isSearching
            ? visibleArticles
            : daySections.filter { !isCollapsed($0.title) }.flatMap(\.articles)
    }

    func markRead(ids: [Int64]) {
        guard !ids.isEmpty else { return }
        let list = ids.map(String.init).joined(separator: ",")
        try? db.run("UPDATE articles SET read = 1 WHERE id IN (\(list))")
        loadArticles()
    }

    func markAbove(_ id: Int64) {
        markRead(ids: idsAbove(displayOrder.map(\.id), of: id))
    }

    func markBelow(_ id: Int64) {
        markRead(ids: idsBelow(displayOrder.map(\.id), of: id))
    }

    func markOlderRead(days: Int) {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        try? db.run(
            "UPDATE articles SET read = 1 WHERE pub_date < ? AND starred = 0",
            [cutoff.sqlText])
        loadArticles()
    }

    func copyMarkdown(_ id: Int64) {
        guard let full = fullArticle(id) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            articleMarkdown(
                title: full.article.title, link: full.article.link,
                html: full.content), forType: .string)
    }

    func setFolder(_ folder: String, for feed: Feed) {
        try? db.run(
            "UPDATE feeds SET folder = ? WHERE id = ?",
            [folder.trimmingCharacters(in: .whitespaces), feed.id])
        reload()
    }

    func clearArticles() {
        selectedArticle = nil
        try? db.run(
            "DELETE FROM articles WHERE starred = 0 AND feed_id NOT IN (SELECT id FROM feeds WHERE url = ?)",
            [Library.savedURL])
        try? db.run("UPDATE feeds SET etag = '', last_modified = ''")
        results = []
        loadArticles()
    }

    func removeAllFeeds() {
        selectedArticle = nil
        try? db.run("DELETE FROM feeds WHERE url != ?", [Library.savedURL])
        failures = [:]
        results = []
        selectedFeed = 0
        reload()
    }

    func removeFeed(_ id: Int64) {
        try? db.run("DELETE FROM feeds WHERE id = ?", [id])
        failures[id] = nil
        if selectedFeed == id { selectedFeed = 0 }
        reload()
    }

    func readableContent(for article: Article, stored: String) async -> String {
        let current = ArticleExtractor.version
        let (fullPage, version) =
            (try? db.query(
                "SELECT f.full_page, a.full FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE a.id = ?",
                [article.id]
            ) { ($0.int(0) == 1, Int($0.int(1))) }.first) ?? (false, 0)
        let refresh = version < current && (fullPage || version > 0)
        let textLength = stored.plainText.count
        if textLength >= 1000 && !refresh { return stored }
        if let extracted = await ArticleExtractor.fetch(
            article.link, title: article.title),
            refresh || extracted.count > stored.count
                || (extracted.contains("<audio") && !stored.contains("<audio"))
        {
            try? db.run(
                "UPDATE articles SET content = ?, full = ? WHERE id = ?",
                [extracted, current, article.id])
            return extracted
        }
        if version > 0 || textLength >= 400 { return stored }
        return stored
            + "<p class=\"meta\">The full article couldn’t be loaded here. Use Open in Browser to read the rest.</p>"
    }
}

extension Library {
    static let savedURL = "openrss://saved"

    var savedFeed: Feed? { feeds.first { $0.url == Library.savedURL } }

    func readArticle(_ input: String) async -> String? {
        var url = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !url.contains("://") { url = "https://" + url }
        guard FeedURL.isWeb(url) else { return FeedError.badURL.errorDescription }
        if var parts = URLComponents(string: url), parts.fragment != nil {
            parts.fragment = nil
            url = parts.string ?? url
        }
        if let known = savedArticleID(link: url) {
            openSaved(known)
            return nil
        }
        let fetched = await ArticleExtractor.$lenient.withValue(true) {
            await ArticleExtractor.fetchPage(url)
        }
        guard !Task.isCancelled else { return nil }
        guard let page = fetched else {
            return "Couldn't find an article to read at that address."
        }
        let title =
            page.pageTitle.isEmpty
            ? (URL(string: url)?.host ?? url) : page.pageTitle
        guard let id = saveArticle(link: url, title: title, html: page.html)
        else { return "Couldn't save the article." }
        openSaved(id)
        return nil
    }

    func saveArticle(link: String, title: String, html: String) -> Int64? {
        let now = Date().sqlText
        do {
            try db.run(
                "INSERT OR IGNORE INTO feeds(url, title) VALUES(?, ?)",
                [Library.savedURL, "Saved Pages"])
            try db.run(
                """
                INSERT OR IGNORE INTO articles(feed_id, link, title, pub_date, summary, content, fetched_at, full)
                SELECT id, ?, ?, ?, ?, ?, ?, ? FROM feeds WHERE url = ?
                """,
                [
                    link, title, now, summarize(html), html, now,
                    ArticleExtractor.version, Library.savedURL,
                ])
        } catch { return nil }
        return savedArticleID(link: link)
    }

    func removeSavedArticle(_ id: Int64) {
        try? db.run(
            "DELETE FROM articles WHERE id = ? AND feed_id IN (SELECT id FROM feeds WHERE url = ?)",
            [id, Library.savedURL])
        if selectedArticle == id { selectedArticle = nil }
        reload()
    }

    private func savedArticleID(link: String) -> Int64? {
        try? db.query(
            "SELECT a.id FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE f.url = ? AND a.link = ?",
            [Library.savedURL, link]
        ) { $0.int(0) }.first
    }

    private func openSaved(_ id: Int64) {
        reload()
        if let feed = savedFeed { selectedFeed = feed.id }
        selectedArticle = id
    }
}
