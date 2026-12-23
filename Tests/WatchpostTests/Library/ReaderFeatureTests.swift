import XCTest

@testable import Watchpost

final class ReaderFeatureTests: XCTestCase {
    func testMarkdownConversion() {
        let html =
            "<h2>Title</h2><p>Hi <a href=\"https://x.test/a\">there</a> &amp; <strong>bold</strong></p><ul><li>one</li><li>two</li></ul><script>x()</script>"
        XCTAssertEqual(
            htmlToMarkdown(html),
            "## Title\n\nHi [there](https://x.test/a) & **bold**\n\n- one\n- two"
        )
    }

    func testCleanLinkDropsTrackingOnly() {
        func link(_ url: String) -> String {
            Article(
                id: 1, feedTitle: "", link: url, title: "", author: "",
                pubDate: nil, summary: "", read: false, starred: false
            ).cleanLink
        }
        XCTAssertEqual(
            link("https://x.test/a?utm_source=rss&id=7&fbclid=z#top"),
            "https://x.test/a?id=7")
        XCTAssertEqual(
            link("https://x.test/a/?utm_medium=feed"), "https://x.test/a/")
        XCTAssertEqual(link("https://x.test/a"), "https://x.test/a")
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
