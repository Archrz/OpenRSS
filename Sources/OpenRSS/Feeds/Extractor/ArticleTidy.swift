import Foundation

enum ArticleTidy {
    private static let emptyList =
        #"<(ul|ol)\b[^>]*>(\s*<li\b[^>]*>\s*</li>)*\s*</\1>"#
    private static let authorAvatar =
        #"<a\b[^>]*href="[^"]*/(authors?|staff|people|profile|team)/[^"]*"[^>]*>\s*<img\b[^>]*>\s*</a>"#
    private static let dateOnly =
        #"(?<=^|>)\s*(Mon|Tue|Wed|Thu|Fri|Sat|Sun)?[a-z]*,?\s*[A-Z][a-z]{2,8}\.? \d{1,2},? 20\d\d(,? \d{1,2}:\d{2}\s?([AP]M)?( [A-Z]{2,4})?)?\s*(?=<|$)"#
    private static let promoCard =
        #"<a\b[^>]*href="[^"]*"[^>]*></a>\s*(<p>\s*</p>\s*)?<img\b[^>]*>\s*(<p>\s*</p>\s*)?[^<]{0,100}?(?=<a\b|<p\b|<h\d|Disclaimer|$)"#
    private static let footerDisclaimer =
        #"Disclaimer\s*<p>[^<]{0,900}</p>\s*$"#
    private static let leadingLabel =
        #"^\s*(Join the conversation|Comments)\s*(?=<)"#
    private static let emptyBits = #"<a\b[^>]*>\s*</a>|<p>\s*</p>"#
    private static let commentCount =
        #"\[\s*<a\b[^>]*>\s*\d+ comments?\s*</a>\s*\]"#
    private static let badgeImage =
        #"<img\b[^>]*alt="[^"]*(preferred source|add as a preferred)[^"]*"[^>]*>"#
    private static let trailingRule = #"(<hr\s*/?>\s*)+$"#
    private static let emptyHeading =
        #"<h([1-6])\b[^>]*>[^<]*</h\1>\s*(?=<h[1-6]\b|$)"#
    private static let leadingTopics =
        #"^\s*<ul>\s*(<li>\s*<a\b[^>]*>[^<]{1,30}</a>\s*</li>\s*)+</ul>"#
    private static let followPrompt =
        #"<strong>\s*Follow (topics|authors)[^<]*</strong>[^<]*"#
    private static let tailHeading = try! Regex(
        #"<h[1-6]\b[^>]*>\s*(most popular|trending|related[^<]*|more from[^<]*|recommended[^<]*|you may also like|read more|latest (news|stories)|popular (posts|stories))\s*</h[1-6]>"#
    ).ignoresCase()
    private static let image = #/<img\b[^>]*>/#
    private static let imagelessFigure =
        #"<figure\b[^>]*>(?:(?!<img|<picture|<video|<iframe|<audio)[\s\S])*?</figure>"#
    private static let inlineStyle = #"\s+style\s*=\s*("[^"]*"|'[^']*')"#

    private static let imageCredit =
        #"(<img\b[^>]*>)\s*([^<\s.][^<.]{1,60}/[^<.]{1,30}?)\s*(?=<|$)"#
    private static let imageRun =
        #"((<figure>\s*<img\b[^>]*>\s*</figure>|<img\b[^>]*>)\s*){2,}"#

    private static let feedFooters = [
        #"(<br\s*/?>\s*)*This article, &quot;[\s\S]*?Discuss this article</a>\s*in our forums\s*(<br\s*/?>\s*)*$"#,
        #"<p[^>]*>(?:(?!</p>)[\s\S])*?(appeared first on|first appeared on|blev først udgivet på|ble først publisert på)(?:(?!</p>)[\s\S])*</p>\s*$"#,
    ]

    static func forReader(_ html: String) -> String {
        var result = clean(stripInlineStyles(html))
        for pattern in feedFooters {
            result = result.replacingOccurrences(
                of: pattern, with: "", options: .regularExpression)
        }
        return result.replacingOccurrences(
            of: imageRun, with: "<div class=\"gallery\">$0</div>",
            options: .regularExpression)
    }

    static func stripInlineStyles(_ html: String) -> String {
        html.replacingOccurrences(
            of: inlineStyle, with: "", options: .regularExpression)
    }

    static func clean(_ html: String) -> String {
        var result = html
        for pattern in [
            authorAvatar, followPrompt, dateOnly, promoCard, footerDisclaimer,
            imagelessFigure, leadingLabel, leadingTopics, commentCount,
            badgeImage, emptyBits,
        ] {
            result = result.replacingOccurrences(
                of: pattern, with: "", options: .regularExpression)
        }
        result = result.replacingOccurrences(
            of: imageCredit, with: "$1<figcaption>$2</figcaption>",
            options: .regularExpression)
        result = cutTail(result)
        result = dropRepeatedImages(result)
        var previous = ""
        while previous != result {
            previous = result
            for pattern in [emptyList, emptyHeading, trailingRule] {
                result = result.replacingOccurrences(
                    of: pattern, with: "", options: .regularExpression)
            }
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
        for range in duplicates.reversed() {
            result.removeSubrange(
                result.index(
                    result.startIndex,
                    offsetBy: html.distance(
                        from: html.startIndex, to: range.lowerBound))..<result
                    .index(
                        result.startIndex,
                        offsetBy: html.distance(
                            from: html.startIndex, to: range.upperBound)))
        }
        return result
    }

    private static func attribute(_ name: String, in tag: String) -> String {
        tag.firstMatch(of: try! Regex("\\b\(name)=\"([^\"]*)\""))
            .flatMap { $0.output[1].substring.map(String.init) } ?? ""
    }
}
