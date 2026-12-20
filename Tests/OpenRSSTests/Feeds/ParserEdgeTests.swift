import XCTest

@testable import OpenRSS

final class ParserEdgeTests: XCTestCase {
    private func parse(_ xml: String) throws -> FetchResult {
        try FeedClient.parse(Data(xml.utf8))
    }

    func testLeadingWhitespaceBeforeXMLDeclaration() throws {
        let r = try parse(
            "\n\n<?xml version=\"1.0\"?><rss><channel><title>T</title><item><title>A</title><link>https://a.test/1</link></item></channel></rss>"
        )
        XCTAssertEqual(r.articles.count, 1)
    }

    func testHTMLEntityOutsideCDATAKeepsArticles() throws {
        let r = try parse(
            "<rss><channel><title>T</title><item><title>A&nbsp;B</title><link>https://a.test/1</link></item><item><title>C</title><link>https://a.test/2</link></item></channel></rss>"
        )
        XCTAssertEqual(r.articles.count, 2)
    }

    func testBareAmpersandKeepsArticles() throws {
        let r = try parse(
            "<rss><channel><title>T</title><item><title>Tom & Jerry</title><link>https://a.test/1?a=1&b=2</link></item></channel></rss>"
        )
        XCTAssertEqual(r.articles.count, 1)
    }

    func testTruncatedFeedKeepsParsedItems() throws {
        let r = try parse(
            "<rss><channel><title>T</title><item><title>A</title><link>https://a.test/1</link></item><item><title>B</title><link>https://a.te"
        )
        XCTAssertEqual(r.articles.count, 1)
    }

    func testNonURLGuidIsNotUsedAsLink() throws {
        let r = try parse(
            "<rss><channel><title>T</title><item><title>A</title><guid isPermaLink=\"false\">abc-123</guid></item></channel></rss>"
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
    }
}
