import WebKit
import XCTest

@testable import OpenRSS

final class ExtractorTests: XCTestCase {
    @MainActor
    func testAdRulesCompileAndHideAdContainers() async throws {
        let list = try await WKContentRuleListStore.default()
            .compileContentRuleList(
                forIdentifier: "test-reader",
                encodedContentRuleList: PageCleaner.ruleJSON
            )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(try XCTUnwrap(list))
        let web = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600),
            configuration: configuration)
        let window = NSWindow(
            contentRect: web.frame, styleMask: [], backing: .buffered,
            defer: false)
        window.contentView = web
        web.loadHTMLString(
            #"<div class="advertisement" id="a">Buy</div><p id="b">Story</p>"#,
            baseURL: nil)
        try await Task.sleep(for: .seconds(1))

        let script =
            "getComputedStyle(document.getElementById('a')).display + '/' + getComputedStyle(document.getElementById('b')).display"
        let display = try await web.evaluateJavaScript(script) as? String
        XCTAssertEqual(display, "none/block")
    }

    func testExtractorKeepsArticleAndDropsPageJunk() throws {
        let paragraph = String(
            repeating:
                "A real sentence about the story that goes on for a while. ",
            count: 8)
        let html = """
            <html><head><script>window.cookieBanner()</script></head><body>
            <nav><a href="/">Home</a> Subscribe to our nav menu</nav>
            <div id="cmp-overlay" class="cookie-consent">Consent to Cookies and Data Processing <button>Accept all</button></div>
            <div class="page"><div class="entry">
              <h1>The Real Title</h1>
              <p>\(paragraph)</p>
              <div class="author-box"><p>By Dipan Saha, a writer at the site. Sign in to your MakeUseOf account</p></div>
              <p>Keep up with SlashGear: follow us everywhere.</p>
              <p>Published Dec 18, 2026, 3:00 PM EST</p>
              <div class="with-excerpt"><p>Parth is a technology writer at the site, where he has published over 800 articles.</p></div>
              <div class="UnifiedProductCard-abc"><h3>Pixel 11 Pro XL</h3><a class="BaseButton product-offer__buy-button"><span><p>Shop at</p><p>Verizon</p></span></a></div>
              <div class="ecom-root" data-widget-type="deal"><div class="hawk-deal-widget-main"><div class="hawk-deal-widget-image-container"><a href="/x"><img src="https://img.test/norton.png" alt="Norton"></a></div></div></div>
              <div class="widget"><ul><li><a href="/job1">Senior engineer wanted at Acme</a></li><li><a href="/job2">Another job listing here</a></li></ul></div>
              <div class="ad-slot">Advertisement: buy things</div>
              <p>\(paragraph)</p>
              <img data-src="https://img.test/photo.jpg" alt="Photo">
              <img src="https://track.test/p.gif" width="1" height="1">
              <p>\(paragraph) <a href="javascript:alert(1)">bad</a> <a href="https://ok.test/x">good</a></p>
              <p>You must be a subscriber to continue reading this article.</p>
              <p>\(paragraph) TEXT-AFTER-PAYWALL</p>
            </div></div>
            <aside><p>\(paragraph)</p></aside>
            </body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Real Title"))
        XCTAssertTrue(result.contains("A real sentence about the story"))
        XCTAssertFalse(result.contains("The Real Title"))
        XCTAssertFalse(result.contains("Sign in to your"))
        XCTAssertFalse(result.contains("Keep up with"))
        XCTAssertFalse(result.contains("Senior engineer"))
        XCTAssertFalse(result.contains("Shop at"))
        XCTAssertFalse(result.contains("norton.png"))
        XCTAssertFalse(result.contains("Pixel 11 Pro XL"))
        XCTAssertFalse(result.contains("Published Dec"))
        XCTAssertFalse(result.contains("technology writer"))
        XCTAssertFalse(result.contains("TEXT-AFTER-PAYWALL"))
        XCTAssertFalse(result.contains("subscriber to continue"))
        XCTAssertTrue(result.contains(#"src="https://img.test/photo.jpg""#))
        XCTAssertTrue(result.contains(#"href="https://ok.test/x""#))
        XCTAssertFalse(result.contains("javascript:"))
        XCTAssertFalse(result.contains("track.test"))
        XCTAssertFalse(result.contains("Consent"))
        XCTAssertFalse(result.contains("Advertisement"))
        XCTAssertFalse(result.contains("Subscribe"), result)
        XCTAssertFalse(result.contains("<script"))
    }

    func testExtractorGivesUpOnThinPages() {
        XCTAssertNil(
            ArticleExtractor.extract(
                from: Data("<html><body><p>Too short.</p></body></html>".utf8))
        )
    }

    func testTidyRemovesPageResidue() {
        let html = """
            <ul><li></li><li></li></ul><p>Intro paragraph that stays.</p>Dec 18, 2026, 11:04 PM UTC<img src="https://x.test/a.jpg?w=1" alt="Hero"><img src="https://x.test/a.jpg?w=2" alt="Hero">\
            <a href="/authors/jay"><img src="https://x.test/jay.jpg" alt="Jay"></a><p>Body stays.</p><strong>Follow topics and authors</strong> from this story.\
            <h2>Hosts</h2><h2>Feedback?</h2><p>Mail us.</p><a href="/deal"></a><img src="https://x.test/promo.jpg" alt="p">Promo caption<p>[ <a href="/c">0 comments</a> ]</p>\
            <img src="https://x.test/b.png" alt="Add as a preferred source on Google"><hr><h2>Most Popular</h2><ol><li>Other story</li></ol>
            """
        let result = ArticleTidy.clean(html + String(repeating: " ", count: 0))
        XCTAssertTrue(result.contains("Intro paragraph that stays."))
        XCTAssertTrue(result.contains("Body stays."))
        XCTAssertTrue(result.contains("Mail us."))
        XCTAssertEqual(result.components(separatedBy: "a.jpg").count, 2)
        for gone in [
            "<li></li>", "Dec 18", "jay.jpg", "Follow topics", "Hosts",
            "promo.jpg", "comments", "preferred source", "Most Popular",
            "Other story",
        ] {
            XCTAssertFalse(result.contains(gone), gone)
        }
    }

    func testExtractorIgnoresPostsLoadedBelowTheArticle() throws {
        let filler = String(
            repeating: "A real sentence about the story goes here. ", count: 8)
        let more = String(
            repeating: "Different words from the next post live here instead. ",
            count: 30)
        let html = """
            <html><body><div id="page"><div class="post"><h1>The Chosen Story Title</h1>\
            <div class="body"><p>\(filler)</p><p>\(filler)</p></div></div>\
            <div class="more"><div class="post"><h1>Another Post Headline That Follows</h1>\
            <p>\(more)</p><p>\(more)</p></div></div></div></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("real sentence"))
        XCTAssertFalse(result.contains("Different words"))
    }
}
import XCTest

@testable import OpenRSS

final class FeedParserTests: XCTestCase {
    func testRSS() throws {
        let xml = """
            <rss><channel><title>Site</title>
            <item><title>One</title><link>https://a.test/1</link><pubDate>Mon, 02 Jan 2006 15:04:05 +0000</pubDate>
            <dc:creator>Ann</dc:creator><description><![CDATA[<p>Hello &amp; bye</p>]]></description></item>
            </channel></rss>
            """
        let result = try FeedClient.parse(Data(xml.utf8))
        XCTAssertEqual(result.title, "Site")
        XCTAssertEqual(result.articles.count, 1)
        XCTAssertEqual(result.articles[0].link, "https://a.test/1")
        XCTAssertEqual(result.articles[0].author, "Ann")
        XCTAssertNotNil(result.articles[0].pubDate)
        XCTAssertEqual(summarize(result.articles[0].content), "Hello & bye")
    }

    func testAtom() throws {
        let xml = """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>Blog</title>
            <entry><title>Two</title><link rel="alternate" href="https://b.test/2"/><id>x</id>
            <published>2024-05-01T10:00:00Z</published><author><name>Bob</name><email>b@b.test</email></author>
            <content type="html">&lt;p&gt;Body&lt;/p&gt;</content></entry></feed>
            """
        let result = try FeedClient.parse(Data(xml.utf8))
        XCTAssertEqual(result.title, "Blog")
        XCTAssertEqual(result.articles[0].link, "https://b.test/2")
        XCTAssertEqual(result.articles[0].author, "Bob")
        XCTAssertEqual(result.articles[0].authorEmail, "b@b.test")
        XCTAssertEqual(result.articles[0].content, "<p>Body</p>")
    }

    func testJSONFeed() throws {
        let json =
            #"{"title":"J","items":[{"id":"1","url":"https://c.test/3","title":"Three","content_html":"<p>x</p>","date_published":"2024-05-01T10:00:00Z","authors":[{"name":"Cy"}]}]}"#
        let result = try FeedClient.parse(Data(json.utf8))
        XCTAssertEqual(result.title, "J")
        XCTAssertEqual(result.articles[0].author, "Cy")
        XCTAssertEqual(result.articles[0].link, "https://c.test/3")
    }

    func testNotAFeed() {
        XCTAssertThrowsError(
            try FeedClient.parse(Data("<html><body>hi</body></html>".utf8)))
    }

    func testDiscoverFeedFromWebsite() {
        let html =
            #"<html><head><link rel="stylesheet" href="/a.css"><LINK rel="alternate" type="application/rss+xml" href="/feed.xml"></head></html>"#
        let url = FeedClient.discoverFeed(
            in: Data(html.utf8), base: URL(string: "https://x.test/blog")!)
        XCTAssertEqual(url?.absoluteString, "https://x.test/feed.xml")
        XCTAssertNil(
            FeedClient.discoverFeed(
                in: Data("<html></html>".utf8),
                base: URL(string: "https://x.test")!))
    }

    func testResponseChecks() {
        XCTAssertThrowsError(
            try FeedClient.check(status: 429, retryAfter: "120", length: 0)
        ) {
            XCTAssertEqual($0 as? FeedError, .rateLimited(retryAfter: 120))
        }
        XCTAssertThrowsError(
            try FeedClient.check(status: 503, retryAfter: nil, length: 0)
        ) {
            XCTAssertEqual($0 as? FeedError, .rateLimited(retryAfter: 300))
        }
        XCTAssertThrowsError(
            try FeedClient.check(
                status: 200, retryAfter: nil, length: 11 * 1024 * 1024)
        ) {
            XCTAssertEqual($0 as? FeedError, .tooLarge)
        }
        XCTAssertThrowsError(
            try FeedClient.check(status: 500, retryAfter: nil, length: 0))
        XCTAssertNoThrow(
            try FeedClient.check(status: 200, retryAfter: nil, length: -1))
    }

    func testURLKeyNormalisation() {
        let same = [
            "https://www.Example.com/feed/", "http://example.com/feed",
            "example.com/feed//",
            "https://example.com/feed#top",
        ]
        XCTAssertEqual(Set(same.map(FeedURL.key)).count, 1)
        XCTAssertNotEqual(
            FeedURL.key("https://example.com/a"),
            FeedURL.key("https://example.com/b"))
        XCTAssertNotEqual(
            FeedURL.key("https://example.com/Feed"),
            FeedURL.key("https://example.com/feed"))
        XCTAssertTrue(FeedURL.isWeb("https://a.com/x"))
        XCTAssertFalse(FeedURL.isWeb("file:///etc/passwd"))
        XCTAssertFalse(FeedURL.isWeb("javascript:alert(1)"))
    }

    func testMessageMapping() {
        XCTAssertTrue(
            FeedError.message(for: URLError(.notConnectedToInternet)).contains(
                "offline"))
        XCTAssertTrue(
            FeedError.message(for: URLError(.timedOut)).contains("timed out"))
        XCTAssertTrue(
            FeedError.message(for: FeedError.unrecognized).hasPrefix(
                "Not a feed"))
        XCTAssertEqual(
            FeedError.message(for: NSError(domain: "x", code: 1)),
            "Couldn't refresh this feed.")
        XCTAssertTrue(
            FeedError.message(for: FeedError.status(404)).contains("404"))
    }
}
import XCTest

@testable import OpenRSS

@MainActor
final class OPMLTests: XCTestCase {
    func testOPMLKeepsFolders() {
        let feeds = [
            Feed(
                id: 1, url: "https://a.test/feed", title: "A & B",
                folder: "News"),
            Feed(id: 2, url: "https://b.test/feed", title: "Loose"),
        ]
        let found = OPMLReader.scan(
            Data(OPMLReader.document(for: feeds).utf8)
        ).feeds
        XCTAssertEqual(found.map(\.folder).sorted(), ["", "News"])
        XCTAssertEqual(found.first { $0.folder == "News" }?.title, "A & B")
    }

    func testOPMLHardening() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let xml = """
            <opml><body>
            <outline text="A" xmlUrl="https://a.com/feed"/>
            <outline text="A again" xmlUrl="http://www.a.com/feed/"/>
            <outline text="Bad" xmlUrl="javascript:alert(1)"/>
            <outline text="File" xmlUrl="file:///etc/passwd"/>
            <outline text="B" xmlUrl="https://b.com/feed"/>
            </body></opml>
            """
        let result = await library.importOPMLDetailed(Data(xml.utf8))
        XCTAssertEqual(result.imported, 2)
        XCTAssertEqual(result.skipped, 3)
        let count = await library.importOPML(Data(xml.utf8))
        XCTAssertEqual(count, 0)
    }

    func testOPMLCapsAtTwoThousand() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let outlines = (0..<2100).map {
            "<outline text=\"f\($0)\" xmlUrl=\"https://h\($0).com/f\"/>"
        }.joined()
        let result = await library.importOPMLDetailed(
            Data("<opml><body>\(outlines)</body></opml>".utf8))
        XCTAssertEqual(result.imported, 2000)
        XCTAssertEqual(result.skipped, 100)
        XCTAssertEqual(library.feeds.count, 2000)
    }

    func testMalformedOPMLDoesNotCrash() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let result = await library.importOPMLDetailed(
            Data("<opml><body><outline xmlUrl=\"https://a.com/f\"".utf8))
        XCTAssertEqual(result.imported, 0)
        let garbage = await library.importOPMLDetailed(
            Data([0xFF, 0x00, 0x13]))
        XCTAssertEqual(garbage.imported, 0)
    }
}
import XCTest

@testable import OpenRSS

final class DatabaseTests: XCTestCase {
    func testStarredColumnIsAddedToAnOldDatabase() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".db"
        let old = try Database(path: path)
        try old.execute("ALTER TABLE articles DROP COLUMN starred")
        let upgraded = try Database(path: path)
        try upgraded.run(
            "INSERT INTO feeds(url, title) VALUES(?, ?)",
            ["https://b.test/feed", "B"])
        try upgraded.run(
            "INSERT INTO articles(feed_id, link, title, fetched_at, starred) VALUES(?, ?, ?, ?, 1)",
            [
                try XCTUnwrap(
                    upgraded.query("SELECT last_insert_rowid()") { $0.int(0) }
                        .first), "https://b.test/1", "Starred",
                Date().sqlText,
            ])
        let starred = try upgraded.query(
            "SELECT count(*) FROM articles WHERE starred = 1"
        ) { $0.int(0) }
        XCTAssertEqual(starred, [1])
    }

    func testDatabaseRoundTripAndSearchIndex() throws {
        let path = NSTemporaryDirectory() + UUID().uuidString + ".db"
        let db = try Database(path: path)
        try db.run(
            "INSERT INTO feeds(url, title) VALUES(?, ?)",
            ["https://a.test/feed", "Site"])
        try db.run(
            "INSERT INTO articles(feed_id, link, title, summary, content, fetched_at) VALUES(?, ?, ?, ?, ?, ?)",
            [
                try XCTUnwrap(
                    db.query("SELECT last_insert_rowid()") { $0.int(0) }.first),
                "https://a.test/1", "Zero day found", "",
                "details about android",
                Date().sqlText,
            ]
        )
        let hits = try db.query(
            "SELECT rowid FROM articles_fts WHERE articles_fts MATCH ?",
            ["\"zero day\""]
        ) { $0.int(0) }
        XCTAssertEqual(hits.count, 1)
        try db.run("DELETE FROM feeds")
        XCTAssertEqual(
            try db.query("SELECT count(*) FROM articles") { $0.int(0) }, [0])
    }
}

final class DatabaseSafetyTests: XCTestCase {
    private func legacyDatabase(at path: String) throws {
        let db = try Database(path: path)
        try db.execute("ALTER TABLE feeds DROP COLUMN custom_title")
        try db.run(
            "INSERT INTO feeds(url, title) VALUES('https://a.com/f', 'A')")
    }

    func testBackupMadeBeforeMigrationOnly() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        try legacyDatabase(at: path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + ".bak"))
        _ = try Database(path: path)
        XCTAssertTrue(FileManager.default.fileExists(atPath: path + ".bak"))
        let backup = try Database(path: path + ".bak")
        XCTAssertEqual(
            try backup.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 1)
    }

    func testNoMigrationNoBackupAndNoFreshBackup() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        _ = try Database(path: path)
        _ = try Database(path: path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path + ".bak"))
    }

    func testBackupKeepsOnlyLatest() throws {
        let path = try tempDir().appendingPathComponent("o.db").path
        try legacyDatabase(at: path)
        _ = try Database(path: path)
        try legacyDatabase2(path)
        _ = try Database(path: path)
        let backup = try Database(path: path + ".bak")
        XCTAssertEqual(
            try backup.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 2)
    }

    private func legacyDatabase2(_ path: String) throws {
        let db = try Database(path: path)
        try db.run(
            "INSERT INTO feeds(url, title) VALUES('https://b.com/f', 'B')")
        try db.execute("ALTER TABLE feeds DROP COLUMN custom_title")
    }

    func testBrokenFileIsMovedAsideAndFreshStarts() throws {
        let dir = try tempDir()
        let path = dir.appendingPathComponent("o.db").path
        try Data("this is not a database at all".utf8).write(
            to: URL(fileURLWithPath: path))
        let db = Database.openOrRecover(path: path)
        XCTAssertEqual(
            try db.query("SELECT count(*) FROM feeds") { $0.int(0) }[0], 0)
        let names = try FileManager.default.contentsOfDirectory(
            atPath: dir.path)
        XCTAssertTrue(names.contains { $0.hasPrefix("o.db.broken-") })
    }

    func testWALAndBusyTimeout() throws {
        let db = try Database(
            path: try tempDir().appendingPathComponent("o.db").path)
        XCTAssertEqual(
            try db.query("PRAGMA journal_mode") { $0.text(0) }[0], "wal")
        XCTAssertEqual(
            try db.query("PRAGMA busy_timeout") { $0.int(0) }[0], 3000)
    }
}
import XCTest

@testable import OpenRSS

private actor Gauge {
    var running = 0
    var peak = 0
    var total = 0
    func enter() {
        running += 1
        total += 1
        peak = max(peak, running)
    }

    func leave() { running -= 1 }
}

@MainActor
final class LibraryTests: XCTestCase {
    func testSlidingWindowNeverExceedsLimit() async {
        let gauge = Gauge()
        var seen = 0
        await Library.slidingWindow(
            Array(0..<40), limit: 5,
            work: { _ in
                await gauge.enter()
                try? await Task.sleep(nanoseconds: 2_000_000)
                await gauge.leave()
                return 1
            },
            each: { seen += $0 })
        let peak = await gauge.peak
        XCTAssertEqual(seen, 40)
        XCTAssertLessThanOrEqual(peak, 5)
        XCTAssertGreaterThan(peak, 1)
    }

    func testRefreshAllCapsAtEightAndKeepsState() async throws {
        let gauge = Gauge()
        let dir = try tempDir()
        let library = Library(databaseURL: dir.appendingPathComponent("a.db")) {
            _ in
            await gauge.enter()
            try? await Task.sleep(nanoseconds: 2_000_000)
            await gauge.leave()
            return empty()
        }
        for index in 0..<30 {
            try library.db.run(
                "INSERT INTO feeds(url, title) VALUES(?, ?)",
                ["https://e\(index).com/f", "f\(index)"])
        }
        library.reload()
        await library.refreshAll()
        let peak = await gauge.peak
        let total = await gauge.total
        XCTAssertEqual(total, 30)
        XCTAssertLessThanOrEqual(peak, 8)
        XCTAssertFalse(library.isRefreshing)
        XCTAssertNotNil(library.lastRefreshed)
    }

    func testFailuresAreReadableAndRateLimitBacksOff() async throws {
        let dir = try tempDir()
        let library = Library(databaseURL: dir.appendingPathComponent("a.db")) {
            feed in
            if feed.url.contains("slow") {
                throw FeedError.rateLimited(retryAfter: 600)
            }
            throw URLError(.timedOut)
        }
        try library.db.run(
            "INSERT INTO feeds(url, title) VALUES('https://slow.com/f', 's')")
        try library.db.run(
            "INSERT INTO feeds(url, title) VALUES('https://other.com/f', 'o')")
        library.reload()
        await library.refreshAll()
        let messages = Set(library.failures.values)
        XCTAssertTrue(messages.contains { $0.contains("timed out") })
        XCTAssertTrue(messages.contains { $0.contains("10 minutes") })
        let slow = try XCTUnwrap(
            library.feeds.first { $0.url.contains("slow") })
        XCTAssertNotNil(library.backoff[slow.id])
    }

    func testAddFeedDetectsDuplicatesAndRejectsBadSchemes() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty("Example") }
        let first = await library.addFeed("https://example.com/feed/")
        XCTAssertNil(first)
        let again = await library.addFeed("http://www.example.com/feed")
        XCTAssertEqual(again, "Already subscribed to Example.")
        let bad = await library.addFeed("ftp://example.com/feed")
        XCTAssertEqual(bad, FeedError.badURL.errorDescription)
        XCTAssertEqual(library.feeds.count, 1)
    }

    func testRenamePersistsAcrossRefresh() async throws {
        let dir = try tempDir()
        let path = dir.appendingPathComponent("a.db")
        let library = Library(databaseURL: path) { _ in empty("Server Title") }
        _ = await library.addFeed("https://example.com/feed")
        let id = try XCTUnwrap(library.feeds.first).id
        XCTAssertEqual(library.feeds.first?.title, "Server Title")
        library.renameFeed(id, "  Mine ")
        await library.refreshAll()
        XCTAssertEqual(library.feeds.first?.title, "Mine")
        let reopened = Library(databaseURL: path) { _ in empty("Server Title") }
        XCTAssertEqual(reopened.feeds.first?.title, "Mine")
        reopened.renameFeed(id, "")
        await reopened.refreshAll()
        XCTAssertEqual(reopened.feeds.first?.title, "Server Title")
    }
}
import XCTest

@testable import OpenRSS

private func tempDB() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString)
    try FileManager.default.createDirectory(
        at: dir, withIntermediateDirectories: true)
    return dir.appendingPathComponent("a.db")
}

private func article(_ link: String, _ title: String, hoursAgo: Double = 1)
    -> ParsedArticle
{
    ParsedArticle(
        link: link, title: title, author: "", authorEmail: "",
        pubDate: Date().addingTimeInterval(-hoursAgo * 3600),
        content: "<p>\(title)</p>")
}

@MainActor
final class FeatureSetTests: XCTestCase {
    private func library(_ results: [String: [ParsedArticle]]) throws -> Library
    {
        Library(databaseURL: try tempDB()) { feed in
            FetchResult(title: feed.url, articles: results[feed.url] ?? [])
        }
    }

    func testFolderSelectionShowsOnlyThatFoldersArticles() async throws {
        let library = try library([
            "https://a.test/feed": [article("https://a.test/1", "Alpha")],
            "https://b.test/feed": [article("https://b.test/1", "Beta")],
        ])
        _ = await library.addFeed("https://a.test/feed")
        _ = await library.addFeed("https://b.test/feed")
        let a = try XCTUnwrap(
            library.feeds.first { $0.url == "https://a.test/feed" })
        library.setFolder("News", for: a)
        XCTAssertEqual(library.folders, ["News"])

        library.selectedFeed = Library.folderID(0)
        XCTAssertEqual(library.articles.map(\.title), ["Alpha"])
        XCTAssertEqual(library.title, "News")

        library.markFeedRead(Library.folderID(0))
        library.selectedFeed = 0
        XCTAssertEqual(
            library.articles.filter { !$0.read }.map(\.title), ["Beta"])
    }

    func testDigestIsUnreadFromLastDayGroupedByFeed() async throws {
        let library = try library([
            "https://a.test/feed": [
                article("https://a.test/1", "Fresh"),
                article("https://a.test/2", "Old", hoursAgo: 72),
            ],
            "https://b.test/feed": [article("https://b.test/1", "Other")],
        ])
        _ = await library.addFeed("https://a.test/feed")
        _ = await library.addFeed("https://b.test/feed")
        library.selectedFeed = Library.digestID
        XCTAssertEqual(Set(library.articles.map(\.title)), ["Fresh", "Other"])
        XCTAssertEqual(library.daySections.count, 2)

        let fresh = try XCTUnwrap(
            library.articles.first { $0.title == "Fresh" })
        library.setRead(fresh.id, true)
        library.selectedFeed = 0
        library.selectedFeed = Library.digestID
        XCTAssertEqual(library.articles.map(\.title), ["Other"])
    }

    func testSavedSearchesAreDeduplicated() throws {
        UserDefaults.standard.removeObject(forKey: Prefs.savedSearchesKey)
        let library = try library([:])
        library.query = "  android  "
        library.saveCurrentSearch()
        library.saveCurrentSearch()
        library.query = ""
        library.saveCurrentSearch()
        XCTAssertEqual(library.savedSearches, ["android"])
        library.removeSavedSearch("android")
        XCTAssertTrue(library.savedSearches.isEmpty)
        UserDefaults.standard.removeObject(forKey: Prefs.savedSearchesKey)
    }

    func testNotificationTextAndFeedRuleFlags() async throws {
        XCTAssertEqual(
            Notifier.summary(feed: "F", count: 1, firstTitle: "T").body, "T")
        XCTAssertEqual(
            Notifier.summary(feed: "F", count: 3, firstTitle: "T").body,
            "T and 2 more")

        let library = try library([
            "https://a.test/feed": [article("https://a.test/1", "One")]
        ])
        _ = await library.addFeed("https://a.test/feed")
        let feed = try XCTUnwrap(library.feeds.first)
        XCTAssertFalse(feed.notify)
        XCTAssertFalse(feed.fullPage)
        library.setFullPage(true, for: feed)
        XCTAssertTrue(try XCTUnwrap(library.feeds.first).fullPage)
        library.setFullPage(false, for: feed)
        XCTAssertFalse(try XCTUnwrap(library.feeds.first).fullPage)
    }

    func testSettingsFileListsEveryPreference() throws {
        let url = URL(
            fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString
                + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let file = SettingsFile(url: url, defaults: defaults)
        file.keepPerFeed = (get: { 0 }, set: { _ in })
        file.savedSearches = (get: { ["x"] }, set: { _ in })
        let text = file.serialized()
        for key in [
            "theme", "compact_list", "show_summaries", "text_size",
            "refresh_minutes", "mark_read_on_open",
            "hidden_browser", "muted_words", "keep_per_feed", "sort_order",
            "reader_font", "article_width", "saved_searches",
        ] {
            XCTAssertTrue(text.contains("\"\(key)\""), key)
        }
    }
}
import XCTest

@testable import OpenRSS

final class ReaderFeatureTests: XCTestCase {
    func testMarkdownConversion() {
        let html =
            "<h2>Title</h2><p>Hi <a href=\"https://x.test/a\">there</a> &amp; <strong>bold</strong></p><ul><li>one</li><li>two</li></ul><script>x()</script>"
        XCTAssertEqual(
            htmlToMarkdown(html),
            "## Title\n\nHi [there](https://x.test/a) & **bold**\n\n- one\n- two"
        )
    }

    func testAboveBelow() {
        XCTAssertEqual(idsAbove([1, 2, 3, 4], of: 3), [1, 2])
        XCTAssertEqual(idsBelow([1, 2, 3, 4], of: 3), [4])
        XCTAssertEqual(idsBelow([1, 2], of: 9), [])
    }

    func testTimeLabel() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let locale = Locale(identifier: "en_US")
        let now = Date(timeIntervalSince1970: 1_766_059_200)
        XCTAssertEqual(
            timeLabel(
                now.addingTimeInterval(-7300), now: now, calendar: calendar,
                locale: locale), "2h")
        XCTAssertEqual(
            timeLabel(
                now.addingTimeInterval(-300), now: now, calendar: calendar,
                locale: locale), "5m")
        XCTAssertEqual(
            timeLabel(
                now.addingTimeInterval(-86400 * 3), now: now,
                calendar: calendar, locale: locale), "Dec 15")
    }
}
import XCTest

@testable import OpenRSS

final class SearchTests: XCTestCase {
    func testKeywordsAndRanking() {
        XCTAssertEqual(
            keywords(in: #"android "zero day", a"#), ["android", "zero day"])
        let row = { (id: Int64, text: String) in
            (
                article: Article(
                    id: id, feedTitle: "", link: "", title: "", author: "",
                    pubDate: nil,
                    summary: "", read: false, starred: false), text: text
            )
        }
        let ranked = rank(
            [
                row(1, "an android bug"), row(2, "android zero day exploit"),
                row(3, "cooking"),
            ],
            keywords: ["android", "zero day"])
        XCTAssertEqual(ranked.map(\.article.id), [2, 1])
        XCTAssertEqual(ranked[0].matched, 2)
    }

    func testFuzzyCommandMatching() {
        XCTAssertTrue(fuzzyMatches("mar rd", "Mark everything here as read"))
        XCTAssertTrue(fuzzyMatches("DARK", "Theme: dark"))
        XCTAssertFalse(fuzzyMatches("zzz", "Theme: dark"))
        XCTAssertTrue(fuzzyMatches("", "anything"))
    }
}
import XCTest

@testable import OpenRSS

final class SettingsFileTests: XCTestCase {
    @MainActor
    func testSettingsFileRoundTrip() throws {
        let url = URL(
            fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString
                + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let file = SettingsFile(url: url, defaults: defaults)
        var cap = 0
        file.keepPerFeed = (get: { cap }, set: { cap = $0 })

        try Data(
            #"{"theme": "dark", "text_size": 99, "muted_words": ["deal", "giveaway"], "keep_per_feed": 250, "sort_order": "oldest", "reader_font": "comic"}"#
                .utf8
        ).write(to: url)
        file.load()
        XCTAssertEqual(defaults.integer(forKey: Prefs.appearanceKey), 2)
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 26)
        XCTAssertEqual(
            defaults.string(forKey: Prefs.mutedWordsKey), "deal, giveaway")
        XCTAssertEqual(cap, 250)
        XCTAssertEqual(defaults.string(forKey: Prefs.sortOrderKey), "oldest")
        XCTAssertNil(defaults.string(forKey: Prefs.readerFontKey))
        XCTAssertTrue(file.serialized().contains(#""reader_font" : "sans""#))

        defaults.set(1, forKey: Prefs.appearanceKey)
        file.sync()
        XCTAssertTrue(
            try String(contentsOf: url, encoding: .utf8).contains(
                #""theme" : "light""#))

        try Data("{ nope".utf8).write(to: url)
        file.load()
        XCTAssertNotNil(file.error)
    }

    @MainActor
    func testAdRulesCompileAndHideAdContainers() async throws {
        let list = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "test-reader", encodedContentRuleList: PageCleaner.ruleJSON
        )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(try XCTUnwrap(list))
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let window = NSWindow(contentRect: web.frame, styleMask: [], backing: .buffered, defer: false)
        window.contentView = web
        web.loadHTMLString(#"<div class="advertisement" id="a">Buy</div><p id="b">Story</p>"#, baseURL: nil)
        try await Task.sleep(for: .seconds(1))

        let script = "getComputedStyle(document.getElementById('a')).display + '/' + getComputedStyle(document.getElementById('b')).display"
        let display = try await web.evaluateJavaScript(script) as? String
        XCTAssertEqual(display, "none/block")
    }

    func testExtractorKeepsArticleAndDropsPageJunk() throws {
        let paragraph = String(repeating: "A real sentence about the story that goes on for a while. ", count: 8)
        let html = """
        <html><head><script>window.cookieBanner()</script></head><body>
        <nav><a href="/">Home</a> Subscribe to our nav menu</nav>
        <div id="cmp-overlay" class="cookie-consent">Consent to Cookies and Data Processing <button>Accept all</button></div>
        <div class="page"><div class="entry">
          <h1>The Real Title</h1>
          <p>\(paragraph)</p>
          <div class="author-box"><p>By Dipan Saha, a writer at the site. Sign in to your MakeUseOf account</p></div>
          <p>Keep up with SlashGear: follow us everywhere.</p>
          <div class="ad-slot">Advertisement: buy things</div>
          <p>\(paragraph)</p>
          <img data-src="https://img.test/photo.jpg" alt="Photo">
          <img src="https://track.test/p.gif" width="1" height="1">
          <p>\(paragraph) <a href="javascript:alert(1)">bad</a> <a href="https://ok.test/x">good</a></p>
        </div></div>
        <aside><p>\(paragraph)</p></aside>
        </body></html>
        """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8), title: "The Real Title"))
        XCTAssertTrue(result.contains("A real sentence about the story"))
        XCTAssertFalse(result.contains("The Real Title"))
        XCTAssertFalse(result.contains("Sign in to your"))
        XCTAssertFalse(result.contains("Keep up with"))
        XCTAssertTrue(result.contains(#"src="https://img.test/photo.jpg""#))
        XCTAssertTrue(result.contains(#"href="https://ok.test/x""#))
        XCTAssertFalse(result.contains("javascript:"))
        XCTAssertFalse(result.contains("track.test"))
        XCTAssertFalse(result.contains("Consent"))
        XCTAssertFalse(result.contains("Advertisement"))
        XCTAssertFalse(result.contains("Subscribe"), result)
        XCTAssertFalse(result.contains("<script"))
}
import SwiftUI
import XCTest

@testable import OpenRSS

@MainActor
final class LayoutTests: XCTestCase {
    private func descendants(of view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap { descendants(of: $0) }
    }

    func testColumnsFillTheWindowHeight() throws {
        _ = NSApplication.shared
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true)
        let library = Library(databaseURL: dir.appendingPathComponent("a.db")) {
            _ in FetchResult(title: "T", articles: [])
        }
        let settings = SettingsFile(
            url: dir.appendingPathComponent("s.json"),
            defaults: UserDefaults(suiteName: UUID().uuidString)!)

        let host = NSHostingView(
            rootView: ContentView().environment(library).environment(settings)
                .frame(width: 1200, height: 900))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 900),
            styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = NSRect(x: 0, y: 0, width: 1200, height: 900)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        host.layoutSubtreeIfNeeded()

        let tallest =
            descendants(of: host).filter { $0 is NSScrollView }
            .map(\.frame.height).max() ?? 0
        XCTAssertGreaterThan(tallest, host.bounds.height - 160)
        window.close()
    }

    }
}
import XCTest

@testable import OpenRSS

final class SidebarStyleTests: XCTestCase {
    func testClipboardURL() {
        XCTAssertEqual(
            Style.clipboardURL(" https://example.com/feed \n"),
            "https://example.com/feed")
        XCTAssertEqual(Style.clipboardURL("HTTP://a.org"), "HTTP://a.org")
        XCTAssertNil(Style.clipboardURL("hello world"))
        XCTAssertNil(Style.clipboardURL("https://a.org https://b.org"))
        XCTAssertNil(Style.clipboardURL("ftp://a.org"))
        XCTAssertNil(Style.clipboardURL("example.com"))
        XCTAssertNil(Style.clipboardURL(nil))
    }
}
