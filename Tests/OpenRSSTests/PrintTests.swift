import XCTest
@testable import OpenRSS

final class PrintTests: XCTestCase {
    func testPrint() async throws {
        guard let list = ProcessInfo.processInfo.environment["PRINT_PAGES"] else { throw XCTSkip("") }
        for line in try String(contentsOfFile: list, encoding: .utf8).split(separator: "\n") {
            let parts = line.components(separatedBy: " ||| ")
            guard parts.count == 2, let url = URL(string: parts[1]) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 25)
            request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            let (data, _) = try await URLSession.shared.data(for: request)
            let html = ArticleExtractor.extract(from: data, title: parts[0]) ?? "<nil>"
            let text = html.replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            print("PRINT ===== \(parts[0])\nPRINT head: \(text.prefix(450))\nPRINT tail: \(text.suffix(250))")
        }
    }
}
