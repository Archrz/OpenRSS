import XCTest

@testable import Watchpost

final class ManifestTests: XCTestCase {
    func testBuildManifest() async throws {
        guard let list = ProcessInfo.processInfo.environment["MANIFEST_FEEDS"],
            let output = ProcessInfo.processInfo.environment["MANIFEST_OUT"]
        else { throw XCTSkip("set MANIFEST_FEEDS and MANIFEST_OUT") }
        let per = Int(ProcessInfo.processInfo.environment["MANIFEST_PER"] ?? "") ?? 6
        let spread = ProcessInfo.processInfo.environment["MANIFEST_SPREAD"] != nil
        let urls = try String(contentsOfFile: list, encoding: .utf8)
            .split(separator: "\n").map(String.init)
        var rows: [[String: String]] = []
        var report: [String] = []
        await withTaskGroup(of: (String, FetchResult?, String).self) { group in
            var next = urls.makeIterator()
            var running = 0
            func add(_ url: String, _ group: inout TaskGroup<(String, FetchResult?, String)>) {
                group.addTask {
                    do {
                        return (url, try await FeedClient.fetch(Feed(id: 0, url: url, title: url)), "")
                    } catch { return (url, nil, FeedError.message(for: error)) }
                }
            }
            while running < 8, let url = next.next() { add(url, &group); running += 1 }
            for await (url, result, error) in group {
                if let result {
                    report.append("OK\t\(url)\t\(result.articles.count)")
                    let all = result.articles
                    let last = max(all.count - 1, 0)
                    let picked =
                        all.isEmpty ? [] : spread
                        ? Set((0..<per).map { per > 1 ? $0 * last / (per - 1) : 0 }).sorted().map { all[$0] }
                        : Array(all.prefix(per))
                    for article in picked where FeedURL.isWeb(article.link) {
                        rows.append(["feed": url, "title": article.title, "link": article.link])
                    }
                } else { report.append("FAIL\t\(url)\t\(error)") }
                if let url = next.next() { add(url, &group) }
            }
        }
        try JSONSerialization.data(withJSONObject: rows).write(to: URL(fileURLWithPath: output))
        try report.sorted().joined(separator: "\n").write(
            toFile: output + ".report", atomically: true, encoding: .utf8)
    }
}
