import XCTest

@testable import OpenRSS

final class GalleryTests: XCTestCase {
    func testAdjacentImagesGroupIntoAGallery() {
        let html =
            "<h3>T</h3><img src=\"a.png\">\n<img src=\"b.png\"><p>x</p><img src=\"c.png\">"
        let result = ArticleTidy.forReader(html)
        XCTAssertTrue(
            result.contains(
                "<div class=\"gallery\"><img src=\"a.png\">\n<img src=\"b.png\"></div>"
            ))
        XCTAssertEqual(result.components(separatedBy: "gallery").count, 2)
    }

}
