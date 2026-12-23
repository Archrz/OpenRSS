import XCTest

@testable import Watchpost

@MainActor
final class SearchBenchTests: XCTestCase {
    private struct Score {
        var found = 0
        var reciprocal = 0.0
        var millis = 0.0
        var count = 0
    }

    func testKnownItemSearch() async throws {
        guard let path = ProcessInfo.processInfo.environment["SEARCH_DB"] else {
            throw XCTSkip("set SEARCH_DB to a copy of watchpost.db")
        }
        let copy = try tempDir().appendingPathComponent("bench.db")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: copy)
        let library = Library(databaseURL: copy) { _ in
            FetchResult(title: "", articles: [])
        }
        library.selectedFeed = 0
        library.loadArticles()
        let all = library.articles
        let candidates = all.filter {
            $0.title.split(separator: " ").filter { $0.count >= 4 }.count >= 4
        }
        let step = max(candidates.count / 300, 1)
        let sample = stride(from: 0, to: candidates.count, by: step).map { candidates[$0] }

        func words(_ title: String) -> [String] {
            title.split(separator: " ")
                .map { $0.trimmingCharacters(in: .punctuationCharacters) }
                .filter { $0.count >= 5 }
                .sorted { $0.count > $1.count }
        }
        let kinds: [(String, (Article) -> String?)] = [
            ("3 title words", { a in
                let w = words(a.title); return w.count >= 3 ? w.prefix(3).joined(separator: " ") : nil
            }),
            ("3 words, endings cut", { a in
                let w = words(a.title); return w.count >= 3
                    ? w.prefix(3).map { String($0.dropLast(2)) }.joined(separator: " ") : nil
            }),
            ("2 words with +", { a in
                let w = words(a.title); return w.count >= 2 ? w.prefix(2).joined(separator: "+") : nil
            }),
            ("quoted phrase", { a in
                let w = a.title.split(separator: " ").map(String.init)
                return w.count >= 4 ? "\"" + w[1...3].joined(separator: " ") + "\"" : nil
            }),
        ]
        var lines = ["kind\tqueries\ttop1\ttop10\tfound\tMRR\tms"]
        for (name, make) in kinds {
            var score = Score()
            var top1 = 0, top10 = 0
            for article in sample {
                guard let query = make(article) else { continue }
                library.query = query
                let start = Date()
                await library.search()
                score.millis += Date().timeIntervalSince(start) * 1000
                score.count += 1
                if let rank = library.results.firstIndex(where: { $0.article.id == article.id }) {
                    score.found += 1
                    score.reciprocal += 1.0 / Double(rank + 1)
                    if rank == 0 { top1 += 1 }
                    if rank < 10 { top10 += 1 }
                }
            }
            let n = Double(max(score.count, 1))
            lines.append(
                "\(name)\t\(score.count)\t\(Int(Double(top1) / n * 100))%\t\(Int(Double(top10) / n * 100))%\t\(Int(Double(score.found) / n * 100))%\t\(String(format: "%.3f", score.reciprocal / n))\t\(String(format: "%.1f", score.millis / n))"
            )
        }
        let report = lines.joined(separator: "\n")
        print("BENCH articles=\(all.count)\n" + report)
        if let out = ProcessInfo.processInfo.environment["SEARCH_REPORT"] {
            try report.write(toFile: out, atomically: true, encoding: .utf8)
        }
    }
}
