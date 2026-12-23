import XCTest

@testable import Watchpost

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

    func testPlusRequiresAllAndMinusExcludes() {
        XCTAssertEqual(keywords(in: "cve+android -windows"), ["cve+android"])
        XCTAssertEqual(exclusions(in: "cve+android -windows"), ["windows"])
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
                row(1, "Android CVE fixed"), row(2, "Android news"),
                row(3, "Android CVE on Windows"),
            ],
            keywords: ["cve+android"], excluding: ["windows"])
        XCTAssertEqual(ranked.map(\.article.id), [1])
    }

    func testExclusionMatchesWholeWordsAndDiacriticsFold() {
        let row = { (id: Int64, text: String) in
            (
                article: Article(
                    id: id, feedTitle: "", link: "", title: "", author: "",
                    pubDate: nil, summary: "", read: false, starred: false),
                text: text
            )
        }
        let results = rank(
            [row(1, "Apple said it again"), row(2, "Apple adds ai tools")],
            keywords: ["apple"], excluding: ["ai"])
        XCTAssertEqual(results.map(\.article.id), [1])
        XCTAssertEqual(
            rank([row(3, "Visiting a café in Oslo")], keywords: ["cafe"]).count, 1)
    }

    func testLoneHyphenAndPlusAlertEntries() {
        XCTAssertFalse(Prefs.matches(["-"], in: "a well-known thing"))
        XCTAssertTrue(Prefs.matches(["android+cve"], in: "cve found in android"))
    }

    func testTrailingHyphenIsIgnored() {
        XCTAssertEqual(keywords(in: "claude+code-"), ["claude+code"])
        XCTAssertEqual(keywords(in: "zero-day"), ["zero-day"])
        XCTAssertTrue(Prefs.matches(["claude+code-"], in: "claude code is out"))
    }
}
