import XCTest

@testable import Watchpost

final class CoverageTests: XCTestCase {
    struct Page: Decodable {
        let feed: String
        let title: String
        let link: String
        let text: String
    }

    private static let agent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    private static let junkMarkers = try! Regex(
        #"most popular|related (articles|stories|posts)|sign up for|subscribe to|advertisement|follow us|share this|you may also like|all rights reserved|cookie"#
    ).ignoresCase()

    func testCoverage() async throws {
        guard let path = ProcessInfo.processInfo.environment["COVERAGE_PAGES"],
            let output = ProcessInfo.processInfo.environment["COVERAGE_REPORT"]
        else { throw XCTSkip("set COVERAGE_PAGES and COVERAGE_REPORT") }
        let pages = try JSONDecoder().decode(
            [Page].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        var lines: [String] = []
        await withTaskGroup(of: String.self) { group in
            var iterator = pages.makeIterator()
            var running = 0
            while running < 8, let page = iterator.next() {
                group.addTask { await Self.check(page) }
                running += 1
            }
            for await line in group {
                lines.append(line)
                if let page = iterator.next() {
                    group.addTask { await Self.check(page) }
                }
            }
        }
        try lines.sorted().joined(separator: "\n").write(
            toFile: output, atomically: true, encoding: .utf8)
    }

    private static func letters(_ text: String) -> String {
        String(
            text.replacingOccurrences(
                of: #"&#?\w+;"#, with: "", options: .regularExpression
            ).lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func plain(_ html: String) -> String {
        html.replacingOccurrences(
            of: #"(?is)<script\b.*?</script>|<style\b.*?</style>|<[^>]*>"#,
            with: " ", options: .regularExpression
        )
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .replacingOccurrences(of: "&amp;", with: "&")
        .replacingOccurrences(of: "&#8217;", with: "’")
        .replacingOccurrences(of: "&quot;", with: "\"")
    }

    private static func sentences(_ text: String, minimum: Int) -> [String] {
        text.split(whereSeparator: { ".!?\n".contains($0) })
            .map { letters(String($0)) }.filter { $0.count >= minimum }
    }

    private static func rawParagraphs(_ html: String) -> [String] {
        html.matches(of: #/(?is)<p\b[^>]*>(.*?)</p>/#).map {
            plain(String($0.output.1)).trimmingCharacters(
                in: .whitespacesAndNewlines)
        }.filter { $0.count >= 120 }
    }

    static func check(_ page: Page) async -> String {
        guard let url = URL(string: page.link) else {
            return [page.feed, "BADURL", page.title, page.link].joined(
                separator: "\t")
        }
        var request = URLRequest(url: url, timeoutInterval: 25)
        request.setValue(agent, forHTTPHeaderField: "User-Agent")
        var raw: String?
        if let (data, response) = try? await URLSession.shared.data(
            for: request), (response as? HTTPURLResponse)?.statusCode == 200
        {
            raw = String(data: data, encoding: .utf8)
        }
        guard
            let html = await ArticleExtractor.fetch(
                page.link, title: page.title)
        else {
            return [
                page.feed, "NOEXTRACT", page.title, page.link,
                raw == nil ? "blocked" : "ok",
            ].joined(separator: "\t")
        }
        let text = plain(html)
        let flat = letters(text)

        let feedSentences = sentences(plain(page.text), minimum: 40)
        let feedHit = feedSentences.filter { flat.contains($0) }.count
        let feedRecall =
            feedSentences.count >= 2
            ? Double(feedHit) / Double(feedSentences.count) : -1

        var missing: [String] = []
        var pageRecall = -1.0
        if let raw {
            let paragraphs = rawParagraphs(raw)
            let hits = paragraphs.filter {
                flat.contains(String(letters($0).prefix(50)))
            }
            missing = paragraphs.filter {
                !flat.contains(String(letters($0).prefix(50)))
            }.map { String($0.prefix(70)) }
            pageRecall =
                paragraphs.count >= 3
                ? Double(hits.count) / Double(paragraphs.count) : -1
        }

        let junk = text.matches(of: junkMarkers).count
        let images = html.matches(of: #/<img\b/#).count
        let emptyBits = html.matches(
            of: #/<(ul|ol|li|p|h[1-6]|a)\b[^>]*>\s*<\/\1>/#
        ).count
        let words = text.split { $0.isWhitespace }.count
        let titleWords = page.title.split { !$0.isLetter && !$0.isNumber }
            .map { $0.lowercased() }.filter { $0.count > 3 }
        let titleHit =
            titleWords.isEmpty
            ? 1.0
            : Double(titleWords.filter { text.lowercased().contains($0) }.count)
                / Double(titleWords.count)

        var flags: [String] = []
        if words < 80 { flags.append("SHORT") }
        if feedRecall >= 0 && feedRecall < 0.6 { flags.append("FEEDMISS") }
        if pageRecall >= 0 && pageRecall < 0.6 { flags.append("PAGEMISS") }
        if junk > 0 { flags.append("JUNK\(junk)") }
        if emptyBits > 0 { flags.append("EMPTY\(emptyBits)") }
        if titleHit < 0.3 { flags.append("TITLE") }
        return [
            page.feed, flags.isEmpty ? "OK" : flags.joined(separator: ","),
            page.title, page.link, "\(words)w", "\(images)img",
            String(format: "feed=%.2f page=%.2f", feedRecall, pageRecall),
            missing.prefix(3).joined(separator: " // ").replacingOccurrences(
                of: #"\s+"#, with: " ", options: .regularExpression),
        ].joined(separator: "\t")
    }
}
