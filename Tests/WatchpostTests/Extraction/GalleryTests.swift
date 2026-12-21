import XCTest

@testable import Watchpost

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

    func testSingleImageFiguresGroupIntoAGallery() {
        let html =
            "<p>Old vs. new</p><figure><img src=\"a.png\"></figure><figure><img src=\"b.png\"></figure><p>x</p><figure><img src=\"c.png\"></figure>"
        let result = ArticleTidy.forReader(html)
        XCTAssertTrue(
            result.contains(
                "<div class=\"gallery\"><figure><img src=\"a.png\"></figure><figure><img src=\"b.png\"></figure></div>"
            ))
        XCTAssertEqual(result.components(separatedBy: "gallery").count, 2)
    }
}
