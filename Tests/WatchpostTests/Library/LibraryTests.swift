import XCTest

@testable import Watchpost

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
