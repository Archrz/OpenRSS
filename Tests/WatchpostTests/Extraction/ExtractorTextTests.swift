import XCTest

@testable import Watchpost

final class ExtractorTextTests: ExtractorTestCase {
    func testInlineLinkSpansAndNosnippetBiosAreHandled() throws {
        let filler = String(
            repeating:
                "A real sentence about the story, long enough to count. ",
            count: 6)
        let html = """
            <html><body><article><h1>Story</h1>\
            <div class="with-excerpt" data-nosnippet>Marvin is a Features Author for Android Police.</div>\
            <p>Whether you stick to the <span class="display-card-hyperlink-article"><a href="/x">same brand or jump ship</a></span>, go. \(filler)</p>\
            <p>\(filler)</p><p>\(filler)</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Story"))
        XCTAssertTrue(result.contains("same brand or jump ship"))
        XCTAssertFalse(result.contains("Features Author"))
    }

    func testCodeBlocksKeepTheirIndentationAndLineBreaks() throws {
        let code = "def f(x):\n    if x:\n        return 1\n    return 0"
        let html = """
            <html><body><article><p>\(Self.storyText)</p><pre><code class="language-python">\(code)</code></pre>\
            <p>\(Self.storyText) more</p></article></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(ArticleTidy.forReader(result).contains(code))
    }

    func testLegacyEncodedPagesAreDecodedByTheirDeclaredCharset() throws {
        let cases: [(String, String.Encoding, String)] = [
            ("Shift_JIS", .shiftJIS, "吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。"),
            ("windows-1251", .windowsCP1251, "Съешь ещё этих мягких французских булок, да выпей же чаю."),
            ("EUC-KR", String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.EUC_KR.rawValue))), "다람쥐 헌 쳇바퀴에 타고파 그리고 또 하루가 간다."),
        ]
        for (charset, encoding, sentence) in cases {
            let body = String(repeating: sentence + " ", count: 12)
            let html = "<?xml version=\"1.0\" encoding=\"\(charset)\"?><!DOCTYPE html><html><head><meta charset=\"\(charset)\"></head><body><article><p>\(body)</p><p>\(body)</p></article></body></html>"
            let data = try XCTUnwrap(html.data(using: encoding), charset)
            let result = try XCTUnwrap(ArticleExtractor.extract(from: data), charset)
            XCTAssertTrue(result.contains(sentence), charset)
        }
    }

    func testTranslationBlocksSurviveGreaterThanInsideAttributes() {
        let html = "<p class=\"a>b\">attr gt</p>"
        XCTAssertEqual(ArticleTranslate.blocks(in: html), ["attr gt"])
        XCTAssertEqual(
            ArticleTranslate.apply(ArticleTranslate.blocks(in: html), to: html), html)
    }

    func testTranslateBlocksRoundTrip() {
        let html = "<h2>Hola</h2><p>Un <a href=\"x\">texto</a> largo.</p><pre>code</pre><ul><li>Uno</li></ul>"
        XCTAssertEqual(
            ArticleTranslate.blocks(in: html), ["Hola", "Un texto largo.", "Uno"])
        XCTAssertEqual(
            ArticleTranslate.apply(["Hello", "A long text.", "One & only"], to: html),
            "<h2>Hello</h2><p>A long text.</p><pre>code</pre><ul><li>One &amp; only</li></ul>")
        XCTAssertTrue(ArticleTranslate.isLikelyEnglish("The quick brown fox jumps over the lazy dog"))
        XCTAssertFalse(ArticleTranslate.isLikelyEnglish("أداة تحويل النص لصوت من الأدوات اللي بتقنعك بسرعة"))
    }

    func testCodeBlockHasNoTrailingBlankLine() throws {
        let html = """
            <html><body><article><h1>The Chosen Story Title</h1><p>\(Self.storyText)</p>\
            <pre><code>sudo snap refresh lxd --channel=6/candidate
            </code>
            </pre><p>\(Self.storyText) more</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("6/candidate</code></pre>"), result)
    }

    func testLooseTextInsideDivsBecomesParagraphs() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><div>First loose block of text.</div><div>Second loose block.</div>")
        XCTAssertTrue(result.contains("<p>First loose block of text.</p>"), result)
        XCTAssertTrue(result.contains("<p>Second loose block.</p>"), result)
    }

    func testEmptyBreakSpansSplitParagraphs() throws {
        let result = try extract(
            "<div>\(Self.storyText)<span class=\"br\"></span>Next paragraph starts here.</div>")
        XCTAssertTrue(result.contains("<p>Next paragraph starts here.</p>"), result)
    }

    func testCodeLinesInDivsStayInsideTheCodeBlock() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><pre><code><div class=\"line\"><span># comment</span></div><div class=\"line\">run --now</div></code></pre><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("# comment\nrun --now"), result)
        XCTAssertFalse(result.contains("<p># comment"), result)
    }

    func testMultiLineCodeInsideAParagraphBecomesACodeBlock() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p><code><br>ls -l one<br>ls -l two<br></code></p><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("<pre><code>ls -l one\nls -l two</code></pre>"), result)
    }

    func testSingleBreakAfterAFullSentenceStartsANewParagraph() throws {
        let first = String(repeating: "This sentence is long enough to count. ", count: 5)
        let result = try extract("<p>\(Self.storyText)</p><div><i>\(first)\"</i><br>Second part of the story text. \(Self.storyText)</div>")
        XCTAssertTrue(result.contains("</p><p>Second part"), result)
    }

    func testSingleBreaksBetweenShortLinesStayLineBreaks() throws {
        let result = try extract("<p>\(Self.storyText)</p><p>Line one<br>Line two<br>Line three<br>\(Self.storyText)</p>")
        XCTAssertTrue(result.contains("Line one<br>Line two<br>Line three"), result)
    }

    func testCodeTableWithLineNumbersBecomesOneCodeBlock() throws {
        let table = "<pre class=\"highlight\"><code><table class=\"rouge-table\"><tbody><tr><td class=\"gutter\"><pre class=\"lineno\">1\n2\n3\n</pre></td><td class=\"code\"><pre>first line\nsecond line\nthird line\n</pre></td></tr></tbody></table></code></pre>"
        let result = try extract("<p>\(Self.storyText)</p>\(table)<p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("<pre><code>first line\nsecond line\nthird line"), result)
        XCTAssertFalse(result.contains("<table"), result)
        XCTAssertFalse(result.contains("1\n2\n3"), result)
    }

    func testOrdinaryTableIsNotTouched() throws {
        let result = try extract("<p>\(Self.storyText)</p><table><tr><td>12</td><td>twelve things</td></tr></table><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("<table"), result)
    }

    func testSingleBreakAfterAnUnmatchedClosingTagStillStartsANewParagraph() throws {
        let first = String(repeating: "This sentence is long enough to count. ", count: 5)
        let result = try extract("<p>\(Self.storyText)</p><div>\(first)\"</i><br>Second part of the story text. \(Self.storyText)</div>")
        XCTAssertTrue(result.contains("</p><p>Second part"), result)
    }

    func testSingleBreakInsideAnOpenTagDoesNotSplit() throws {
        let first = String(repeating: "This sentence is long enough to count. ", count: 5)
        let result = try extract("<p>\(Self.storyText)</p><div><i>\(first)<br>Second part of the story text. \(Self.storyText)</i></div>")
        XCTAssertFalse(result.contains("</p><p>Second part"), result)
    }

    func testBulletMarkerSpanBesideAParagraphInAListItemIsDropped() throws {
        let result = try extract("<p>\(Self.storyText)</p><ul><li><span>+</span><p>Highly durable build</p></li><li><span>+</span><p>Extra storage</p></li></ul><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("<li><p>Highly durable build"), result)
        XCTAssertFalse(result.contains("<p>+</p>"), result)
    }

    func testShortRealTextInAListItemIsKept() throws {
        let result = try extract("<p>\(Self.storyText)</p><ul><li><span>A1</span><p>Kept text here</p></li></ul><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("A1"), result)
    }
}
