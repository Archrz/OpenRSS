import XCTest

@testable import OpenRSS

final class SettingsFileTests: XCTestCase {
    @MainActor
    func testSettingsFileRoundTrip() throws {
        let url = URL(
            fileURLWithPath: NSTemporaryDirectory() + UUID().uuidString
                + ".json")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let file = SettingsFile(url: url, defaults: defaults)
        var cap = 0
        file.keepPerFeed = (get: { cap }, set: { cap = $0 })

        try Data(
            #"{"theme": "dark", "text_size": 99, "muted_words": ["deal", "giveaway"], "keep_per_feed": 250, "sort_order": "oldest", "reader_font": "comic"}"#
                .utf8
        ).write(to: url)
        file.load()
        XCTAssertEqual(defaults.integer(forKey: Prefs.appearanceKey), 2)
        XCTAssertEqual(defaults.integer(forKey: Prefs.readerTextSize), 26)
        XCTAssertEqual(
            defaults.string(forKey: Prefs.mutedWordsKey), "deal, giveaway")
        XCTAssertEqual(cap, 250)
        XCTAssertEqual(defaults.string(forKey: Prefs.sortOrderKey), "oldest")
        XCTAssertNil(defaults.string(forKey: Prefs.readerFontKey))
        XCTAssertTrue(file.serialized().contains(#""reader_font" : "sans""#))

        defaults.set(1, forKey: Prefs.appearanceKey)
        file.sync()
        XCTAssertTrue(
            try String(contentsOf: url, encoding: .utf8).contains(
                #""theme" : "light""#))

        try Data("{ nope".utf8).write(to: url)
        file.load()
        XCTAssertNotNil(file.error)
    }

    @MainActor
    func testAdRulesCompileAndHideAdContainers() async throws {
        let list = try await WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "test-reader", encodedContentRuleList: PageCleaner.ruleJSON
        )
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(try XCTUnwrap(list))
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let window = NSWindow(contentRect: web.frame, styleMask: [], backing: .buffered, defer: false)
        window.contentView = web
        web.loadHTMLString(#"<div class="advertisement" id="a">Buy</div><p id="b">Story</p>"#, baseURL: nil)
        try await Task.sleep(for: .seconds(1))

        let script = "getComputedStyle(document.getElementById('a')).display + '/' + getComputedStyle(document.getElementById('b')).display"
        let display = try await web.evaluateJavaScript(script) as? String
        XCTAssertEqual(display, "none/block")
    }

    func testExtractorKeepsArticleAndDropsPageJunk() throws {
        let paragraph = String(repeating: "A real sentence about the story that goes on for a while. ", count: 8)
        let html = """
        <html><head><script>window.cookieBanner()</script></head><body>
        <nav><a href="/">Home</a> Subscribe to our nav menu</nav>
        <div id="cmp-overlay" class="cookie-consent">Consent to Cookies and Data Processing <button>Accept all</button></div>
        <div class="page"><div class="entry">
          <h1>The Real Title</h1>
          <p>\(paragraph)</p>
          <div class="author-box"><p>By Dipan Saha, a writer at the site. Sign in to your MakeUseOf account</p></div>
          <p>Keep up with SlashGear: follow us everywhere.</p>
          <div class="ad-slot">Advertisement: buy things</div>
          <p>\(paragraph)</p>
          <img data-src="https://img.test/photo.jpg" alt="Photo">
          <img src="https://track.test/p.gif" width="1" height="1">
          <p>\(paragraph) <a href="javascript:alert(1)">bad</a> <a href="https://ok.test/x">good</a></p>
        </div></div>
        <aside><p>\(paragraph)</p></aside>
        </body></html>
        """
        let result = try XCTUnwrap(ArticleExtractor.extract(from: Data(html.utf8), title: "The Real Title"))
        XCTAssertTrue(result.contains("A real sentence about the story"))
        XCTAssertFalse(result.contains("The Real Title"))
        XCTAssertFalse(result.contains("Sign in to your"))
        XCTAssertFalse(result.contains("Keep up with"))
        XCTAssertTrue(result.contains(#"src="https://img.test/photo.jpg""#))
        XCTAssertTrue(result.contains(#"href="https://ok.test/x""#))
        XCTAssertFalse(result.contains("javascript:"))
        XCTAssertFalse(result.contains("track.test"))
        XCTAssertFalse(result.contains("Consent"))
        XCTAssertFalse(result.contains("Advertisement"))
        XCTAssertFalse(result.contains("Subscribe"), result)
        XCTAssertFalse(result.contains("<script"))
}
