import Foundation

enum ArticleTidy {
    struct Rule {
        let name: String
        let pattern: String
        let sample: String
        var replacement = ""

        func apply(_ html: String) -> String {
            html.replacingOccurrences(
                of: pattern, with: replacement, options: .regularExpression)
        }
    }

    static let strip: [Rule] = [
        Rule(
            name: "author avatar link",
            pattern: #"<a\b[^>]*href="[^"]*/(authors?|staff|people|profile|team)/[^"]*"[^>]*>\s*<img\b[^>]*>\s*</a>"#,
            sample: #"<a href="/authors/jo"><img src="a.jpg"></a>"#),
        Rule(
            name: "follow topics prompt",
            pattern: #"<strong>\s*Follow (topics|authors)[^<]*</strong>[^<]*"#,
            sample: "<strong>Follow topics</strong>"),
        Rule(
            name: "date line on its own",
            pattern: #"(?<=^|>)\s*(Mon|Tue|Wed|Thu|Fri|Sat|Sun)?[a-z]*,?\s*[A-Z][a-z]{2,8}\.? \d{1,2},? 20\d\d(,? \d{1,2}:\d{2}\s?([AP]M)?( [A-Z]{2,4})?)?\s*(?=<|$)"#,
            sample: "<p>x</p>December 19, 2026<p>y</p>"),
        Rule(
            name: "promo card with image",
            pattern: #"<a\b[^>]*href="[^"]*"[^>]*></a>\s*(<p>\s*</p>\s*)?<img\b[^>]*>\s*(<p>\s*</p>\s*)?[^<]{0,100}?(?=<a\b|<p\b|<h\d|Disclaimer|$)"#,
            sample: #"<a href="x"></a><img src="y">Promo<p>next</p>"#),
        Rule(
            name: "trailing disclaimer",
            pattern: #"Disclaimer\s*<p>[^<]{0,900}</p>\s*$"#,
            sample: "Disclaimer<p>Some text</p>"),
        Rule(
            name: "figure without media",
            pattern: #"<figure\b[^>]*>(?:(?!<img|<picture|<video|<iframe|<audio)[\s\S])*?</figure>"#,
            sample: "<figure><figcaption>x</figcaption></figure>"),
        Rule(
            name: "leading comments label",
            pattern: #"^\s*(Join the conversation|Comments)\s*(?=<)"#,
            sample: "Comments <p>x</p>"),
        Rule(
            name: "leading topic chips",
            pattern: #"^\s*<ul>\s*(<li>\s*<a\b[^>]*>[^<]{1,30}</a>\s*</li>\s*)+</ul>"#,
            sample: ##"<ul><li><a href="#">AI</a></li></ul><p>x</p>"##),
        Rule(
            name: "comment count link",
            pattern: #"\[\s*<a\b[^>]*>\s*\d+ comments?\s*</a>\s*\]"#,
            sample: ##"[ <a href="#">12 comments</a> ]"##),
        Rule(
            name: "preferred source badge",
            pattern: #"<img\b[^>]*alt="[^"]*(preferred source|add as a preferred)[^"]*"[^>]*>"#,
            sample: #"<img src="a" alt="Add as a preferred source">"#),
        Rule(
            name: "register to keep reading banner",
            pattern: #"(<[^/>][^>]*>\s*)*This is not a paywall\.[\s\S]*$"#,
            sample: "<p>x</p><div><p>This is not a paywall. Log in or register for free to keep reading.</p></div>"),
        Rule(
            name: "empty link or paragraph",
            pattern: #"<a\b[^>]*>\s*</a>|<p>\s*</p>"#,
            sample: "<p></p>"),
    ]

    static let creditAsCaption = Rule(
        name: "image credit becomes caption",
        pattern: #"(<img\b[^>]*>)\s*([^<\s.][^<.]{1,60}/[^<.]{1,30}?)\s*(?=<|$)"#,
        sample: #"<img src="a.jpg">Jane Doe/Reuters<p>x</p>"#,
        replacement: "$1<figcaption>$2</figcaption>")

    static let settle: [Rule] = [
        Rule(
            name: "empty list",
            pattern: #"<(ul|ol)\b[^>]*>(\s*<li\b[^>]*>\s*</li>)*\s*</\1>"#,
            sample: "<ul><li></li></ul>"),
        Rule(
            name: "heading with no content",
            pattern: #"<h([1-6])\b[^>]*>[^<]*</h\1>\s*(?=<h[1-6]\b|$)"#,
            sample: "<h2>Empty</h2><h2>Next</h2>"),
        Rule(
            name: "trailing horizontal rules",
            pattern: #"(<hr\s*/?>\s*)+$"#,
            sample: "<p>x</p><hr>"),
    ]

    static let feedFooters: [Rule] = [
        Rule(
            name: "forum discussion footer",
            pattern: #"(<br\s*/?>\s*)*This article, &quot;[\s\S]*?Discuss this article</a>\s*in our forums\s*(<br\s*/?>\s*)*$"#,
            sample: ##"<p>x</p>This article, &quot;T&quot; <a href="#">Discuss this article</a> in our forums"##),
        Rule(
            name: "appeared first on footer",
            pattern: #"<p[^>]*>(?:(?!</p>)[\s\S])*?(appeared first on|first appeared on|blev først udgivet på|ble først publisert på)(?:(?!</p>)[\s\S])*</p>\s*$"#,
            sample: "<p>x</p><p>The post A appeared first on B.</p>"),
    ]

    static let inlineStyle = Rule(
        name: "inline style attribute",
        pattern: #"\s+style\s*=\s*("[^"]*"|'[^']*')"#,
        sample: #"<p style="color:red">x</p>"#)

    static let gallery = Rule(
        name: "run of images becomes a gallery",
        pattern: #"((<figure>\s*<img\b[^>]*>\s*</figure>|<img\b[^>]*>)\s*){2,}"#,
        sample: #"<img src="a"><img src="b">"#,
        replacement: #"<div class="gallery">$0</div>"#)

    static var allRules: [Rule] {
        strip + [creditAsCaption] + settle + feedFooters + [inlineStyle, gallery]
    }

    private static let tailHeading = try! Regex(
        #"<h[1-6]\b[^>]*>\s*(most popular|trending|related[^<]*|more from[^<]*|recommended[^<]*|you may also like|read more|latest (news|stories)|popular (posts|stories))\s*</h[1-6]>"#
    ).ignoresCase()
    private static let image = #/<img\b[^>]*>/#
    private static let carouselList = try! Regex(
        #"<ul\b[^>]*>\s*(?:<li\b[^>]*>\s*(?:<figure\b[^>]*>\s*)?<img\b[^>]*>\s*(?:<figcaption\b[^>]*>[^<]*</figcaption>\s*)?(?:</figure>\s*)?</li>\s*)+</ul>"#)

    static func forReader(_ html: String) -> String {
        let result = feedFooters.reduce(clean(stripInlineStyles(html))) {
            $1.apply($0)
        }
        return gallery.apply(result)
    }

    static func stripInlineStyles(_ html: String) -> String {
        inlineStyle.apply(html)
    }

    static func clean(_ html: String) -> String {
        var result = strip.reduce(html) { $1.apply($0) }
        result = creditAsCaption.apply(result)
        result = cutTail(result)
        result = dropRepeatedImages(result)
        result = foldCarousels(result)
        var previous = ""
        while previous != result {
            previous = result
            result = settle.reduce(result) { $1.apply($0) }
        }
        return result
    }

    private static func cutTail(_ html: String) -> String {
        guard let match = html.matches(of: tailHeading).last,
            html.distance(from: html.startIndex, to: match.range.lowerBound)
                * 10 > html.count * 4
        else { return html }
        return String(html[..<match.range.lowerBound])
    }

    private static func dropRepeatedImages(_ html: String) -> String {
        var result = html
        var previous: (key: String, end: String.Index)?
        var duplicates: [Range<String.Index>] = []
        for match in html.matches(of: image) {
            let tag = String(html[match.range])
            let source =
                attribute("src", in: tag).split(separator: "?").first.map(
                    String.init) ?? ""
            let key = attribute("alt", in: tag) + "|" + source
            if let last = previous, last.key == key,
                html[last.end..<match.range.lowerBound].allSatisfy(
                    \.isWhitespace)
            {
                duplicates.append(match.range)
            }
            previous = (key, match.range.upperBound)
        }
        for range in duplicates.reversed() { result.removeSubrange(range) }
        return result
    }

    static func foldCarousels(_ html: String) -> String {
        let images = html.matches(of: image).map {
            (at: $0.range.lowerBound, key: imagePath(String(html[$0.range])))
        }
        var result = html
        for match in html.matches(of: carouselList).reversed() {
            let block = String(html[match.range])
            let keys = block.matches(of: image).map {
                imagePath(String(block[$0.range]))
            }
            let earlier = Set(
                images.filter { $0.at < match.range.lowerBound }.map(\.key))
            let folded =
                keys.allSatisfy(earlier.contains)
                ? ""
                : block
                    .replacingOccurrences(
                        of: #"<ul\b[^>]*>"#, with: #"<div class="carousel">"#,
                        options: .regularExpression)
                    .replacingOccurrences(
                        of: #"<li\b[^>]*>"#, with: #"<div class="slide">"#,
                        options: .regularExpression)
                    .replacingOccurrences(of: "</li>", with: "</div>")
                    .replacingOccurrences(of: "</ul>", with: "</div>")
            result.replaceSubrange(match.range, with: folded)
        }
        return result
    }

    private static func imagePath(_ tag: String) -> String {
        attribute("src", in: tag).split(separator: "?").first.map(String.init) ?? ""
    }

    private static func attribute(_ name: String, in tag: String) -> String {
        tag.firstMatch(of: try! Regex("\\b\(name)=\"([^\"]*)\""))
            .flatMap { $0.output[1].substring.map(String.init) } ?? ""
    }
}
