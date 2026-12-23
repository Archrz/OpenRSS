import XCTest

@testable import Watchpost

final class ExtractorImageTests: ExtractorTestCase {
    func testAudioPlayersSurviveExtraction() throws {
        let filler = String(
            repeating:
                "A real sentence about the episode, long enough to count. ",
            count: 6)
        let html = """
            <html><body><article><h1>Daily</h1><p>\(filler)</p><p>\(filler)</p>\
            <figure class="wp-block-audio"><audio controls src="https://x.test/ep.mp3"></audio></figure>\
            <p>\(filler)</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Daily"))
        XCTAssertTrue(
            result.contains(
                "<audio controls preload=\"none\" src=\"https://x.test/ep.mp3\"></audio>"
            ))
    }

    func testImageCreditBecomesACaption() {
        let cleaned = ArticleTidy.clean(
            "<p><img src=\"a.png\">ZA Media/Shutterstock</p><p>Wi-Fi 6/6E is fast. It costs more.</p>"
        )
        XCTAssertTrue(
            cleaned.contains(
                "<img src=\"a.png\"><figcaption>ZA Media/Shutterstock</figcaption>"
            ))
        XCTAssertFalse(cleaned.contains("<figcaption>Wi-Fi"))
    }

    func testImagePlaceholderStylesAndEmptyFiguresAreRemoved() {
        let styled =
            "<p class=\"vanilla-image-block\" style=\"padding-top:100.00%;\"><img src=\"a.png\" style='x:y'></p>"
        XCTAssertEqual(
            ArticleTidy.stripInlineStyles(styled),
            "<p class=\"vanilla-image-block\"><img src=\"a.png\"></p>")
        let cleaned = ArticleTidy.clean(
            "<figure><figcaption>(Image credit: Future)</figcaption></figure> Join the conversation\n<p>Body text</p><figure><img src=\"a.png\"><figcaption>Kept</figcaption></figure>"
        )
        XCTAssertFalse(cleaned.contains("Image credit"))
        XCTAssertFalse(cleaned.contains("Join the conversation"))
        XCTAssertTrue(cleaned.contains("Kept"))
    }

    func testRetinaDescriptorsPickTheLargestFittingImage() throws {
        let html = """
            <html><body><article><h1>The Chosen Story Title</h1><p>\(Self.storyText)</p>\
            <img srcset="a.jpg 1x, b.jpg 2x" src="c.jpg"></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("b.jpg"))
    }

    func testImageListBecomesACarouselAndItsThumbnailStripIsDropped() {
        let slides = ["a", "b", "c"].map {
            "<li><figure><img src=\"https://x.test/\($0).jpg?w=900\"></figure></li>"
        }.joined()
        let thumbs = ["a", "b", "c"].map {
            "<li><img src=\"https://x.test/\($0).jpg?w=90\"></li>"
        }.joined()
        let html = "<p>Intro text here.</p><ul>\(slides)</ul><ul>\(thumbs)</ul><p>After.</p>"
        let result = ArticleTidy.clean(html)
        XCTAssertEqual(result.components(separatedBy: "class=\"carousel\"").count, 2)
        XCTAssertEqual(result.components(separatedBy: "class=\"slide\"").count, 4)
        XCTAssertFalse(result.contains("<li"))
        XCTAssertFalse(result.contains("w=90\""))
        XCTAssertTrue(result.contains("After."))
    }

    func testImagePrefersLargestReasonableSrcset() throws {
        let html = """
            <html><body><article><h1>The Chosen Story Title</h1>\
            <p>\(Self.storyText)</p>\
            <img src="https://i.test/a?w=40" srcset="https://i.test/a?w=40 40w, https://i.test/a?w=800 800w, https://i.test/a?w=4000 4000w" alt="x">\
            <p>\(Self.storyText) more</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("a?w=800"))
        XCTAssertFalse(result.contains("w=40\""))
    }

    func testImageKeepsItsPlaceBetweenLooseText() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><div>Before the picture<img src=\"https://i.test/a.jpg\">After the picture</div>")
        let before = try XCTUnwrap(result.range(of: "Before the picture"))
        let image = try XCTUnwrap(result.range(of: "a.jpg"))
        let after = try XCTUnwrap(result.range(of: "After the picture"))
        XCTAssertTrue(before.lowerBound < image.lowerBound && image.lowerBound < after.lowerBound)
    }

    func testLeadImageOutsideTheArticleBodyIsKept() throws {
        let result = try extract(
            "<head><meta property=\"og:image\" content=\"https://i.test/lead-1200x600.jpg?x=1\"></head><div><img class=\"headline_image\" src=\"https://i.test/lead.jpg\" alt=\"Lead\"></div><div><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></div>")
        XCTAssertTrue(result.contains("lead.jpg"), result)
    }

    func testImageWithoutLeadLabelOutsideTheBodyIsIgnored() throws {
        let result = try extract(
            "<div><img class=\"avatar\" src=\"https://i.test/face.jpg\" alt=\"Face\"></div><div><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></div>")
        XCTAssertFalse(result.contains("face.jpg"), result)
    }

    func testImageAddressWithLeadingSpacesIsTrimmed() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><img src=\"  https://i.test/a.jpg\" alt=\"A\"><p>\(Self.storyText) more</p>")
        XCTAssertTrue(result.contains("src=\"https://i.test/a.jpg\""), result)
    }

    func testThumbnailStripRepeatedFullSizeBelowIsDropped() throws {
        let strip = (1...3).map { "<img src=\"https://img.example.com/thumb/h:400/path/photo-\($0)-original-file-name-abcdefghij.jpg\" alt=\"\">" }.joined()
        let full = (1...3).map { "<figure><img src=\"https://img.example.com/full/w:1200/path/photo-\($0)-original-file-name-abcdefghij.jpg\" alt=\"photo \($0)\"><figcaption>Caption \($0)</figcaption></figure>" }.joined()
        let result = try extract("<div>\(strip)</div><p>\(Self.storyText)</p>\(full)<p>\(Self.storyText) after</p>")
        XCTAssertEqual(result.components(separatedBy: "<img").count - 1, 3, result)
        XCTAssertTrue(result.contains("Caption 1"), result)
    }

    func testImageRunWithNewPicturesIsKept() throws {
        let strip = (1...3).map { "<img src=\"https://img.example.com/a/photo-\($0)-original-file-name-abcdefghij.jpg\" alt=\"a\($0)\">" }.joined()
        let other = "<img src=\"https://img.example.com/a/photo-1-original-file-name-abcdefghij.jpg\" alt=\"a1\">"
        let result = try extract("<div>\(strip)</div><p>\(Self.storyText)</p>\(other)<p>\(Self.storyText) after</p>")
        XCTAssertGreaterThanOrEqual(result.components(separatedBy: "<img").count - 1, 3, result)
    }
}
