import XCTest

@testable import Watchpost

final class SidebarStyleTests: XCTestCase {
    func testClipboardURL() {
        XCTAssertEqual(
            Style.clipboardURL(" https://example.com/feed \n"),
            "https://example.com/feed")
        XCTAssertEqual(Style.clipboardURL("HTTP://a.org"), "HTTP://a.org")
        XCTAssertNil(Style.clipboardURL("hello world"))
        XCTAssertNil(Style.clipboardURL("https://a.org https://b.org"))
        XCTAssertNil(Style.clipboardURL("ftp://a.org"))
        XCTAssertNil(Style.clipboardURL("example.com"))
        XCTAssertNil(Style.clipboardURL(nil))
    }
}
