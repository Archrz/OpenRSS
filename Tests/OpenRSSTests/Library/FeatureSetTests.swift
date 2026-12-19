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

    func testRemoveAllFeedsDeletesFeedsAndArticles() async throws {
        let library = try library([
            "https://a.test/feed": [article("https://a.test/1", "Alpha")],
            "https://b.test/feed": [article("https://b.test/1", "Beta")],
        ])
        _ = await library.addFeed("https://a.test/feed")
        _ = await library.addFeed("https://b.test/feed")
        library.removeAllFeeds()
        XCTAssertTrue(library.feeds.isEmpty)
        XCTAssertEqual(library.articleTotal, 0)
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
            "hidden_browser", "muted_words", "alert_words", "keep_per_feed", "sort_order",
            "reader_font", "article_width", "saved_searches",
        ] {
            XCTAssertTrue(text.contains("\"\(key)\""), key)
        }
    }
}
