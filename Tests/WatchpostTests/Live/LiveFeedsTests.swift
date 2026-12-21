import XCTest

@testable import Watchpost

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
        let entity = #"&(#\d+|#x[0-9a-fA-F]+|amp|lt|gt|quot|apos|nbsp);"#
        let soon = Date().addingTimeInterval(86400)
        let checks: [(String, (ParsedArticle) -> Bool)] = [
            ("emptyTitle", { $0.title.isEmpty }),
            ("emptyLink", { $0.link.isEmpty }),
            ("relativeLink", { !$0.link.isEmpty && !FeedURL.isWeb($0.link) }),
            ("noDate", { $0.pubDate == nil }),
            ("futureDate", { ($0.pubDate ?? .distantPast) > soon }),
            ("emptyContent", { $0.content.isEmpty }),
            ("entityInTitle", { $0.title.range(of: entity, options: .regularExpression) != nil }),
            ("tagInTitle", { $0.title.range(of: "<[a-zA-Z/][^>]*>", options: .regularExpression) != nil }),
            ("entityInSummary", { summarize($0.content).range(of: entity, options: .regularExpression) != nil }),
            ("paddedTitle", { $0.title != $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }),
            ("cdataLeak", { $0.content.contains("]]>") || $0.title.contains("]]>") }),
            ("script", { $0.content.contains("<script") }),
            ("authorEntity", { $0.author.contains("&amp;") || $0.author.contains("<") }),
        ]
        var found = checks.compactMap { name, test in
            let count = articles.filter(test).count
            return count > 0 ? "\(name)=\(count)" : nil
        }
        let duplicates = articles.count - Set(articles.map(\.link)).count
        if duplicates > 0 { found.append("dupLinks=\(duplicates)") }
        if result.title.isEmpty { found.append("noFeedTitle") }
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
