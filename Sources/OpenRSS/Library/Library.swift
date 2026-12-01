import AppKit
import Foundation

@MainActor @Observable
final class Library {
    let db: Database
    var feeds: [Feed] = []
    var articles: [Article] = []
    var results: [SearchResult] = []
    var unread: [Int64: Int] = [:]
    var failures: [Int64: String] = [:]
    var articleTotal = 0
    var isRefreshing = false
    var lastRefreshed: Date?
    var unreadOnly = false
    var query = ""

    var articleCap = 0 {
        didSet {
            try? db.run(
                "UPDATE settings SET article_cap = ? WHERE id = 1", [articleCap]
            )
        }
    }

    var selectedFeed: Int64 = 0 {
        didSet { loadArticles() }
    }

    var selectedArticle: Int64? {
        didSet {
            if let id = selectedArticle { setRead(id, true) }
        }
    }

    init() {
        db = try! Database(path: Library.databaseURL().path)
        articleCap = Int((try? db.query("SELECT article_cap FROM settings WHERE id = 1") { $0.int(0) }.first) ?? 0)
        reload()
    }

    var isSearching: Bool { !keywords(in: query).isEmpty }

    var visibleArticles: [Article] {
        if isSearching { return results.map(\.article) }
        return unreadOnly ? articles.filter { !$0.read || $0.id == selectedArticle } : articles
    }

    var totalUnread: Int { unread.values.reduce(0, +) }

    var unreadCount: Int {
        selectedFeed == 0 ? totalUnread : articles.filter { !$0.read }.count
    }

    var matchBadges: [Int64: String] {
        Dictionary(uniqueKeysWithValues: results.map { ($0.article.id, "\($0.matched)/\($0.total) matched") })
    }

    var title: String {
        if isSearching { return "Search" }
        return feeds.first { $0.id == selectedFeed }?.title ?? "All Articles"
    }

    private static func databaseURL() -> URL {
        let files = FileManager.default
        let folder = files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OpenRSS")
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("openrss.db")
        let old = files.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/openrss/openrss.db")
        if !files.fileExists(atPath: url.path), files.fileExists(atPath: old.path) {
            try? files.copyItem(at: old, to: url)
        }
        return url
    }

    func reload() {
        feeds = (try? db.query("SELECT id, url, title, site_url, etag, last_modified FROM feeds ORDER BY title") {
            Feed(id: $0.int(0), url: $0.text(1), title: $0.text(2), siteURL: $0.text(3), etag: $0.text(4), lastModified: $0.text(5))
        }) ?? []
        loadArticles()
    }

    func loadArticles() {
        let filter = selectedFeed > 0 ? "WHERE a.feed_id = ?" : ""
        let args: [Any?] = selectedFeed > 0 ? [selectedFeed] : []
        articles = (try? db.query(
            "SELECT \(Article.columns) FROM articles a JOIN feeds f ON f.id = a.feed_id \(filter) ORDER BY a.pub_date DESC, a.fetched_at DESC",
            args
        ) { Article(row: $0) }) ?? []
        loadCounts()
    }

    func loadCounts() {
        let counts = (try? db.query("SELECT feed_id, count(*) FROM articles WHERE read = 0 GROUP BY feed_id") { ($0.int(0), Int($0.int(1))) }) ?? []
        unread = Dictionary(uniqueKeysWithValues: counts)
        articleTotal = Int((try? db.query("SELECT count(*) FROM articles") { $0.int(0) }.first) ?? 0)
        let totalUnread = unread.values.reduce(0, +)
        NSApplication.shared.dockTile.badgeLabel = totalUnread > 0 ? "\(totalUnread)" : nil
    }
}

extension String {
}
