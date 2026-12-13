import Foundation

enum ArticleExtractor {
    static func extract(from data: Data, title: String? = nil) -> String? {
        let text =
            String(data: data, encoding: .utf8) ?? String(
                data: data, encoding: .isoLatin1) ?? ""
        guard
            let document = try? XMLDocument(
                xmlString: normalize(text),
                options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever]),
            let root = document.rootElement()
        else { return nil }

        if let title {
            markPath(toHeadingMatching: title, in: root)
            dropLaterArticles(after: title, in: root)
        }
        prune(root, title: title)
        var scores: [Scored] = []
        _ = score(root, into: &scores)
        guard let container = bestContainer(in: scoresInsideArticle(scores))
        else { return nil }
        var state = SerializeState()
        return ArticleTidy.clean(
            (container.children ?? []).map { serialize($0, state: &state) }
                .joined())
    }

    private static func normalize(_ html: String) -> String {
        let tags = "article|aside|header|footer|main|nav|section|figure|figcaption|picture|template|dialog"
        return html
            .replacingOccurrences(of: #"(?is)<head\b.*?</head>|<script\b.*?</script>|<style\b.*?</style>|<noscript\b.*?</noscript>|<!--.*?-->"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\sxmlns(:\w+)?\s*=\s*("[^"]*"|'[^']*')"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "<(" + tags + ")\\b", with: "<div data-tag=\"$1\"", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "</(" + tags + ")\\s*>", with: "</div>", options: [.regularExpression, .caseInsensitive])
    }

    static func letters(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    static func tag(_ element: XMLElement) -> String {
        (element.attribute(forName: "data-tag")?.stringValue ?? element.name
            ?? "").lowercased()
    }
}

extension XMLNode {
    var trimmedText: String {
        (stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
import Foundation
import os

extension ArticleExtractor {
    private static let blockedLinks = OSAllocatedUnfairLock(
        initialState: Set<String>())

    static func fetch(_ link: String, title: String? = nil) async -> String? {
        guard let url = URL(string: link),
            ["http", "https"].contains(url.scheme)
        else {
            return nil
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(browserAgent, forHTTPHeaderField: "User-Agent")
        var status = 0
        if let (data, response) = try? await URLSession.shared.data(
            for: request)
        {
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200, let html = extract(from: data, title: title) {
                return html
            }
        }
        guard Prefs.browserFallback, [401, 403, 429, 503].contains(status),
            !blockedLinks.withLock({ $0.contains(link) })
        else { return nil }
        guard let data = await BrowserFetcher.fetch(url),
            let html = extract(from: data, title: title),
            mentionsTitle(html, title: title)
        else {
            if !Task.isCancelled {
                blockedLinks.withLock { _ = $0.insert(link) }
            }
            return nil
        }
        return html
    }

    private static func mentionsTitle(_ html: String, title: String?) -> Bool {
        guard let title else { return true }
        let text = html.replacingOccurrences(
            of: "<[^>]*>", with: " ", options: .regularExpression
        ).lowercased()
        let words = title.lowercased().split { !$0.isLetter && !$0.isNumber }
            .map(String.init).filter { $0.count > 3 }
        return words.isEmpty
            || Double(words.filter(text.contains).count) / Double(words.count)
                >= 0.4
    }
}
import Foundation

extension ArticleExtractor {
    static func prune(_ element: XMLElement, title: String?) {
        for index in stride(from: element.childCount - 1, through: 0, by: -1) {
            guard let child = element.child(at: index) as? XMLElement else {
                continue
            }
            if isNoise(child) || isTitleHeading(child, title: title) {
                element.removeChild(at: index)
            } else {
                prune(child, title: title)
            }
        }
    }

    private static func isTitleHeading(_ element: XMLElement, title: String?) -> Bool {
        guard let title, tag(element) == "h1" else { return false }
        return letters(element.stringValue ?? "") == letters(title)
    }

    private static func isNoise(_ element: XMLElement) -> Bool {
        let tag = tag(element)
        if droppedTags.contains(tag) { return true }
        if keptTags.contains(tag) { return false }
        if structuralTags.contains(tag) { return paragraphLength(element) < 1200 }

        let label = (element.attribute(forName: "class")?.stringValue ?? "") + " " + (element.attribute(forName: "id")?.stringValue ?? "")
        let words = Set(label.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        if !words.isDisjoint(with: noiseWords) && paragraphLength(element) < 1200 { return true }

        let text = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count <= 400, text.prefixMatch(of: boilerplate) != nil { return true }
        return text.count <= 1000 && text.firstMatch(of: junkPhrases) != nil
    }

    private static func linkDensity(_ element: XMLElement) -> Double {
        func measure(_ node: XMLNode, insideLink: Bool) -> (
            total: Int, linked: Int
        ) {
            guard let element = node as? XMLElement else {
                let length = node.trimmedText.count
                return (length, insideLink ? length : 0)
            }
            let isLink = insideLink || tag(element) == "a"
            return (element.children ?? []).reduce((0, 0)) { sum, child in
                let part = measure(child, insideLink: isLink)
                return (sum.0 + part.total, sum.1 + part.linked)
            }
        }
        let result = measure(element, insideLink: false)
        return result.total == 0
            ? 0 : Double(result.linked) / Double(result.total)
    }
}
import Foundation

extension ArticleExtractor {
    static let minimumLength = 300
    static let browserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"
    static let containerTags: Set<String> = [
        "article", "main", "div", "section", "body",
    ]
    static let droppedTags: Set<String> = [
        "script", "style", "form", "iframe", "noscript", "button", "svg",
        "select", "input", "dialog", "template", "video", "object",
        "embed",
    ]
    static let structuralTags: Set<String> = [
        "nav", "aside", "header", "footer",
    ]
    static let keptTags: Set<String> = ["article", "main", "body", "html"]
    static let noiseWords: Set<String> = [
        "ad", "ads", "advert", "advertisement", "sponsored", "promo",
        "newsletter", "related", "share", "social", "comments", "comment",
        "subscribe", "author", "byline", "avatar", "headshot", "outbrain",
        "taboola", "cookie", "consent", "gdpr", "popup", "modal",
    ]
    static let noiseFragments = [
        "productcard", "product-card", "product-offer", "buy-button",
        "affiliate", "shopping-module", "deal-widget", "ecom-root", "hawk-",
        "collectionwidget", "collection-widget", "display-card", "display-item",
    ]
    static let allowedTags: Set<String> = [
        "p", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote",
        "pre", "code", "em", "strong", "b", "i", "a", "img", "figure",
        "figcaption", "br", "hr", "table", "thead", "tbody", "tr", "th", "td",
        "sup", "sub", "audio",
    ]
    static let voidTags: Set<String> = ["br", "hr", "img"]
    static let blockTags: Set<String> = [
        "div", "ul", "ol", "li", "p", "section", "table", "tr", "td", "figure",
    ]
    static let accessPhrases = try! Regex(
        #"preview view of this article|thank you for your patience|already a subscriber|want all of the times|checking your access"#
    ).ignoresCase()
    static let paywallPhrases = try! Regex(
        #"må være abonnent|for å lese resten|resten av artikkelen|subscribe to (continue|read)|to continue reading|(sign|log) in to (continue|read)|subscribers only|subscriber-only"#
    ).ignoresCase()
}
import Foundation

extension ArticleExtractor {
    typealias Scored = (element: XMLElement, score: Int)

    static func paragraphLength(_ element: XMLElement) -> Int {
        var scores: [Scored] = []
        return score(element, into: &scores)
    }

    static func score(_ node: XMLNode, into scores: inout [Scored]) -> Int {
        guard let element = node as? XMLElement else { return 0 }
        var total = (element.children ?? []).reduce(0) {
            $0 + score($1, into: &scores)
        }
        if element.name?.lowercased() == "p" {
            let length = element.trimmedText.count
            total += length > 40 ? length : 0
        } else {
            let own = (element.children ?? []).filter { $0.kind == .text }
                .reduce(0) { $0 + $1.trimmedText.count }
            if own >= 200 { total += own }
        }
        scores.append((element, total))
        return total
    }

    static func scoresInsideArticle(_ scores: [Scored]) -> [Scored] {
        let marked = scores.filter {
            $0.element.attribute(forName: "data-title-path") != nil
                && $0.score >= minimumLength
        }
        guard
            let anchor = marked.max(by: { $0.element.level < $1.element.level }
            )?.element
        else {
            return scores
        }

        return scores.filter { entry in
            sequence(first: entry.element as XMLNode, next: \.parent).contains {
                $0 === anchor
            }
        }
    }

    static func bestContainer(in scores: [Scored]) -> XMLElement? {
        let containers = scores.filter {
            containerTags.contains(tag($0.element))
        }
        guard let top = containers.map(\.score).max(), top >= minimumLength
        else { return nil }

        let strong = containers.filter { Double($0.score) >= Double(top) * 0.8 }
        let articles = strong.filter { tag($0.element) == "article" }
        return (articles.isEmpty ? strong : articles).max {
            $0.element.level < $1.element.level
        }?.element
    }
}
import Foundation

extension ArticleExtractor {
    struct SerializeState {
        var seen = Set<String>()
        var cutOff = false
    }

    private static func serialize(_ node: XMLNode, seen: inout Set<String>) -> String {
        if node.kind == .text { return escape(node.stringValue ?? "") }
        guard let element = node as? XMLElement else { return "" }
        let tag = tag(element)

        if tag == "p" {
            let text = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count > 80, !seen.insert(text).inserted { return "" }
        }
        var inner = ""
        for child in element.children ?? [] {
            inner += serialize(child, seen: &seen)
        }
        guard allowedTags.contains(tag) else { return inner }

        var attributes = ""
        if tag == "a", let href = safeURL(element.attribute(forName: "href")?.stringValue) {
            attributes = " href=\"\(escape(href))\""
        }
        if tag == "img" {
            guard let source = imageSource(element) else { return "" }
            attributes = " src=\"\(escape(source))\" alt=\"\(escape(element.attribute(forName: "alt")?.stringValue ?? ""))\""
        }
        return voidTags.contains(tag) ? "<\(tag)\(attributes)>" : "<\(tag)\(attributes)>\(inner)</\(tag)>"
    }

    private static func imageSource(_ image: XMLElement) -> String? {
        let isTiny = ["width", "height"].contains { name in
            Int(image.attribute(forName: name)?.stringValue ?? "").map {
                $0 <= 2
            } ?? false
        }
        guard !isTiny else { return nil }

        return ["src", "data-src", "data-lazy-src", "data-original"].lazy
            .compactMap { safeURL(image.attribute(forName: $0)?.stringValue) }
            .first
    }

    private static func safeURL(_ raw: String?) -> String? {
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        let lowered = value.lowercased()
        return ["javascript:", "data:", "vbscript:"].contains { lowered.hasPrefix($0) } ? nil : value
}
import Foundation

extension ArticleExtractor {
    static func markPath(
        toHeadingMatching title: String, in root: XMLElement
    ) {
        let wanted = letters(title)
        guard !wanted.isEmpty,
            let headings = try? root.nodes(forXPath: "//h1 | //h2"),
            let heading = headings.first(where: {
                letters($0.stringValue ?? "") == wanted
            })
        else { return }

        for case let element as XMLElement in sequence(
            first: heading.parent, next: { $0?.parent }
        ).compactMap({ $0 }) {
            if let mark = XMLNode.attribute(
                withName: "data-title-path", stringValue: "1") as? XMLNode
            {
                element.addAttribute(mark)
            }
        }
    }

    static func dropLaterArticles(after title: String, in root: XMLElement) {
        let wanted = letters(title)
        guard
            let headings = (try? root.nodes(forXPath: "//h1"))?.compactMap({
                $0 as? XMLElement
            }),
            let own = headings.firstIndex(where: {
                letters($0.stringValue ?? "") == wanted
            })
        else { return }
        for later in headings[(own + 1)...]
        where letters(later.stringValue ?? "").count > 15 {
            var top: XMLNode = later
            while let parent = top.parent as? XMLElement,
                parent.attribute(forName: "data-title-path") == nil
            {
                top = parent
                if paragraphLength(parent) >= minimumLength { break }
            }
            top.detach()
        }
    }

    static func isTitleHeading(_ element: XMLElement, title: String?) -> Bool {
        guard let title, tag(element) == "h1" else { return false }
        return letters(element.stringValue ?? "") == letters(title)
    }
}
