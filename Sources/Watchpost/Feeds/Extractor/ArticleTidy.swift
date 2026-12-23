import Foundation

enum ArticleTidy {
    struct Rule {
        let name: String
        let pattern: String
        let sample: String
        let replacement: String
        private let regex: NSRegularExpression

        init(name: String, pattern: String, sample: String, replacement: String = "") {
            self.name = name
            self.pattern = pattern
            self.sample = sample
            self.replacement = replacement
            regex = try! NSRegularExpression(pattern: pattern)
        }

        func apply(_ html: String) -> String {
            regex.replace(in: html, with: replacement)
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
            name: "skip link",
            pattern: ##"<p>\s*<a\b[^>]*href="#[^"]*"[^>]*>\s*Skip to[^<]*</a>\s*</p>"##,
            sample: ##"<p><a href="#content">Skip to main content</a></p>"##),
        Rule(
            name: "government site banner",
            pattern: #"(<img\b[^>]*>\s*)?<p>(<strong>)?(An official website of the United States Government|Official websites use \.gov|Secure \.gov websites use HTTPS)[\s\S]*?</p>"#,
            sample: #"<img src="a"><p>An official website of the United States Government</p>"#),
        Rule(
            name: "substack post card",
            pattern: #"(<img\b[^>]*>\s*)?<h[1-6]>[^<]*</h[1-6]>\s*<p>\s*<a\b[^>]*>[^<]*</a>\s*</p>\s*<p>·</p>\s*<p>\s*<a\b[^>]*>Read full story</a>\s*</p>"#,
            sample: ##"<h4>Title</h4><p><a href="#">Author</a></p><p>·</p><p><a href="#">Read full story</a></p>"##),
        Rule(
            name: "stock interface label line",
            pattern: #"<(p|h[1-6]|li|div)\b[^>]*>\s*(Join (the )?conversation|Share your thoughts in the comments|Print\s*Save|Recommended Videos|Listen to (this post|the article|article):?|Keep scrolling for more great stories|Webmentions for this page|Annonse|Anzeige|Annons|Reklame|Publicité|Passer la publicité|Réservé aux abonnés|Back to top|Jump to comments|Aggiungi come Fonte preferita)\s*</\1>"#,
            sample: "<p>Join conversation</p>"),
        Rule(
            name: "newsletter signup block",
            pattern: #"(?i)(<p>[^<]{1,60}</p>\s*){1,2}<p>\s*By clicking (Sign Me Up|Subscribe|Sign Up)[^<]*(<a\b[^>]*>[^<]*</a>[^<]*)*</p>"#,
            sample: "<p>Trend Report</p><p>What is viral.</p><p>By clicking Sign Me Up, you agree to our <a href=\"#\">Terms</a>.</p>"),
        Rule(
            name: "scroll prompt image",
            pattern: #"<img\b[^>]*src="[^"]*keep-scrolling[^"]*"[^>]*>"#,
            sample: #"<img src="/images/seamless-keep-scrolling.png" alt="x">"#),
        Rule(
            name: "readers ballot widget",
            pattern: #"<p>\s*Readers.{0,2} (ballot|poll)\s*</p>\s*<p>[^<]{1,120}(<b>[^<]*</b>[^<]*)?</p>\s*<p>[^<]{200,}</p>"#,
            sample: "<p>Readers’ ballot</p><p>Your picks <b>2026</b></p><p>\(String(repeating: "Game of the Year A; ", count: 12))</p>"),
        Rule(
            name: "social icon image",
            pattern: #"(?i)<img\b[^>]*src="[^"]*(/icons?/|social|logo)[^"]*\.svg[^"]*"[^>]*>\s*(<p>\s*Pin (this|it)[^<]{0,40}</p>)?"#,
            sample: #"<img src="/a/icons/utility/socials/pinterest-logo.svg" alt="Pinterest"><p>Pin this recipe for later!</p>"#),
        Rule(
            name: "trailing post cards",
            pattern: #"(<img\b[^>]*>\s*<h[1-6]>\s*<a\b[^>]*>[^<]{1,140}</a>\s*</h[1-6]>\s*<p>[^<]{1,160}</p>\s*){2,}\s*\z"#,
            sample: #"<p>End of the article text.</p><img src="a.jpg"><h3><a href="/a">First post</a></h3><p>Short blurb one.</p><img src="b.jpg"><h3><a href="/b">Second post</a></h3><p>Short blurb two.</p>"#),
        Rule(
            name: "player and share control line",
            pattern: #"(?i)<(p|li|div|span)\b[^>]*>\s*(Listen|Seek|Play|Pause|Mute|Share|Tweet|Pin it|Copy link|Share This Page|Back to News|Skip to content|Tags?:?)\s*</\1>"#,
            sample: "<p>Seek</p>"),
        Rule(
            name: "caption toggle text",
            pattern: #"\s*\b(hide caption|toggle caption|Opens in a new window)\b"#,
            sample: "Photo credit hide caption"),
        Rule(
            name: "ad blocker notice",
            pattern: #"(?i)(<h[1-6]\b[^>]*>[^<]{1,80}(browser|settings|einstellungen)[^<]{0,40}</h[1-6]>\s*)?<p>[^<]{0,300}\b(please|bitte)\b[^<]{0,200}(adblock|ad blocker|werbeblocker)[^<]{0,300}</p>"#,
            sample: "<h3>Browser settings</h3><p>Please disable your adblocker.</p>"),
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

    private static let tailLabels =
        #"most popular|trending( now)?|related( articles| stories| posts| content| coverage)?|you (may|might) also like|read (more|next|also)|up next|next up|see also|latest (news|stories|videos)|popular (posts|stories)|upcoming events|our sponsors|sponsors|more stories|top stories|don.t miss|sur le même thème|à lire aussi|lesen sie auch|mehr zum thema|weiterlesen|siehe auch|lee también|leia também|veja também|leggi anche|lees ook|læs også|les også|läs även|lue myös|article list|latest articles|recent (posts|articles)|more articles|related reading|further reading|most (read|viewed)|more on this topic|keep reading|suggested( for you| stories| articles| news| reads)?|أخبار مقترحة|اقرأ أيضا|اقرأ أيضاً|قد يعجبك"#
    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: options)
    }
    private static let tailHeading = regex(
        #"<h[1-6]\b[^>]*>\s*(?:"# + tailLabels + #"|related[^<]*|more from[^<]*|recommended[^<]*|suggested[^<]*)\s*</h[1-6]>"#,
        .caseInsensitive)
    private static let tailLabel = regex(
        #"<p\b[^>]*>\s*(?:<(?:strong|b|em)>\s*)?(?:"# + tailLabels + #")\s*:?\s*(?:</(?:strong|b|em)>\s*)?</p>"#,
        .caseInsensitive)
    private static let image = regex(#"<img\b[^>]*>"#)
    private static let carouselList = regex(
        #"<ul\b[^>]*>\s*(?:<li\b[^>]*>\s*(?:<figure\b[^>]*>\s*)?<img\b[^>]*>\s*(?:<figcaption\b[^>]*>[^<]*</figcaption>\s*)?(?:</figure>\s*)?</li>\s*)+</ul>"#)
    private static let listItem = regex(#"<li\b[\s\S]*?</li>"#)
    private static let paragraph = regex(#"<p\b[^>]*>([\s\S]*?)</p>"#)
    private static let anyTag = regex(#"<[^>]+>"#)
    private static let anchorText = regex(#"<a\b[^>]*>([^<]*)</a>"#)
    private static let listOpen = regex(#"<li\b"#)
    private static let linkedListItem = regex(#"<li\b[^>]*>\s*<a\b"#)
    private static let linkOnlyParagraph = regex(#"<p\b[^>]*>\s*(?:<a\b[^>]*>[^<]*</a>\s*)+</p>"#)
    private static let lineBreak = regex(#"<br\s*/?>"#)
    private static let attributes = Dictionary(
        uniqueKeysWithValues: ["src", "alt"].map { ($0, regex("\\b\($0)=\"([^\"]*)\"")) })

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
        result = cutTail(dropLeadingMenu(blockCode(result)))
        result = dropRepeatedImages(dropEchoedImageRun(result))
        result = foldCarousels(result)
        var previous = ""
        while previous != result {
            previous = result
            result = settle.reduce(result) { $1.apply($0) }
        }
        return result
    }

    private static func prose(_ tail: Substring) -> Int {
        paragraph.captures(in: listItem.replace(in: String(tail))).reduce(0) { total, piece in
            let text = anyTag.replace(in: piece).trimmingCharacters(in: .whitespacesAndNewlines).count
            let linked = anchorText.captures(in: piece).reduce(0) { $0 + $1.count }
            return total + (linked * 2 < text ? text : 0)
        }
    }

    private static let promoHeading = regex(
        #"<h[1-6]\b[^>]*>\s*<a\b[^>]*href="[^"]*utm_[^"]*"[^>]*>[^<]*</a>\s*</h[1-6]>"#)

    private static func cutTail(_ html: String) -> String {
        let total = html.count
        func after(_ percent: Int, _ index: String.Index) -> Bool {
            html.distance(from: html.startIndex, to: index) * 100 > total * percent
        }
        var cut = html.endIndex
        let headings = tailHeading.ranges(in: html)
        if let heading = headings.last(where: { after(40, $0.lowerBound) }) {
            cut = heading.lowerBound
        }
        let labels = (headings + tailLabel.ranges(in: html))
            .sorted { $0.lowerBound < $1.lowerBound }
        let label = labels.first {
            let rest = html[$0.upperBound...]
            return after(15, $0.lowerBound)
                && (prose(rest) < 500 || rest.drop(while: \.isWhitespace).hasPrefix("<ul"))
        }
        if let label { cut = min(cut, label.lowerBound) }
        if let promo = promoHeading.ranges(in: html).last(where: {
            after(50, $0.lowerBound) && prose(html[$0.upperBound...]) < 600
        }) {
            var start = promo.lowerBound
            let head = html[..<start]
            if let image = head.range(of: "<img", options: .backwards),
                head[image.lowerBound...].filter({ $0 == "<" }).count == 1
            {
                start = image.lowerBound
            }
            cut = min(cut, start)
        }
        return String(html[..<cut])
    }

    private static let codeParagraph = regex(
        #"<p>\s*<code>((?:(?!</code>).)*?<br\s*/?>(?:(?!</code>).)*?)</code>\s*</p>"#,
        .dotMatchesLineSeparators)

    private static func blockCode(_ html: String) -> String {
        var result = html
        for match in codeParagraph.matches(in: html, range: NSRange(html.startIndex..., in: html)).reversed() {
            guard let whole = Range(match.range, in: result), let inner = Range(match.range(at: 1), in: result)
            else { continue }
            let lines = lineBreak.replace(in: String(result[inner]), with: "\n")
                .trimmingCharacters(in: .newlines)
            result.replaceSubrange(whole, with: "<pre><code>\(lines)</code></pre>")
        }
        return result
    }

    private static func dropLeadingMenu(_ html: String) -> String {
        var firstProse = html.startIndex
        var from = html.startIndex
        while let match = paragraph.firstMatch(in: html, range: NSRange(from..., in: html)),
            let whole = Range(match.range, in: html), let inner = Range(match.range(at: 1), in: html)
        {
            let piece = String(html[inner])
            let text = anyTag.replace(in: piece).trimmingCharacters(in: .whitespacesAndNewlines).count
            let linked = anchorText.captures(in: piece).reduce(0) { $0 + $1.count }
            if text >= 100 && linked * 2 < text {
                firstProse = whole.lowerBound
                break
            }
            from = whole.upperBound
        }
        var prefix = String(html[..<firstProse])
        let items = listOpen.count(in: prefix)
        let linkItems = linkedListItem.count(in: prefix)
        if items >= 6, items == linkItems, let open = prefix.range(of: "<ul"),
            let close = prefix.range(of: "</ul>", options: .backwards),
            !prefix[open.lowerBound..<close.upperBound].contains("<p")
        {
            prefix.removeSubrange(open.lowerBound..<close.upperBound)
            prefix = linkOnlyParagraph.replace(in: prefix)
            return prefix + html[firstProse...]
        }
        return html
    }

    private static func sourceKey(_ tag: String) -> String {
        String(imagePath(tag).suffix(40))
    }

    private static func dropEchoedImageRun(_ html: String) -> String {
        let tags = image.ranges(in: html)
        var start = 0
        while start < tags.count {
            var end = start
            while end + 1 < tags.count,
                html[tags[end].upperBound..<tags[end + 1].lowerBound]
                    .allSatisfy(\.isWhitespace)
            {
                end += 1
            }
            if end - start >= 2 {
                let later = Set(tags[(end + 1)...].map { sourceKey(String(html[$0])) })
                let run = tags[start...end].map { sourceKey(String(html[$0])) }
                if run.allSatisfy({ !$0.isEmpty && later.contains($0) }) {
                    var result = html
                    result.removeSubrange(tags[start].lowerBound..<tags[end].upperBound)
                    return result
                }
            }
            start = end + 1
        }
        return html
    }

    private static func dropRepeatedImages(_ html: String) -> String {
        var result = html
        var previous: (key: String, end: String.Index)?
        var duplicates: [Range<String.Index>] = []
        for range in image.ranges(in: html) {
            let tag = String(html[range])
            let source =
                attribute("src", in: tag).split(separator: "?").first.map(
                    String.init) ?? ""
            let key = attribute("alt", in: tag) + "|" + source
            if let last = previous, last.key == key,
                html[last.end..<range.lowerBound].allSatisfy(
                    \.isWhitespace)
            {
                duplicates.append(range)
            }
            previous = (key, range.upperBound)
        }
        for range in duplicates.reversed() { result.removeSubrange(range) }
        return result
    }

    static func foldCarousels(_ html: String) -> String {
        let images = image.ranges(in: html).map {
            (at: $0.lowerBound, key: imagePath(String(html[$0])))
        }
        var result = html
        for range in carouselList.ranges(in: html).reversed() {
            let block = String(html[range])
            let keys = image.ranges(in: block).map {
                imagePath(String(block[$0]))
            }
            let earlier = Set(
                images.filter { $0.at < range.lowerBound }.map(\.key))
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
            result.replaceSubrange(range, with: folded)
        }
        return result
    }

    private static func imagePath(_ tag: String) -> String {
        attribute("src", in: tag).split(separator: "?").first.map(String.init) ?? ""
    }

    private static func attribute(_ name: String, in tag: String) -> String {
        attributes[name]?.captures(in: tag).first ?? ""
    }
}
