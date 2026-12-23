import XCTest

@testable import Watchpost

class ExtractorTestCase: XCTestCase {
    static let storyText = String(
        repeating: "A real sentence about the story goes here. ", count: 8)

    func extract(_ body: String) throws -> String {
        let html = "<html><body><article><h1>The Chosen Story Title</h1>\(body)</article></body></html>"
        return try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "The Chosen Story Title"))
    }
}
