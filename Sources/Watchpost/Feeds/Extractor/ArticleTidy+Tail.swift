import Foundation

extension ArticleTidy {
    private static let tailLabels =
        #"most popular|trending( now)?|related( articles| stories| posts| content| coverage)?|you (may|might) also like|read (more|next|also)|up next|next up|see also|latest (news|stories|videos)|popular (posts|stories)|upcoming events|our sponsors|sponsors|more stories|top stories|don.t miss|sur le même thème|à lire aussi|lesen sie auch|mehr zum thema|weiterlesen|siehe auch|lee también|leia também|veja também|leggi anche|lees ook|læs også|les også|läs även|lue myös|article list|latest articles|recent (posts|articles)|more articles|related reading|further reading|most (read|viewed)|more on this topic|keep reading|suggested( for you| stories| articles| news| reads)?|أخبار مقترحة|اقرأ أيضا|اقرأ أيضاً|قد يعجبك"#

    private static let tailHeading = regex(
        #"<h[1-6]\b[^>]*>\s*(?:"# + tailLabels + #"|related[^<]*|more from[^<]*|recommended[^<]*|suggested[^<]*)\s*</h[1-6]>"#,
        .caseInsensitive)

    private static let tailLabel = regex(
        #"<p\b[^>]*>\s*(?:<(?:strong|b|em)>\s*)?(?:"# + tailLabels + #")\s*:?\s*(?:</(?:strong|b|em)>\s*)?</p>"#,
        .caseInsensitive)

    private static let listItem = regex(#"<li\b[\s\S]*?</li>"#)

    static let paragraph = regex(#"<p\b[^>]*>([\s\S]*?)</p>"#)

    private static let anyTag = regex(#"<[^>]+>"#)

    private static let anchorText = regex(#"<a\b[^>]*>([^<]*)</a>"#)

    private static let listOpen = regex(#"<li\b"#)

    private static let linkedListItem = regex(#"<li\b[^>]*>\s*<a\b"#)

    private static let linkOnlyParagraph = regex(#"<p\b[^>]*>\s*(?:<a\b[^>]*>[^<]*</a>\s*)+</p>"#)

    private static let lineBreak = regex(#"<br\s*/?>"#)

    private static func prose(_ tail: Substring) -> Int {
        paragraph.captures(in: listItem.replace(in: String(tail))).reduce(0) { total, piece in
            let text = anyTag.replace(in: piece).trimmingCharacters(in: .whitespacesAndNewlines).count
            let linked = anchorText.captures(in: piece).reduce(0) { $0 + $1.count }
            return total + (linked * 2 < text ? text : 0)
        }
    }

    private static let promoHeading = regex(
        #"<h[1-6]\b[^>]*>\s*<a\b[^>]*href="[^"]*utm_[^"]*"[^>]*>[^<]*</a>\s*</h[1-6]>"#)

    static func cutTail(_ html: String) -> String {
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

    static func blockCode(_ html: String) -> String {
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

    static func dropLeadingMenu(_ html: String) -> String {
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
}
