import WebKit
import XCTest

@testable import OpenRSS

final class ExtractorTests: XCTestCase {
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

}
import XCTest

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
        let json = #"{"title":"J","items":[{"id":"1","url":"https://c.test/3","title":"Three","content_html":"<p>x</p>","date_published":"2024-05-01T10:00:00Z","authors":[{"name":"Cy"}]}]}"#
        let result = try FeedClient.parse(Data(json.utf8))
        XCTAssertEqual(result.title, "J")
        XCTAssertEqual(result.articles[0].author, "Cy")
        XCTAssertEqual(result.articles[0].link, "https://c.test/3")
    }

    func testNotAFeed() {
        XCTAssertThrowsError(try FeedClient.parse(Data("<html><body>hi</body></html>".utf8)))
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

        }
        let ranked = rank([row(1, "an android bug"), row(2, "android zero day exploit"), row(3, "cooking")], keywords: ["android", "zero day"])
        XCTAssertEqual(ranked.map(\.article.id), [2, 1])
        XCTAssertEqual(ranked[0].matched, 2)
}
import XCTest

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

}
import XCTest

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
    }

    func testDiscoverFeedFromWebsite() {
        let html = #"<html><head><link rel="stylesheet" href="/a.css"><LINK rel="alternate" type="application/rss+xml" href="/feed.xml"></head></html>"#
        let url = FeedClient.discoverFeed(in: Data(html.utf8), base: URL(string: "https://x.test/blog")!)
        XCTAssertEqual(url?.absoluteString, "https://x.test/feed.xml")
        XCTAssertNil(FeedClient.discoverFeed(in: Data("<html></html>".utf8), base: URL(string: "https://x.test")!))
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

final class SearchTests: XCTestCase {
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
    }

    func testExtractorGivesUpOnThinPages() {
        XCTAssertNil(ArticleExtractor.extract(from: Data("<html><body><p>Too short.</p></body></html>".utf8)))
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
