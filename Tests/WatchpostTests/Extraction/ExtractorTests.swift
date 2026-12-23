import WebKit
import XCTest

@testable import Watchpost

final class ExtractorTests: ExtractorTestCase {
    @MainActor
    func testAdRulesCompileAndHideAdContainers() async throws {
        let list = try await WKContentRuleListStore.default()
            .compileContentRuleList(
                forIdentifier: "test-reader",
                encodedContentRuleList: PageCleaner.ruleJSON
            )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(try XCTUnwrap(list))
        let web = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600),
            configuration: configuration)
        let window = NSWindow(
            contentRect: web.frame, styleMask: [], backing: .buffered,
            defer: false)
        window.contentView = web
        web.loadHTMLString(
            #"<div class="advertisement" id="a">Buy</div><p id="b">Story</p>"#,
            baseURL: nil)
        let script =
            "getComputedStyle(document.getElementById('a')).display + '/' + getComputedStyle(document.getElementById('b')).display"
        var display: String?
        for _ in 0..<50 {
            display = try? await web.evaluateJavaScript(script) as? String
            if display == "none/block" { break }
            try await Task.sleep(for: .milliseconds(200))
        }
        withExtendedLifetime((web, window)) {}
        XCTAssertEqual(display, "none/block")
    }

    func testExtractorKeepsArticleAndDropsPageJunk() throws {
        let paragraph = String(
            repeating:
                "A real sentence about the story that goes on for a while. ",
            count: 8)
        let html = """
            <html><head><script>window.cookieBanner()</script></head><body>
            <nav><a href="/">Home</a> Subscribe to our nav menu</nav>
            <div id="cmp-overlay" class="cookie-consent">Consent to Cookies and Data Processing <button>Accept all</button></div>
            <div class="page"><div class="entry">
              <h1>The Real Title</h1>
              <p>\(paragraph)</p>
              <div class="author-box"><p>By Dipan Saha, a writer at the site. Sign in to your MakeUseOf account</p></div>
              <p>Keep up with SlashGear: follow us everywhere.</p>
              <p>Published Dec 18, 2026, 3:00 PM EST</p>
              <div class="with-excerpt"><p>Parth is a technology writer at the site, where he has published over 800 articles.</p></div>
              <div class="UnifiedProductCard-abc"><h3>Pixel 11 Pro XL</h3><a class="BaseButton product-offer__buy-button"><span><p>Shop at</p><p>Verizon</p></span></a></div>
              <div class="ecom-root" data-widget-type="deal"><div class="hawk-deal-widget-main"><div class="hawk-deal-widget-image-container"><a href="/x"><img src="https://img.test/norton.png" alt="Norton"></a></div></div></div>
              <div class="widget"><ul><li><a href="/job1">Senior engineer wanted at Acme</a></li><li><a href="/job2">Another job listing here</a></li></ul></div>
              <div class="ad-slot">Advertisement: buy things</div>
              <p>\(paragraph)</p>
              <img data-src="https://img.test/photo.jpg" alt="Photo">
              <img src="https://track.test/p.gif" width="1" height="1">
              <p>\(paragraph) <a href="javascript:alert(1)">bad</a> <a href="https://ok.test/x">good</a></p>
              <p>You must be a subscriber to continue reading this article.</p>
              <p>\(paragraph) TEXT-AFTER-PAYWALL</p>
            </div></div>
            <aside><p>\(paragraph)</p></aside>
            </body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Real Title"))
        XCTAssertTrue(result.contains("A real sentence about the story"))
        XCTAssertFalse(result.contains("The Real Title"))
        XCTAssertFalse(result.contains("Sign in to your"))
        XCTAssertFalse(result.contains("Keep up with"))
        XCTAssertFalse(result.contains("Senior engineer"))
        XCTAssertFalse(result.contains("Shop at"))
        XCTAssertFalse(result.contains("norton.png"))
        XCTAssertFalse(result.contains("Pixel 11 Pro XL"))
        XCTAssertFalse(result.contains("Published Dec"))
        XCTAssertFalse(result.contains("technology writer"))
        XCTAssertFalse(result.contains("TEXT-AFTER-PAYWALL"))
        XCTAssertFalse(result.contains("subscriber to continue"))
        XCTAssertTrue(result.contains(#"src="https://img.test/photo.jpg""#))
        XCTAssertTrue(result.contains(#"href="https://ok.test/x""#))
        XCTAssertFalse(result.contains("javascript:"))
        XCTAssertFalse(result.contains("track.test"))
        XCTAssertFalse(result.contains("Consent"))
        XCTAssertFalse(result.contains("Advertisement"))
        XCTAssertFalse(result.contains("Subscribe"), result)
        XCTAssertFalse(result.contains("<script"))
    }

    func testExtractorGivesUpOnThinPages() {
        XCTAssertNil(
            ArticleExtractor.extract(
                from: Data("<html><body><p>Too short.</p></body></html>".utf8))
        )
    }

    func testExtractorIgnoresPostsLoadedBelowTheArticle() throws {
        let filler = String(
            repeating: "A real sentence about the story goes here. ", count: 8)
        let more = String(
            repeating: "Different words from the next post live here instead. ",
            count: 30)
        let html = """
            <html><body><div id="page"><div class="post"><h1>The Chosen Story Title</h1>\
            <div class="body"><p>\(filler)</p><p>\(filler)</p></div></div>\
            <div class="more"><div class="post"><h1>Another Post Headline That Follows</h1>\
            <p>\(more)</p><p>\(more)</p></div></div></div></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("real sentence"))
        XCTAssertFalse(result.contains("Different words"))
    }

    func testRepeatedTitleHeadingIsNotTreatedAsAnotherPost() throws {
        let filler = String(
            repeating: "A real sentence about the story goes here. ", count: 8)
        let html = """
            <html><body><div class="top"><h1>The Chosen Story Title</h1></div>\
            <div class="post"><h1>The Chosen Story Title</h1>\
            <div class="body"><p>\(filler)</p><p>\(filler)</p></div></div></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("real sentence"))
    }

    func testShortArticleInAnAdLabelledBodyIsKept() throws {
        let body = String(repeating: "A short news story with real facts. ", count: 14)
        let html = """
            <html><body><main><article><header><h1>Short News Title</h1></header>\
            <div class="post__content-body advert__autofill_content"><p>\(body)</p></div>\
            </article></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Short News Title"))
        XCTAssertTrue(result.contains("short news story"))
    }

    func testAdLabelledBlockBesideALongArticleIsStillDropped() throws {
        let html = """
            <html><body><main><article><h1>Long News Title</h1><p>\(Self.storyText)</p>\
            <p>\(Self.storyText) more</p>\
            <div class="advert-box"><p>\(String(repeating: "Buy this amazing product today. ", count: 14))</p></div>\
            </article></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Long News Title"))
        XCTAssertTrue(result.contains("real sentence"))
        XCTAssertFalse(result.contains("amazing product"))
    }

    func testStreamedReactSegmentIsNotTreatedAsHidden() throws {
        let html = """
            <html><body><div class="shell"><nav><a href="/">Home</a></nav><template id="B:0"></template></div>\
            <div hidden id="S:0"><article><h1>Streamed Story Title</h1>\
            <p>\(Self.storyText)</p><p>\(Self.storyText) more</p></article></div></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Streamed Story Title"))
        XCTAssertTrue(result.contains("real sentence"))
    }

    func testStreamedSegmentsSpreadAcrossThePageGiveNoArticle() throws {
        let html = """
            <html><body><div hidden id="S:0"><p>\(Self.storyText)</p></div>\
            <div hidden id="S:1"><p>\(Self.storyText) jobs</p></div></body></html>
            """
        XCTAssertNil(ArticleExtractor.extract(from: Data(html.utf8), title: "Some Title"))
    }

    func testElementsHiddenByThePageAreDropped() throws {
        let html = """
            <html><body><div><div x-cloak><p>\(String(repeating: "Join our club today for perks and more. ", count: 3))</p></div>\
            <div style="display: none"><p>\(String(repeating: "Hidden promo text that nobody sees. ", count: 4))</p></div>\
            <div class="post"><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></div></div></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("real sentence"))
        XCTAssertFalse(result.contains("Join our club"))
        XCTAssertFalse(result.contains("Hidden promo"))
    }

    func testLongCommentThreadsAreDropped() throws {
        let comment = String(
            repeating: "I disagree with this take for several reasons. ", count: 40)
        let html = """
            <html><body><div class="page"><div class="post"><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></div>\
            <div id="comments"><p>\(comment)</p><p>\(comment)</p></div></div></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("real sentence"))
        XCTAssertFalse(result.contains("I disagree"))
    }

    func testTitleSectionThatHoldsOnlyTheIntroDoesNotCutTheArticleShort() throws {
        let rest = (1...12).map {
            "<p>Part \($0) of the long story continues here with plenty of words to read. \(Self.storyText)</p>"
        }.joined()
        let html = """
            <html><body><article><div class="intro"><h1>The Chosen Story Title</h1>\
            <p>\(Self.storyText)</p></div><div class="rest">\(rest)</div></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("Part 12 of the long story"))
    }

    func testLongNewsletterItemsSurviveButSignupBoxesDoNot() throws {
        let item = { (n: Int) in
            "<div class=\"newsletter-html\"><a href=\"https://a.test/\(n)\">Story \(n)</a> \(Self.storyText)</div>"
        }
        let html = """
            <html><body><article>\((1...4).map(item).joined())\
            <div class="newsletter-box">Subscribe to our newsletter for daily updates.</div></article></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("Story 4"))
        XCTAssertFalse(result.contains("Subscribe to our newsletter"))
    }

    func testPageWrappedInOneBigFormKeepsItsStory() throws {
        let html = """
            <html><body><form id="aspnetForm"><div class="post"><p>\(Self.storyText)</p>\
            <p>\(Self.storyText) more</p><p>\(Self.storyText) again</p><p>\(Self.storyText) last</p></div><div class="search"><input name="q"></div></form></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("real sentence"))
    }

    func testTaxonomyClassesDoNotMarkAPostAsNoise() throws {
        let html = """
            <html><body><div id="content"><div class="post category-ad-tech tag-social-media">\
            <p>\(Self.storyText)</p><p>\(Self.storyText) more</p></div></div></body></html>
            """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("real sentence"))
    }

    func testShortPageIsReadableOnlyWhenAskedForExplicitly() throws {
        let html = """
            <html><body><div class="post"><h1>Tiny Post</h1><p>A short note of about one hundred and fifty characters, which is real writing but too brief for feeds.</p></div></body></html>
            """
        XCTAssertNil(ArticleExtractor.extract(from: Data(html.utf8)))
        let result = ArticleExtractor.$lenient.withValue(true) {
            ArticleExtractor.extract(from: Data(html.utf8), title: "Tiny Post")
        }
        XCTAssertTrue(try XCTUnwrap(result).contains("short note"))
    }

    func testSectionHeadingsWrittenAsH1DoNotDeleteTheArticle() throws {
        let html = """
            <html><body><main><h1>The Chosen Story Title</h1><article>\
            <p>\(Self.storyText)</p><h1>A Section Heading Inside</h1><p>\(Self.storyText) more</p>\
            <h1>Another Section Heading Here</h1><p>\(Self.storyText) last</p></article></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("more"))
        XCTAssertTrue(result.contains("last"))
    }

    func testBodyWrapperStartingWithASectionH1Survives() throws {
        let html = """
            <html><body><main><header><h1>The Chosen Story Title</h1></header>\
            <div class="body"><h1>Opening Section Heading Here</h1><p>\(Self.storyText)</p>\
            <h1>Second Section Heading Here</h1><p>\(Self.storyText) tail</p></div></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("tail"))
    }

    func testTeaserAsideInsideTheBodyContainerDoesNotDeleteTheBody() throws {
        let html = """
            <html><body><main><article><hgroup><h1>The Chosen Story Title</h1></hgroup>\
            <div class="main"><p>\(Self.storyText)</p><aside><div><article><h1><a href="/other">Another Story Teaser Heading</a></h1></article></div></aside>\
            <p>\(Self.storyText) tail</p></div></article></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("tail"))
        XCTAssertFalse(result.contains("Teaser"))
    }

    func testTitleWithATrailingSuffixStillMatchesItsHeading() {
        XCTAssertTrue(
            ArticleExtractor.sameTitle(
                "Apple Patches December Bugs", "Apple Patches December Bugs (Tue, Dec 15th)"))
        XCTAssertFalse(ArticleExtractor.sameTitle("Short", "Short and sweet story here"))
    }

    func testHostileNestingDepthIsRefused() {
        let html =
            "<html><body><article>" + String(repeating: "<div>", count: 5000)
            + "<p>text</p></article></body></html>"
        XCTAssertNil(ArticleExtractor.extract(from: Data(html.utf8)))
    }

    func testWrapperAroundTheArticleHeadingIsNeverAnAd() throws {
        let html = """
            <html><body><main><div class="inner ad-layout"><article><h1>The Chosen Story Title</h1>\
            <pre>\(String(repeating: "code line here\n", count: 20))</pre><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></article></div></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("real sentence"))
    }

    func testLeadParagraphInsideArticleHeaderIsKept() throws {
        let html = """
            <html><body><header><a href="/">Site</a></header><article><header><h1>The Chosen Story Title</h1>\
            <p>This lead paragraph summarises the whole story in one sentence for readers.</p></header>\
            <p>\(Self.storyText)</p><p>\(Self.storyText) more</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("lead paragraph summarises"))
        XCTAssertFalse(result.contains(">Site<"))
    }

    func testLeadParagraphBesideTheBodySectionIsKept() throws {
        let html = """
            <html><body><main><article><div><header><h1>The Chosen Story Title</h1>\
            <p>This lead paragraph summarises the whole story in one sentence for readers.</p></header>\
            <section><p>\(Self.storyText)</p><p>\(Self.storyText) more</p></section></div></article></main></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(
                from: Data(html.utf8), title: "The Chosen Story Title"))
        XCTAssertTrue(result.contains("lead paragraph summarises"))
        XCTAssertFalse(result.contains("The Chosen Story Title"))
    }
}
