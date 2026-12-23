import WebKit
import XCTest

@testable import Watchpost

final class ExtractorTests: XCTestCase {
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

    func testFeedTextGetsTheSameCleanupAsExtractedPages() {
        let verge =
            "<p>Body text of the story.</p><p><strong>Follow topics and authors</strong> from this story.</p><ul><li></li><li></li></ul><h2>Most Popular</h2><ol><li>Other story</li></ol>"
        let cleaned = ArticleTidy.forReader(verge)
        XCTAssertTrue(cleaned.contains("Body text"))
        XCTAssertFalse(cleaned.contains("Follow topics"))
        XCTAssertFalse(cleaned.contains("Most Popular"))
        let macrumors =
            "<p>Story.</p><br/>This article, &quot;<a href=\"https://x.test\">Title</a>&quot; first appeared on <a href=\"https://m.test\">MacRumors.com</a><br/><br/><a href=\"https://f.test\">Discuss this article</a> in our forums<br/><br/>"
        XCTAssertEqual(
            ArticleTidy.forReader(macrumors).trimmingCharacters(
                in: .whitespacesAndNewlines), "<p>Story.</p>")
        let wordpress =
            "<p>Story.</p>\n<p>The post <a href=\"https://x.test\">Title</a> appeared first on <a href=\"https://p.test\">Phandroid</a>.</p>"
        XCTAssertEqual(
            ArticleTidy.forReader(wordpress).trimmingCharacters(
                in: .whitespacesAndNewlines), "<p>Story.</p>")
    }

    func testSiteBoilerplateBlocksAreDropped() throws {
        let filler = String(
            repeating:
                "A real sentence about the story, long enough to count. ",
            count: 6)
        let html = """
            <html><body><article><h1>Story</h1><p>\(filler)</p><p>\(filler)</p><p>\(filler)</p>\
            <p>Charging type USB Type-C Weight 0.32 lb $28 at Amazon Expand Collapse</p>\
            <p>Jane is a writer. She likes cats. See full bio</p>\
            <p>FTC: We use income earning auto affiliate links. More.</p></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "Story"))
        XCTAssertFalse(result.contains("Expand Collapse"))
        XCTAssertFalse(result.contains("See full bio"))
        XCTAssertFalse(result.contains("income earning"))
        XCTAssertTrue(result.contains("A real sentence"))
    }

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

    func testTidyRemovesPageResidue() {
        let html = """
            <ul><li></li><li></li></ul><p>Intro paragraph that stays.</p>Dec 18, 2026, 11:04 PM UTC<img src="https://x.test/a.jpg?w=1" alt="Hero"><img src="https://x.test/a.jpg?w=2" alt="Hero">\
            <a href="/authors/jay"><img src="https://x.test/jay.jpg" alt="Jay"></a><p>Body stays.</p><strong>Follow topics and authors</strong> from this story.\
            <h2>Hosts</h2><h2>Feedback?</h2><p>Mail us.</p><a href="/deal"></a><img src="https://x.test/promo.jpg" alt="p">Promo caption<p>[ <a href="/c">0 comments</a> ]</p>\
            <img src="https://x.test/b.png" alt="Add as a preferred source on Google"><hr><h2>Most Popular</h2><ol><li>Other story</li></ol>
            """
        let result = ArticleTidy.clean(html + String(repeating: " ", count: 0))
        XCTAssertTrue(result.contains("Intro paragraph that stays."))
        XCTAssertTrue(result.contains("Body stays."))
        XCTAssertTrue(result.contains("Mail us."))
        XCTAssertEqual(result.components(separatedBy: "a.jpg").count, 2)
        for gone in [
            "<li></li>", "Dec 18", "jay.jpg", "Follow topics", "Hosts",
            "promo.jpg", "comments", "preferred source", "Most Popular",
            "Other story",
        ] {
            XCTAssertFalse(result.contains(gone), gone)
        }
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

    func testSubscribersOnlyLegendBeforeTheStoryIsNotAPaywall() throws {
        let filler = String(
            repeating: "A real sentence about the story goes here. ", count: 8)
        let html = """
            <html><body><article><div class="prefs"><span>* Subscribers only</span></div>\
            <div class="body"><p>\(filler)</p><p>\(filler) more</p></div></article></body></html>
            """
        let result = try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8)))
        XCTAssertTrue(result.contains("real sentence"))
    }

    private static let storyText = String(
        repeating: "A real sentence about the story goes here. ", count: 8)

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

    func testEveryTidyRuleChangesItsSampleAndLeavesPlainTextAlone() {
        let plain = "<p>A plain paragraph with ordinary words in it.</p>"
        for rule in ArticleTidy.allRules {
            XCTAssertNotEqual(rule.apply(rule.sample), rule.sample, rule.name)
            XCTAssertEqual(rule.apply(plain), plain, rule.name)
        }
    }

    func testEveryJunkPhraseMatchesItsSampleAndNotPlainText() {
        for source in ArticleExtractor.junkSources {
            XCTAssertNotNil(
                source.sample.firstMatch(of: ArticleExtractor.junkPhrases), source.name)
        }
        XCTAssertNil(
            "A plain sentence about the weather today."
                .firstMatch(of: ArticleExtractor.junkPhrases))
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

    func testTitleWithATrailingSuffixStillMatchesItsHeading() {
        XCTAssertTrue(
            ArticleExtractor.sameTitle(
                "Apple Patches December Bugs", "Apple Patches December Bugs (Tue, Dec 15th)"))
        XCTAssertFalse(ArticleExtractor.sameTitle("Short", "Short and sweet story here"))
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

    func testHostileNestingDepthIsRefused() {
        let html =
            "<html><body><article>" + String(repeating: "<div>", count: 5000)
            + "<p>text</p></article></body></html>"
        XCTAssertNil(ArticleExtractor.extract(from: Data(html.utf8)))
    }

    func testTranslationBlocksSurviveGreaterThanInsideAttributes() {
        let html = "<p class=\"a>b\">attr gt</p>"
        XCTAssertEqual(ArticleTranslate.blocks(in: html), ["attr gt"])
        XCTAssertEqual(
            ArticleTranslate.apply(ArticleTranslate.blocks(in: html), to: html), html)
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

    private func extract(_ body: String) throws -> String {
        let html = "<html><body><article><h1>The Chosen Story Title</h1>\(body)</article></body></html>"
        return try XCTUnwrap(
            ArticleExtractor.extract(from: Data(html.utf8), title: "The Chosen Story Title"))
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

    func testImageKeepsItsPlaceBetweenLooseText() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><div>Before the picture<img src=\"https://i.test/a.jpg\">After the picture</div>")
        let before = try XCTUnwrap(result.range(of: "Before the picture"))
        let image = try XCTUnwrap(result.range(of: "a.jpg"))
        let after = try XCTUnwrap(result.range(of: "After the picture"))
        XCTAssertTrue(before.lowerBound < image.lowerBound && image.lowerBound < after.lowerBound)
    }

    func testCodeLinesInDivsStayInsideTheCodeBlock() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><pre><code><div class=\"line\"><span># comment</span></div><div class=\"line\">run --now</div></code></pre><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("# comment\nrun --now"), result)
        XCTAssertFalse(result.contains("<p># comment"), result)
    }

    func testRelatedLabelFollowedByAListEndsTheArticle() throws {
        let tail = "<p>Sur le même thème</p><ul><li><p>Another story one</p></li><li><p>Another story two</p></li></ul>"
        let result = try extract("<p>\(Self.storyText)</p><p>\(Self.storyText) more</p>" + tail)
        XCTAssertTrue(result.contains("more"), result)
        XCTAssertFalse(result.contains("Another story"), result)
    }

    func testInlineRelatedLabelDoesNotCutTheRestOfTheArticle() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p>Read more</p><p><a href=\"https://x.test\">Linked teaser</a></p><p>\(Self.storyText) the ending</p>")
        XCTAssertTrue(result.contains("the ending"), result)
    }

    func testEditorialProductCardsStayInARoundup() throws {
        let card = { (name: String) in
            "<div class=\"product-card\"><h3>\(name)</h3><div>\(Self.storyText)</div><a href=\"https://x.test\">Buy</a></div>"
        }
        let result = try extract("<p>\(Self.storyText)</p>" + card("Pick one") + card("Pick two"))
        XCTAssertTrue(result.contains("Pick one") && result.contains("Pick two"), result)
    }

    func testSuggestedHeadingBeforeAListEndsAShortArticle() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><h2>Suggested stories</h2><ul><li><p>Other story one</p></li><li><p>Other story two</p></li></ul>")
        XCTAssertTrue(result.contains("real sentence"), result)
        XCTAssertFalse(result.contains("Other story"), result)
    }

    func testSponsoredPromoHeadingWithTrackingLinkIsCut() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p>\(Self.storyText) end</p><img src=\"https://i.test/promo.jpg\"><h2><a href=\"https://vendor.test/x?utm_source=site\">Join our webinar</a></h2><p>Bring your questions.</p>")
        XCTAssertTrue(result.contains("end"), result)
        XCTAssertFalse(result.contains("webinar") || result.contains("promo.jpg"), result)
    }

    func testLeadingLinkOnlyMenuIsDropped() throws {
        let menu = (1...7).map { "<li><a href=\"/m\($0)\">Menu item \($0)</a></li>" }.joined()
        let result = try extract("<ul>\(menu)</ul><p>\(Self.storyText)</p><p>\(Self.storyText) more</p>")
        XCTAssertTrue(result.contains("real sentence"), result)
        XCTAssertFalse(result.contains("Menu item"), result)
    }

    func testInOtherNewsRoundupStaysIntact() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><h2>In Other News</h2><p>\(Self.storyText) first item</p><p>\(Self.storyText) second item</p>")
        XCTAssertTrue(result.contains("second item"), result)
    }

    func testMultiLineCodeInsideAParagraphBecomesACodeBlock() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p><code><br>ls -l one<br>ls -l two<br></code></p><p>\(Self.storyText) after</p>")
        XCTAssertTrue(result.contains("<pre><code>ls -l one\nls -l two</code></pre>"), result)
    }

    func testDanishPaywallPromptEndsTheArticle() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p>\(Self.storyText) more</p><h2>Læs videre for 1 kr.</h2><p>Allerede abonnent? Log ind</p><p>Related headline text that is long enough to count as a real paragraph here.</p>")
        XCTAssertTrue(result.contains("more"), result)
        XCTAssertFalse(result.contains("Related headline"), result)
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
