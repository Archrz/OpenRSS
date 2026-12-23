import XCTest

@testable import Watchpost

final class ParserEdgeTests: XCTestCase {
    private func parse(_ xml: String) throws -> FetchResult {
        try FeedClient.parse(Data(xml.utf8))
    }

    private func rss(_ items: String) throws -> FetchResult {
        try parse("<rss><channel><title>T</title>\(items)</channel></rss>")
    }

    private func item(_ title: String, _ link: String = "https://a.test/1")
        -> String
    {
        "<item><title>\(title)</title><link>\(link)</link></item>"
    }

    func testSameLinkWithDifferentGuidsKeepsEveryEntry() throws {
        let r = try parse(
            """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>T</title>\
            <entry><id>one</id><title>A</title><link rel="alternate" href="https://a.test/d"/></entry>\
            <entry><id>two</id><title>B</title><link rel="alternate" href="https://a.test/d"/></entry>\
            <entry><id>solo</id><title>C</title><link rel="alternate" href="https://a.test/c"/></entry></feed>
            """)
        XCTAssertEqual(Set(r.articles.map(\.link)).count, 3)
        XCTAssertTrue(r.articles.contains { $0.link == "https://a.test/c" })
    }

    func testMediaDescriptionDoesNotReplaceTheRealDescription() throws {
        let r = try parse(
            """
            <rss xmlns:media="http://search.yahoo.com/mrss/"><channel><title>T</title>\
            <item><title>A</title><link>https://a.test/1</link>\
            <media:description>alt text</media:description><description>real body</description></item>\
            </channel></rss>
            """)
        XCTAssertEqual(r.articles[0].content, "real body")
    }

    func testDuplicateNamespaceDeclarationStillParses() throws {
        let r = try parse(
            """
            <rss xmlns:atom="http://www.w3.org/2005/Atom" xmlns:atom="http://www.w3.org/2005/Atom">\
            <channel><title>T</title>\(item("A"))</channel></rss>
            """)
        XCTAssertEqual(r.articles.count, 1)
    }

    func testTruncatedFeedKeepsTheBetterRepairedParse() throws {
        let xml =
            "<rss><channel><title>T</title>\(item("A"))<item><title>B & C</title><link>https://a.test/2</link></item>\(item("D", "https://a.test/3"))</channel></rss>"
        XCTAssertEqual(try parse(xml).articles.count, 3)
    }

    func testISODateWithoutTimezone() throws {
        let r = try rss(
            "<item><title>A</title><link>https://a.test/1</link><pubDate>2026-12-19T11:00:00</pubDate></item>")
        XCTAssertNotNil(r.articles[0].pubDate)
    }

    func testJSONFeedWithByteOrderMark() throws {
        let json = "\u{FEFF}{\"title\":\"J\",\"items\":[{\"id\":\"1\",\"url\":\"https://a.test/1\",\"title\":\"A\"}]}"
        XCTAssertEqual(try parse(json).articles.count, 1)
    }

    func testEnclosureImageFillsAnEmptyItem() throws {
        let r = try parse(
            """
            <rss><channel><title>T</title><item><title>A</title><link>https://a.test/1</link>\
            <enclosure url="https://a.test/p.jpg" type="image/jpeg" length="1"/></item></channel></rss>
            """)
        XCTAssertEqual(r.articles[0].content, #"<img src="https://a.test/p.jpg">"#)
    }

    func testLeadingWhitespaceBeforeXMLDeclaration() throws {
        let r = try parse(
            "\n\n<?xml version=\"1.0\"?><rss><channel><title>T</title>\(item("A"))</channel></rss>"
        )
        XCTAssertEqual(r.articles.count, 1)
    }

    func testHTMLEntityOutsideCDATAKeepsArticles() throws {
        let r = try rss(item("A&nbsp;B") + item("C", "https://a.test/2"))
        XCTAssertEqual(r.articles.count, 2)
    }

    func testBareAmpersandKeepsArticles() throws {
        let r = try rss(item("Tom & Jerry", "https://a.test/1?a=1&b=2"))
        XCTAssertEqual(r.articles.count, 1)
    }

    func testTruncatedFeedKeepsParsedItems() throws {
        let r = try parse(
            "<rss><channel><title>T</title>\(item("A"))<item><title>B</title><link>https://a.te"
        )
        XCTAssertEqual(r.articles.count, 1)
    }

    func testNonURLGuidIsNotUsedAsLink() throws {
        let r = try rss(
            "<item><title>A</title><guid isPermaLink=\"false\">abc-123</guid></item>"
        )
        XCTAssertTrue(r.articles.first?.link.isEmpty ?? true)
    }

    func testDateFormats() {
        for raw in [
            "Mon, 02 Jan 2006 15:04:05 GMT", "Mon, 2 Jan 06 15:04:05 +0000",
            "Mon, 02 Jan 2006 15:04:05 +0000 (UTC)",
            "2006-01-02T15:04:05Z", "2006-01-02T15:04:05.123+01:00",
            "2006-01-02 15:04:05", "2006-01-02", "Mon, 02 Jan 2006 15:04 EST",
            "Monday, 02-Jan-06 15:04:05 GMT", "02 Jan 2006",
            "Mon, 02 Jan 2006 15:04:05 UT",
        ] {
            XCTAssertNotNil(parseDate(raw), raw)
        }
    }

    func testTwoDigitYearsMeanThisCentury() {
        let year = { (raw: String) -> Int? in
            parseDate(raw).map {
                Calendar(identifier: .gregorian).component(
                    .year, from: $0)
            }
        }
        XCTAssertEqual(year("Fri, 18 Dec 26 21:00:59 -0500"), 2026)
        XCTAssertEqual(year("Fri, 18 Dec 2026 21:00:59 -0500"), 2026)
        XCTAssertEqual(year("Monday, 02-Jan-06 15:04:05 GMT"), 2006)
    }

    func testAtomRelativeAndMultipleLinks() throws {
        let r = try parse(
            """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>T</title><entry><title>A</title>\
            <link rel="replies" href="https://a.test/c"/><link rel="alternate" href="https://a.test/1"/>\
            <link rel="enclosure" href="https://a.test/x.mp3"/><id>tag:a,1</id></entry></feed>
            """)
        XCTAssertEqual(r.articles.first?.link, "https://a.test/1")
    }

    func testRDFFeed() throws {
        let r = try parse(
            """
            <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#" xmlns="http://purl.org/rss/1.0/" xmlns:dc="http://purl.org/dc/elements/1.1/">\
            <channel><title>T</title></channel><item><title>A</title><link>https://a.test/1</link><dc:date>2026-01-02T03:04:05Z</dc:date></item></rdf:RDF>
            """)
        XCTAssertEqual(r.articles.first?.link, "https://a.test/1")
        XCTAssertNotNil(r.articles.first?.pubDate)
    }

    func testJSONFeedVariants() throws {
        let r = try FeedClient.parse(
            Data(
                #"{"version":"https://jsonfeed.org/version/1.1","title":"T","items":[{"id":"1","url":"https://a.test/1","title":"A","content_text":"x","date_published":"2026-01-02T03:04:05+00:00"},{"id":"2","external_url":"https://b.test/2","title":"B"}]}"#
                    .utf8))
        XCTAssertEqual(r.articles.count, 2)
        XCTAssertEqual(r.articles[1].link, "https://b.test/2")
    }

    func testAuthorFormats() {
        XCTAssertEqual(parseRSSAuthor("Malcolm Owen <m@a.test>").name, "Malcolm Owen")
        XCTAssertEqual(parseRSSAuthor("Malcolm Owen <m@a.test>").email, "m@a.test")
        XCTAssertEqual(parseRSSAuthor("m@a.test (Malcolm Owen)").name, "Malcolm Owen")
        XCTAssertEqual(parseRSSAuthor("Just A Name").name, "Just A Name")
        XCTAssertEqual(parseRSSAuthor("<m@a.test>").name, "m@a.test")
    }

    func testInvisibleEntitiesAreDecoded() {
        XCTAssertEqual(summarize("a&zwnj;b&shy;c"), "a\u{200C}b\u{AD}c")
        XCTAssertEqual("a&ensp;b&emsp;c".entitiesDecoded, "a\u{2002}b\u{2003}c")
    }

    func testXHTMLContentKeepsMarkup() throws {
        let xml = """
            <?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom"><title>F</title>
            <entry><title type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml">Hello <b>World</b></div></title>
            <link href="https://x.test/1"/><updated>2026-01-02T03:04:05Z</updated>
            <content type="xhtml"><div xmlns="http://www.w3.org/1999/xhtml"><p>One <a href="https://x.test/a?b=1&amp;c=2">link</a> &amp; more</p></div></content></entry></feed>
            """
        let result = try FeedClient.parse(Data(xml.utf8))
        XCTAssertEqual(result.articles.count, 1)
        XCTAssertTrue(result.articles[0].content.contains("<p>One <a href=\"https://x.test/a?b=1&amp;c=2\">link</a> &amp; more</p>"))
        XCTAssertTrue(result.articles[0].title.contains("World"))
    }

    func testYouTubeAndPodcastDescriptionsAreRead() throws {
        let youtube = """
            <?xml version="1.0"?><feed xmlns="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/"><title>Y</title>
            <entry><title>Video</title><link rel="alternate" href="https://y.test/v"/>
            <media:group><media:title>Video</media:title><media:description>Video notes here</media:description></media:group></entry></feed>
            """
        XCTAssertEqual(try FeedClient.parse(Data(youtube.utf8)).articles[0].content, "Video notes here")
        let podcast = """
            <?xml version="1.0"?><rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd"><channel><title>P</title>
            <item><title>Ep</title><link>https://p.test/1</link><itunes:summary>Episode notes</itunes:summary></item></channel></rss>
            """
        XCTAssertEqual(try FeedClient.parse(Data(podcast.utf8)).articles[0].content, "Episode notes")
    }

    func testTitleMarkupAndLayeredEntitiesAreCleaned() {
        XCTAssertEqual("in <i>Drosophila</i> flies".cleanedTitle, "in Drosophila flies")
        XCTAssertEqual("The <em>Dune </em>Movies".cleanedTitle, "The Dune Movies")
        XCTAssertEqual("Django&amp;#x27;s goal".cleanedTitle, "Django's goal")
        XCTAssertEqual("Styling &#060;audio&gt; and &#060;video&gt;".cleanedTitle, "Styling <audio> and <video>")
    }

    func testMoreDateShapesParse() {
        for raw in [
            "Dec 18, 2026 00:00:00-0600", "Dec 18, 2026", "Fri, 18 Dec 2026 10:00:00 Z",
            "2026-12-18\nT10:00:00\nZ", "Fri, 18 Dec 2026 10:00:00",
        ] {
            XCTAssertNotNil(parseDate(raw), raw)
        }
    }
}
