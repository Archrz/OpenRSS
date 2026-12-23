import AppKit
import XCTest

@testable import Watchpost

final class LivePagesTests: XCTestCase {
    func testLivePages() async throws {
        guard let listPath = ProcessInfo.processInfo.environment["LIVE_PAGES"]
        else {
            throw XCTSkip(
                "Set LIVE_PAGES to a file of 'feed ||| title ||| link' lines to run this."
            )
        }
        let pages = try String(contentsOfFile: listPath, encoding: .utf8)
            .split(separator: "\n")
            .compactMap {
                line -> (feed: String, title: String, link: String)? in
                let parts = line.components(separatedBy: " ||| ")
                return parts.count == 3 ? (parts[0], parts[1], parts[2]) : nil
            }

        var lines: [String] = []
        await withTaskGroup(of: String.self) { group in
            var iterator = pages.makeIterator()
            var running = 0
            while running < 10, let page = iterator.next() {
                group.addTask {
                    await Self.check(page.feed, page.title, page.link)
                }
                running += 1
            }
            for await line in group {
                lines.append(line)
                if let page = iterator.next() {
                    group.addTask {
                        await Self.check(page.feed, page.title, page.link)
                    }
                }
            }
        }
        let output =
            ProcessInfo.processInfo.environment["LIVE_REPORT"]
            ?? "/tmp/live-report.tsv"
        try lines.sorted().joined(separator: "\n").write(
            toFile: output, atomically: true, encoding: .utf8)
    }

    static func check(_ feed: String, _ title: String, _ link: String) async
        -> String
    {
        guard let url = URL(string: link) else {
            return [feed, "BADURL", link].joined(separator: "\t")
        }
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(
                for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let html = ArticleExtractor.extract(from: data, title: title)
            let text = (html ?? "").replacingOccurrences(
                of: "<[^>]*>", with: " ", options: .regularExpression)
            let lowered = text.lowercased()
            let words = title.lowercased().split {
                !$0.isLetter && !$0.isNumber
            }.map(String.init)
                .filter { $0.count > 3 }
            let matched = words.filter { lowered.contains($0) }.count
            let relevance =
                words.isEmpty ? 1 : Double(matched) / Double(words.count)
            let junk = [
                "cookie", "consent", "advertisement", "accept all",
                "sign in to your",
                "add to favorites",
            ].filter { lowered.contains($0) }
            let verdict =
                status != 200
                ? "HTTP\(status)"
                : html == nil
                    ? "NOEXTRACT"
                    : text.count < 600
                        ? "SHORT"
                        : relevance < 0.4
                            ? "WRONG?" : junk.isEmpty ? "OK" : "JUNK"
            return [
                feed, verdict, "\(status)", "\(text.count)",
                String(format: "%.2f", relevance),
                junk.joined(separator: ","), title, link,
            ].joined(separator: "\t")
        } catch {
            return [
                feed, "ERROR", "", "", "", error.localizedDescription, title,
                link,
            ].joined(
                separator: "\t")
        }
    }

    @MainActor
    func testBrowserFallback() async throws {
        guard let list = ProcessInfo.processInfo.environment["BLOCKED_PAGES"]
        else {
            throw XCTSkip("Set BLOCKED_PAGES to a file of urls.")
        }
        _ = NSApplication.shared
        var report: [String] = []
        for link in try String(contentsOfFile: list, encoding: .utf8).split(
            separator: "\n")
        {
            let started = Date()
            let html = await ArticleExtractor.fetch(String(link))
            let text = (html ?? "").replacingOccurrences(
                of: "<[^>]*>", with: " ", options: .regularExpression)
            report.append(
                "\(link)\ttext=\(text.count)\t\(String(format: "%.1fs", Date().timeIntervalSince(started)))\t\(text.prefix(120))"
            )
        }
        try report.joined(separator: "\n").write(
            toFile: ProcessInfo.processInfo.environment["LIVE_REPORT"]
                ?? "/tmp/blocked.tsv",
            atomically: true, encoding: .utf8)
    }
}
