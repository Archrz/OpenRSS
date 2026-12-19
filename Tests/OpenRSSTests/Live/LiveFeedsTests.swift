import XCTest

@testable import OpenRSS

final class LiveFeedsTests: XCTestCase {
    func testLiveFeeds() async throws {
        guard let path = ProcessInfo.processInfo.environment["LIVE_FEEDS"],
            let output = ProcessInfo.processInfo.environment["LIVE_FEEDS_REPORT"]
        else { throw XCTSkip("set LIVE_FEEDS and LIVE_FEEDS_REPORT") }
        let urls = try String(contentsOfFile: path, encoding: .utf8)
            .split(separator: "\n").map(String.init)
        var lines: [String] = []
        await withTaskGroup(of: String.self) { group in
            var next = urls.makeIterator()
            var running = 0
            while running < 8, let url = next.next() {
                group.addTask { await Self.check(url) }
                running += 1
            }
            for await line in group {
                lines.append(line)
                if let url = next.next() {
                    group.addTask { await Self.check(url) }
                }
            }
        }
        try lines.sorted().joined(separator: "\n").write(
            toFile: output, atomically: true, encoding: .utf8)
    }

    static func problems(in result: FetchResult) -> [String] {
        let articles = result.articles
        if articles.isEmpty { return ["NOARTICLES"] }
        var found: [String] = []
        func flag(_ name: String, _ count: Int) {
            if count > 0 { found.append("\(name)=\(count)") }
        }
        flag("emptyTitle", articles.filter { $0.title.isEmpty }.count)
        flag("emptyLink", articles.filter { $0.link.isEmpty }.count)
        flag(
            "relativeLink",
            articles.filter { !$0.link.isEmpty && !FeedURL.isWeb($0.link) }
                .count)
        flag("noDate", articles.filter { $0.pubDate == nil }.count)
        flag(
            "futureDate",
            articles.filter {
                ($0.pubDate ?? .distantPast) > Date().addingTimeInterval(86400)
            }.count)
        flag("emptyContent", articles.filter { $0.content.isEmpty }.count)
        flag(
            "entityInTitle",
            articles.filter {
                $0.title.range(
                    of: #"&(#\d+|#x[0-9a-fA-F]+|amp|lt|gt|quot|apos|nbsp);"#,
                    options: .regularExpression) != nil
            }.count)
        flag(
            "tagInTitle",
            articles.filter {
                $0.title.range(of: "<[a-zA-Z/][^>]*>", options: .regularExpression)
                    != nil
            }.count)
        flag(
            "entityInSummary",
            articles.filter {
                summarize($0.content).range(
                    of: #"&(#\d+|#x[0-9a-fA-F]+|[a-zA-Z]+);"#,
                    options: .regularExpression) != nil
            }.count)
        flag(
            "paddedTitle",
            articles.filter {
                $0.title != $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    || $0.title.contains("\n")
            }.count)
        flag(
            "cdataLeak",
            articles.filter {
                $0.content.contains("]]>") || $0.title.contains("]]>")
            }.count)
        flag("script", articles.filter { $0.content.contains("<script") }.count)
        flag(
            "dupLinks", articles.count - Set(articles.map(\.link)).count)
        flag(
            "authorEntity",
            articles.filter { $0.author.contains("&amp;") || $0.author.contains("<") }
                .count)
        if result.title.isEmpty { found.append("noFeedTitle") }
        if result.title.contains("&amp;") || result.title.contains("<") {
            found.append("feedTitleEntity")
        }
        return found
    }

    static func check(_ url: String) async -> String {
        let feed = Feed(id: 0, url: url, title: url)
        do {
            let result = try await FeedClient.fetch(feed)
            let issues = problems(in: result)
            return [
                url, issues.isEmpty ? "OK" : "ISSUES", "\(result.articles.count)",
                result.title, issues.joined(separator: " "),
            ].joined(separator: "\t")
        } catch {
            return [
                url, "FETCHFAIL", "", "", FeedError.message(for: error),
            ].joined(separator: "\t")
        }
    }
}
