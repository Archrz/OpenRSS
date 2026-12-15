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
