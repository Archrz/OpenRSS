import XCTest

@testable import Watchpost

final class ExtractorTidyTests: ExtractorTestCase {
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

    func testEveryTidyRuleChangesItsSampleAndLeavesPlainTextAlone() {
        let plain = "<p>A plain paragraph with ordinary words in it.</p>"
        for rule in ArticleTidy.allRules {
            XCTAssertNotEqual(rule.apply(rule.sample), rule.sample, rule.name)
            XCTAssertEqual(rule.apply(plain), plain, rule.name)
        }
    }

    func testEveryJunkPhraseMatchesItsSampleAndNotPlainText() {
        for source in ArticleExtractor.junkSources {
            XCTAssertTrue(ArticleExtractor.junkPhrases.found(in: source.sample), source.name)
        }
        XCTAssertFalse(
            ArticleExtractor.junkPhrases.found(in: "A plain sentence about the weather today."))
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

    func testDanishPaywallPromptEndsTheArticle() throws {
        let result = try extract(
            "<p>\(Self.storyText)</p><p>\(Self.storyText) more</p><h2>Læs videre for 1 kr.</h2><p>Allerede abonnent? Log ind</p><p>Related headline text that is long enough to count as a real paragraph here.</p>")
        XCTAssertTrue(result.contains("more"), result)
        XCTAssertFalse(result.contains("Related headline"), result)
    }
}
