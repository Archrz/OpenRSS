import XCTest

@testable import Watchpost

@MainActor
final class OPMLTests: XCTestCase {
    func testOPMLKeepsFolders() {
        let feeds = [
            Feed(
                id: 1, url: "https://a.test/feed", title: "A & B",
                folder: "News"),
            Feed(id: 2, url: "https://b.test/feed", title: "Loose"),
        ]
        let found = OPMLReader.scan(
            Data(OPMLReader.document(for: feeds).utf8)
        ).feeds
        XCTAssertEqual(found.map(\.folder).sorted(), ["", "News"])
        XCTAssertEqual(found.first { $0.folder == "News" }?.title, "A & B")
    }

    func testOPMLHardening() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let xml = """
            <opml><body>
            <outline text="A" xmlUrl="https://a.com/feed"/>
            <outline text="A again" xmlUrl="http://www.a.com/feed/"/>
            <outline text="Bad" xmlUrl="javascript:alert(1)"/>
            <outline text="File" xmlUrl="file:///etc/passwd"/>
            <outline text="B" xmlUrl="https://b.com/feed"/>
            </body></opml>
            """
        let result = await library.importOPMLDetailed(Data(xml.utf8))
        XCTAssertEqual(result.imported, 2)
        XCTAssertEqual(result.skipped, 3)
        let count = await library.importOPML(Data(xml.utf8))
        XCTAssertEqual(count, 0)
    }

    func testAttributeNamesAreCaseInsensitive() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let xml = #"<OPML><body><Outline Text="A" XMLURL="https://a.com/feed"/></body></OPML>"#
        let result = await library.importOPMLDetailed(Data(xml.utf8))
        XCTAssertEqual(result.imported, 1)
    }

    func testOPMLCapsAtTwoThousand() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let outlines = (0..<2100).map {
            "<outline text=\"f\($0)\" xmlUrl=\"https://h\($0).com/f\"/>"
        }.joined()
        let result = await library.importOPMLDetailed(
            Data("<opml><body>\(outlines)</body></opml>".utf8))
        XCTAssertEqual(result.imported, 2000)
        XCTAssertEqual(result.skipped, 100)
        XCTAssertEqual(library.feeds.count, 2000)
    }

    func testMalformedOPMLDoesNotCrash() async throws {
        let library = Library(
            databaseURL: try tempDir().appendingPathComponent("a.db")
        ) { _ in empty() }
        let result = await library.importOPMLDetailed(
            Data("<opml><body><outline xmlUrl=\"https://a.com/f\"".utf8))
        XCTAssertEqual(result.imported, 0)
        let garbage = await library.importOPMLDetailed(
            Data([0xFF, 0x00, 0x13]))
        XCTAssertEqual(garbage.imported, 0)
    }
}
