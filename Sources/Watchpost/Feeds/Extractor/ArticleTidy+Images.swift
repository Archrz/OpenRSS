import Foundation

extension ArticleTidy {
    static let image = regex(#"<img\b[^>]*>"#)

    private static let carouselList = regex(
        #"<ul\b[^>]*>\s*(?:<li\b[^>]*>\s*(?:<figure\b[^>]*>\s*)?<img\b[^>]*>\s*(?:<figcaption\b[^>]*>[^<]*</figcaption>\s*)?(?:</figure>\s*)?</li>\s*)+</ul>"#)

    private static let attributes = Dictionary(
        uniqueKeysWithValues: ["src", "alt"].map { ($0, regex("\\b\($0)=\"([^\"]*)\"")) })

    private static func sourceKey(_ tag: String) -> String {
        String(imagePath(tag).suffix(40))
    }

    static func dropEchoedImageRun(_ html: String) -> String {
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

    static func dropRepeatedImages(_ html: String) -> String {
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

    static func attribute(_ name: String, in tag: String) -> String {
        attributes[name]?.captures(in: tag).first ?? ""
    }
}
