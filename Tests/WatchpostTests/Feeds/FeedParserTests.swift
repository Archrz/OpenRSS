import XCTest

@testable import Watchpost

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
        let soon = Date().addingTimeInterval(120)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        XCTAssertThrowsError(
            try FeedClient.check(
                status: 429, retryAfter: formatter.string(from: soon), length: 0)
        ) {
            guard case .rateLimited(let seconds) = $0 as? FeedError else {
                return XCTFail("expected rateLimited")
            }
            XCTAssertTrue((100...125).contains(seconds), "\(seconds)")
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

    func testEntitiesAreDecodedOnceInSummariesAndTitles() throws {
        XCTAssertEqual(
            summarize("<p>It&#8217;s &#x26; &amp;lt;b&amp;gt; &hellip; &bogus;</p>"),
            "It’s & &lt;b&gt; … &bogus;")
        let xml = """
            <rss><channel><title>T</title><item><title>Martin-&amp;#201;ric</title>\
            <link>https://a.test/1</link></item></channel></rss>
            """
        let result = try FeedClient.parse(Data(xml.utf8))
        XCTAssertEqual(result.articles.first?.title, "Martin-Éric")
    }
}
