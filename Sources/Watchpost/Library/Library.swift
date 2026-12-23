import AppKit
import Foundation
import SearchSyntax

@MainActor @Observable
final class Library {
    let db: Database
    var feeds: [Feed] = []
    var articles: [Article] = [] { didSet { generation += 1 } }
    var results: [SearchResult] = [] { didSet { generation += 1 } }
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var visibleCache: (key: String, value: [Article])?
    var unread: [Int64: Int] = [:]
    var failures: [Int64: String] = [:]
    var articleTotal = 0
    var alertCount = 0
    var correction: String?
    var collapsedDigest: Set<String> = []
    var isRefreshing = false
    var showingReadURL = false
    var lastRefreshed: Date?
    var unreadOnly = false
    var savedSearches: [String] =
        UserDefaults.standard.stringArray(forKey: Prefs.savedSearchesKey) ?? []
    {
        didSet {
            UserDefaults.standard.set(
                savedSearches, forKey: Prefs.savedSearchesKey)
        }
    }
    var query = ""

    var articleCap = 0 {
        didSet {
            try? db.run(
                "UPDATE settings SET article_cap = ? WHERE id = 1", [articleCap]
            )
        }
    }

    static let pageSize = 300
    var listLimit = Library.pageSize

    var selectedFeed: Int64 = 0 {
        didSet {
            listLimit = Library.pageSize
            loadArticles()
        }
    }

    var selectedArticle: Int64? {
        didSet {
            if let id = selectedArticle, Prefs.markReadOnOpen {
                setRead(id, true)
            }
        }
    }

    static let starredID: Int64 = -1
    static let todayID: Int64 = -2
    static let unreadID: Int64 = -3
    static let digestID: Int64 = -4
    static let alertsID: Int64 = -5
    static let folderBase: Int64 = -100

    private static let smartTitles = [
        starredID: "Starred", todayID: "Today", unreadID: "Unread",
        digestID: "Digest", alertsID: "Alerts",
    ]

    static func folderID(_ index: Int) -> Int64 { folderBase - Int64(index) }

    func folderName(for id: Int64) -> String? {
        let index = Int(Library.folderBase - id)
        return id <= Library.folderBase && folders.indices.contains(index)
            ? folders[index] : nil
    }

    @ObservationIgnored var fetcher:
        @Sendable (Feed) async throws -> FetchResult
    @ObservationIgnored var maxConcurrentFetches = 8
    @ObservationIgnored var backoff: [Int64: Date] = [:]

    init(
        databaseURL: URL? = nil,
        fetcher: @escaping @Sendable (Feed) async throws -> FetchResult = {
            try await FeedClient.fetch($0)
        }
    ) {
        self.fetcher = fetcher
        db = Database.openOrRecover(
            path: (databaseURL ?? Library.databaseURL()).path)
        articleCap = Int(
            (try? db.query("SELECT article_cap FROM settings WHERE id = 1") {
                $0.int(0)
            }.first)
                ?? 0)
        reload()
    }

    var isSearching: Bool { !SearchQuery(query).isEmpty }

    var visibleArticles: [Article] {
        let muted = Prefs.mutedWords
        let key =
            "\(generation)|\(isSearching)|\(unreadOnly)|\(unreadOnly ? selectedArticle ?? 0 : 0)|\(muted)"
        if let cache = visibleCache, cache.key == key { return cache.value }
        let shown = (isSearching ? results.map(\.article) : articles).filter {
            article in
            let text = "\(article.title) \(article.summary)".lowercased()
            return !Prefs.matches(muted, in: text)
        }
        let value =
            isSearching || !unreadOnly
            ? shown : shown.filter { !$0.read || $0.id == selectedArticle }
        visibleCache = (key, value)
        return value
    }

    var hiddenCount: Int {
        isSearching || selectedFeed == Library.digestID
            ? 0 : max(0, visibleArticles.count - listLimit)
    }

    var totalUnread: Int { unread.values.reduce(0, +) }

    var unreadCount: Int {
        selectedFeed == 0 ? totalUnread : articles.filter { !$0.read }.count
    }

    var matchBadges: [Int64: String] {
        Dictionary(
            uniqueKeysWithValues: results.map {
                ($0.article.id, "\($0.matched)/\($0.total) matched")
            })
    }

    var folders: [String] {
        Set(feeds.map(\.folder).filter { !$0.isEmpty }).sorted()
    }

    var title: String { isSearching ? "Search" : scopeName }

    var searchPrompt: String {
        selectedFeed == 0 ? "Search all articles" : "Search \(scopeName)"
    }

    var scopeName: String {
        if let smart = Library.smartTitles[selectedFeed] { return smart }
        if let folder = folderName(for: selectedFeed) { return folder }
        return feeds.first { $0.id == selectedFeed }?.title ?? "All Articles"
    }

    private static func databaseURL() -> URL {
        let files = FileManager.default
        let folder = files.urls(
            for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Watchpost")
        try? files.createDirectory(
            at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("watchpost.db")
        let old = files.homeDirectoryForCurrentUser.appendingPathComponent(
            ".local/share/openrss/openrss.db")
        if !files.fileExists(atPath: url.path),
            files.fileExists(atPath: old.path)
        {
            try? files.copyItem(at: old, to: url)
        }
        return url
    }

    func reload() {
        let folder = folderName(for: selectedFeed)
        feeds =
            (try? db.query(
                "SELECT id, url, CASE WHEN custom_title <> '' THEN custom_title ELSE title END AS shown, etag, last_modified, folder, notify, full_page FROM feeds ORDER BY shown"
            ) {
                Feed(
                    id: $0.int(0), url: $0.text(1), title: $0.text(2),
                    etag: $0.text(3),
                    lastModified: $0.text(4), folder: $0.text(5),
                    notify: $0.int(6) != 0,
                    fullPage: $0.int(7) != 0)
            }) ?? []
        if let folder {
            selectedFeed = folders.firstIndex(of: folder).map(Library.folderID) ?? 0
        }
        loadArticles()
    }

    func renameFeed(_ id: Int64, _ title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        try? db.run(
            "UPDATE feeds SET custom_title = ?1, title = CASE WHEN ?1 = '' THEN url ELSE ?1 END WHERE id = ?2",
            [name, id])
        reload()
    }

    func scope(for id: Int64) -> (sql: String, args: [Any?]) {
        let cutoff = Date().addingTimeInterval(-86400).sqlText
        switch id {
        case 1...: return ("a.feed_id = ?", [id])
        case Library.starredID: return ("a.starred = 1", [])
        case Library.unreadID: return ("a.read = 0", [])
        case Library.alertsID: return ("a.alert = 1", [])
        case Library.digestID:
            return ("a.read = 0 AND a.pub_date >= ?", [cutoff])
        case ...Library.folderBase:
            return (
                "a.feed_id IN (SELECT id FROM feeds WHERE folder = ?)",
                [folderName(for: id) ?? "\u{0}"]
            )
        case Library.todayID: return ("a.pub_date >= ?", [cutoff])
        default: return ("1", [])
        }
    }

    func loadArticles() {
        let filter = scope(for: selectedFeed)
        let order =
            selectedFeed == Library.digestID
            ? "f.title, a.pub_date DESC" : "a.pub_date DESC, a.fetched_at DESC"
        articles =
            (try? db.query(
                "SELECT \(Article.columns) FROM articles a JOIN feeds f ON f.id = a.feed_id WHERE \(filter.sql) ORDER BY \(order)",
                filter.args
            ) { Article(row: $0) }) ?? []
        loadCounts()
    }

    func loadCounts() {
        let counts =
            (try? db.query(
                "SELECT feed_id, count(*) FROM articles WHERE read = 0 GROUP BY feed_id"
            ) { ($0.int(0), Int($0.int(1))) }) ?? []
        unread = Dictionary(uniqueKeysWithValues: counts)
        alertCount = Int(
            (try? db.query(
                "SELECT count(*) FROM articles WHERE alert = 1 AND read = 0"
            ) { $0.int(0) }.first) ?? 0)
        articleTotal = Int(
            (try? db.query("SELECT count(*) FROM articles") { $0.int(0) }.first)
                ?? 0)
        NSApplication.shared.dockTile.badgeLabel =
            totalUnread > 0 ? "\(totalUnread)" : nil
    }
}

extension String {
    var sqlQuoted: String {
        "'" + replacingOccurrences(of: "'", with: "''") + "'"
    }
}
