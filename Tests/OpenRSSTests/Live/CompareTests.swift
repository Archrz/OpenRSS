import XCTest

@testable import OpenRSS

final class CompareTests: XCTestCase {
    struct Entry: Decodable {
        let i: Int
        let feed: String
        let title: String
        let link: String
        let status: Int
        let ref: String
    }

    private static func shingles(_ text: String) -> Set<String> {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
        guard words.count >= 4 else { return Set(words) }
        return Set((0...(words.count - 4)).map { words[$0..<($0 + 4)].joined(separator: " ") })
    }

    func testCompareWithReadability() throws {
        guard let dir = ProcessInfo.processInfo.environment["COMPARE_DIR"],
            let output = ProcessInfo.processInfo.environment["COMPARE_REPORT"]
        else { throw XCTSkip("set COMPARE_DIR and COMPARE_REPORT") }
        let entries = try JSONDecoder().decode(
            [Entry].self,
            from: Data(contentsOf: URL(fileURLWithPath: dir + "/ref.json")))
        var lines: [String] = []
        for entry in entries where entry.status == 200 {
            guard
                let data = try? Data(
                    contentsOf: URL(fileURLWithPath: "\(dir)/html/\(entry.i).html"))
            else { continue }
            let html = ArticleExtractor.extract(from: data, title: entry.title)
            let ours = (html ?? "").replacingOccurrences(
                of: "<[^>]*>", with: " ", options: .regularExpression
            ).entitiesDecoded
            if ProcessInfo.processInfo.environment["COMPARE_DUMP"]?
                .split(separator: ",").contains(Substring("\(entry.i)")) == true
            {
                try? ours.write(
                    toFile: "\(dir)/dump-\(entry.i)-ours.txt", atomically: true,
                    encoding: .utf8)
                try? entry.ref.write(
                    toFile: "\(dir)/dump-\(entry.i)-ref.txt", atomically: true,
                    encoding: .utf8)
            }
            let a = Self.shingles(ours)
            let b = Self.shingles(entry.ref)
            let both = Double(a.intersection(b).count)
            let recall = b.isEmpty ? 1 : both / Double(b.count)
            let precision = a.isEmpty ? 1 : both / Double(a.count)
            lines.append(
                [
                    "\(entry.i)", String(format: "%.2f", recall),
                    String(format: "%.2f", precision), "\(ours.count)",
                    "\(entry.ref.count)", entry.link,
                ].joined(separator: "\t"))
        }
        try lines.joined(separator: "\n").write(
            toFile: output, atomically: true, encoding: .utf8)
    }
}
