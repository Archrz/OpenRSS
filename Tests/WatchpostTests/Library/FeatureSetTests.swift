import SearchSyntax
import XCTest

@testable import Watchpost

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

    func testNonWebLinksAreNotStored() async throws {
        let library = try library([
            "https://a.test/feed": [
                article("javascript:alert(1)", "Bad"),
                article("https://a.test/1", "Good"),
            ]
        ])
        _ = await library.addFeed("https://a.test/feed")
        XCTAssertEqual(library.articleTotal, 1)
    }

    func testRemoveAllFeedsKeepsSavedPages() async throws {
        let library = try library([:])
        _ = library.saveArticle(
            link: "https://saved.test/a", title: "Saved", html: "<p>body</p>")
        _ = await library.addFeed("https://a.test/feed")
        library.removeAllFeeds()
        XCTAssertEqual(library.feeds.count, 1)
        XCTAssertEqual(library.feeds.first?.url, Library.savedURL)
        XCTAssertEqual(library.savedFeed?.id, library.feeds.first?.id)
    }

    func testRemoveSavedArticleOnlyTouchesSavedPages() async throws {
        let library = try library([:])
        let keep = try XCTUnwrap(
            library.saveArticle(
                link: "https://saved.test/keep", title: "Keep", html: "<p>body</p>"))
        let drop = try XCTUnwrap(
            library.saveArticle(
                link: "https://saved.test/drop", title: "Drop", html: "<p>body</p>"))
        library.removeSavedArticle(drop)
        library.selectedFeed = try XCTUnwrap(library.savedFeed).id
        XCTAssertEqual(library.articles.map(\.id), [keep])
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

@MainActor
final class SavedPagesTests: XCTestCase {
    private func library() throws -> (Library, Counter) {
        let counter = Counter()
        let library = Library(databaseURL: try tempDir().appendingPathComponent("a.db")) {
            feed in
            counter.urls.append(feed.url)
            return empty()
        }
        return (library, counter)
    }

    final class Counter: @unchecked Sendable { var urls: [String] = [] }

    func testSavedArticleIsStoredOnceAndOpened() async throws {
        let (library, _) = try library()
        let first = try XCTUnwrap(
            library.saveArticle(link: "https://a.test/post", title: "Post", html: "<p>Hello world</p>"))
        let again = try XCTUnwrap(
            library.saveArticle(link: "https://a.test/post", title: "Post", html: "<p>Hello world</p>"))
        XCTAssertEqual(first, again)
        let error = await library.readArticle("https://a.test/post")
        XCTAssertNil(error)
        XCTAssertEqual(library.selectedArticle, first)
        XCTAssertEqual(library.title, "Saved Pages")
        XCTAssertEqual(library.visibleArticles.map(\.title), ["Post"])
    }

    func testSavedPagesAreNotRefreshedExportedOrCleared() async throws {
        let (library, counter) = try library()
        _ = await library.addFeed("https://a.test/feed")
        _ = library.saveArticle(link: "https://a.test/post", title: "Post", html: "<p>Hello</p>")
        counter.urls = []
        await library.refreshAll()
        XCTAssertEqual(counter.urls, ["https://a.test/feed"])
        XCTAssertFalse(library.exportOPML().contains("openrss://"))
        library.clearArticles()
        library.selectedFeed = try XCTUnwrap(
            library.feeds.first { $0.url == Library.savedURL }).id
        XCTAssertEqual(library.articles.count, 1)
    }

    func testBadAddressIsRejected() async throws {
        let (library, _) = try library()
        let error = await library.readArticle("ftp://a.test/x")
        XCTAssertNotNil(error)
    }

    func testPageTitlesPreferMetaThenHeadingThenTitleTag() {
        let html = #"<html><head><title>Post | Site</title><meta property="og:title" content="Post &amp; More"></head><body><h1>The <em>Post</em></h1></body></html>"#
        let titles = ArticleExtractor.pageTitles(in: Data(html.utf8))
        XCTAssertEqual(titles.display, "Post & More")
        XCTAssertEqual(titles.heading, "Post & More")
        let bare = ArticleExtractor.pageTitles(
            in: Data(#"<head><title>Only Title</title></head>"#.utf8))
        XCTAssertEqual(bare.display, "Only Title")
        XCTAssertNil(bare.heading)
    }
}

@MainActor
final class AlertInboxTests: XCTestCase {
    func testPlusRequiresEveryWord() {
        let entries = ["android+cve", "c++"]
        XCTAssertTrue(Prefs.matches(entries, in: "new cve hits android phones"))
        XCTAssertFalse(Prefs.matches(entries, in: "android news and ios patches"))
        XCTAssertTrue(Prefs.matches(entries, in: "why c++ still wins"))
    }

    func testMatchingNewArticlesLandInTheAlertsInbox() async throws {
        UserDefaults.standard.set("outage, breach", forKey: Prefs.alertWordsKey)
        defer { UserDefaults.standard.removeObject(forKey: Prefs.alertWordsKey) }
        var items = [article("https://a.test/1", "Old news")]
        let library = Library(databaseURL: try tempDir().appendingPathComponent("a.db")) {
            _ in FetchResult(title: "A", articles: items)
        }
        _ = await library.addFeed("https://a.test/feed")
        items += [
            article("https://a.test/2", "Major OUTAGE hits cloud"),
            article("https://a.test/3", "Nice weather"),
        ]
        await library.refreshAll()
        XCTAssertEqual(library.alertCount, 1)
        library.selectedFeed = Library.alertsID
        XCTAssertEqual(library.visibleArticles.map(\.title), ["Major OUTAGE hits cloud"])
        XCTAssertEqual(library.title, "Alerts")
        library.setRead(library.articles[0].id, true)
        XCTAssertEqual(library.alertCount, 0)
    }
}

final class SearchOperatorTests: XCTestCase {
    @MainActor
    func testPlusAndMinusReachTheDatabaseQuery() async throws {
        let items = [
            article("https://s.test/1", "Android CVE patched"),
            article("https://s.test/2", "Android news"),
            article("https://s.test/3", "Android CVE hits Windows"),
        ]
        let library = Library(databaseURL: try tempDir().appendingPathComponent("s.db")) {
            _ in FetchResult(title: "S", articles: items)
        }
        _ = await library.addFeed("https://s.test/feed")
        library.query = "cve+android -windows"
        await library.search()
        XCTAssertEqual(library.results.map(\.article.title), ["Android CVE patched"])
        XCTAssertEqual(library.searchPrompt, "Search all articles")
        library.selectedFeed = Library.starredID
        XCTAssertEqual(library.searchPrompt, "Search Starred")
        await library.search()
        XCTAssertTrue(library.results.isEmpty)
    }
}


@MainActor
final class SearchQualityTests: XCTestCase {
    private func library(_ items: [ParsedArticle]) async throws -> Library {
        let library = Library(databaseURL: try tempDB()) { _ in
            FetchResult(title: "Q", articles: items)
        }
        _ = await library.addFeed("https://q.test/feed")
        return library
    }

    private func titles(_ library: Library, _ query: String) async -> [String] {
        library.query = query
        await library.search()
        return library.results.map(\.article.title)
    }

    func testWordStartsMatchInflections() async throws {
        let library = try await library([
            article("https://q.test/1", "Critical vulnerabilities found in router"),
            article("https://q.test/2", "Cooking pasta"),
        ])
        let found1 = await titles(library, "vulnerab")
        XCTAssertEqual(found1, ["Critical vulnerabilities found in router"])
    }

    func testTitleMatchOutranksBodyMatchAndNewerWinsTies() async throws {
        let body = ParsedArticle(
            link: "https://q.test/body", title: "Weekly roundup", author: "", authorEmail: "",
            pubDate: Date(), content: "<p>" + String(repeating: "filler words ", count: 40) + "and a note about kubernetes in passing</p>")
        let titled = ParsedArticle(
            link: "https://q.test/title", title: "Kubernetes explained", author: "", authorEmail: "",
            pubDate: Date().addingTimeInterval(-86400 * 200), content: "<p>other text</p>")
        let library = try await library([body, titled])
        let found2 = await titles(library, "kubernetes")
        XCTAssertEqual(found2, ["Kubernetes explained", "Weekly roundup"])
        let newer = article("https://q.test/new", "Rust release notes", hoursAgo: 1)
        let older = article("https://q.test/old", "Rust release notes", hoursAgo: 24 * 90)
        let tie = try await self.library([older, newer])
        library.query = ""
        tie.query = "rust release"
        await tie.search()
        XCTAssertEqual(tie.results.map(\.article.link), ["https://q.test/new", "https://q.test/old"])
    }

    func testJapaneseSubstringIsFound() async throws {
        let library = try await library([
            article("https://q.test/ja", "ノジマが顧客情報の漏えいを発表"),
            article("https://q.test/en", "Weather today"),
        ])
        let found3 = await titles(library, "顧客情報")
        XCTAssertEqual(found3, ["ノジマが顧客情報の漏えいを発表"])
    }

    func testTyposAreCorrectedWhenNothingMatches() async throws {
        let library = try await library([
            article("https://q.test/a", "Android security patch released"),
            article("https://q.test/b", "Cooking pasta"),
        ])
        let found4 = await titles(library, "andriod")
        XCTAssertEqual(found4, ["Android security patch released"])
        XCTAssertEqual(library.correction, "android")
        let found5 = await titles(library, "zzzzzz")
        XCTAssertEqual(found5, [])
        XCTAssertNil(library.correction)
    }

    func testOperatorsFilterTheAppSearch() async throws {
        let library = try await library([
            article("https://q.test/1", "Android patch", hoursAgo: 1),
            article("https://q.test/2", "Android flaw", hoursAgo: 24 * 40),
            article("https://q.test/3", "Cooking pasta", hoursAgo: 2),
        ])
        let id = { (title: String) in library.articles.first { $0.title == title }!.id }
        library.setStarred(id("Android flaw"), true)
        library.setRead(id("Android patch"), true)
        let recent = await titles(library, "android after:7d")
        XCTAssertEqual(recent, ["Android patch"])
        let old = await titles(library, "android before:7d")
        XCTAssertEqual(old, ["Android flaw"])
        let starred = await titles(library, "android is:starred")
        XCTAssertEqual(starred, ["Android flaw"])
        let unread = await titles(library, "android is:unread")
        XCTAssertEqual(unread, ["Android flaw"])
        let read = await titles(library, "is:read")
        XCTAssertEqual(read, ["Android patch"])
        let inFeed = await titles(library, "android feed:Q")
        XCTAssertEqual(Set(inFeed), ["Android patch", "Android flaw"])
        let noFeed = await titles(library, "android feed:zzz")
        XCTAssertEqual(noFeed, [])
        let alone = await titles(library, "after:7d")
        XCTAssertEqual(Set(alone), ["Android patch", "Cooking pasta"])
        let typo = await titles(library, "andriod is:starred")
        XCTAssertEqual(typo, ["Android flaw"])
        XCTAssertEqual(library.correction, "android is:starred")
        XCTAssertTrue(library.isSearching)
    }

    func testEditDistance() {
        XCTAssertEqual(editDistance("andriod", "android", limit: 2), 1)
        XCTAssertNil(editDistance("cat", "elephant", limit: 2))
        XCTAssertEqual(editDistance("receive", "recieve", limit: 2), 1)
    }
}

@MainActor
final class ListLimitTests: XCTestCase {
    func testLongListsShowAPageAtATimeAndTheCacheFollowsChanges() async throws {
        let items = (0..<350).map {
            article("https://l.test/\($0)", "Story \($0)", hoursAgo: Double($0) / 100)
        }
        let library = Library(databaseURL: try tempDB()) { _ in
            FetchResult(title: "L", articles: items)
        }
        _ = await library.addFeed("https://l.test/feed")
        library.selectedFeed = 0
        XCTAssertEqual(library.visibleArticles.count, 350)
        XCTAssertEqual(library.daySections.flatMap(\.articles).count, Library.pageSize)
        XCTAssertEqual(library.hiddenCount, 350 - Library.pageSize)
        library.listLimit += Library.pageSize
        XCTAssertEqual(library.hiddenCount, 0)
        XCTAssertEqual(library.daySections.flatMap(\.articles).count, 350)
        library.setRead(library.articles[0].id, true)
        library.unreadOnly = true
        XCTAssertEqual(library.visibleArticles.count, 349)
    }
}
