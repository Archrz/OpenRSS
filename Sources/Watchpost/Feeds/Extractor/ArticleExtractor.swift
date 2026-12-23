import Foundation

enum ArticleExtractor {
    @TaskLocal static var keepIntroHeader = false
    @TaskLocal static var showStreamedSegments = false

    static func extract(from data: Data, title: String? = nil) -> String? {
        extractOnce(from: data, title: title)
            ?? $showStreamedSegments.withValue(true) {
                extractOnce(from: data, title: title)
            }
    }

    private static func extractOnce(from data: Data, title: String?) -> String?
    {
        guard let plain = run(data, title: title) else { return nil }
        guard data.range(of: Data("<header".utf8)) != nil else { return plain }
        let rich = $keepIntroHeader.withValue(true) { run(data, title: title) }
        let middle = String(plain.dropFirst(plain.count / 2).prefix(200))
        if let rich, rich.count >= plain.count, rich.contains(middle) {
            return rich
        }
        return plain
    }

    private static func run(_ data: Data, title: String?) -> String? {
        let text = decode(data)
        guard !isTooDeep(text),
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
        guard let container = bestContainer(in: scoresInsideArticle(scores)),
            !showStreamedSegments || isInsideStreamedSegment(container)
        else { return nil }
        var state = SerializeState()
        return ArticleTidy.clean(
            serializeChildren(
                leadImage(before: container, page: text)
                    + introHeader(before: container)
                    + (container.children ?? []),
                parent: tag(container), state: &state))
    }

    private static let leadLabels = [
        "wp-post-image", "post-thumbnail", "featured", "headline", "hero",
        "lead-image", "article-image", "story-image",
    ]

    private static func imageKey(_ url: String) -> String {
        let name = url.split(separator: "?").first.map(String.init) ?? url
        return (name.split(separator: "/").last.map(String.init) ?? name)
            .lowercased()
            .replacing(#/-\d+x\d+/#, with: "")
            .replacing(#/\.\w+$/#, with: "")
    }

    private static let declaredImage = try! NSRegularExpression(
        pattern:
            #"<meta\b[^>]*?(?:(?:property|name)\s*=\s*["'](?:og|twitter):image["'][^>]*?content\s*=\s*["']([^"']+)|content\s*=\s*["']([^"']+)["'][^>]*?(?:property|name)\s*=\s*["'](?:og|twitter):image["'])"#,
        options: [.caseInsensitive])

    private static func leadImage(before container: XMLElement, page: String)
        -> [XMLNode]
    {
        guard (try? container.nodes(forXPath: ".//img"))?.isEmpty ?? true,
            let candidates = try? container.nodes(forXPath: "preceding::img")
        else { return [] }
        let keys = Set(
            declaredImage.matches(
                in: page, range: NSRange(page.startIndex..., in: page)
            ).compactMap { match in
                [1, 2].lazy.map { match.range(at: $0) }
                    .first { $0.location != NSNotFound }
                    .flatMap { Range($0, in: page) }
                    .map { imageKey(String(page[$0]).plainText) }
            })
        for node in candidates.reversed() {
            guard let image = node as? XMLElement,
                !(image.attribute(forName: "alt")?.stringValue ?? "").isEmpty,
                let source = imageSource(image), keys.contains(imageKey(source))
            else { continue }
            let label = ["class", "id"].compactMap {
                image.attribute(forName: $0)?.stringValue
            }.joined(separator: " ").lowercased()
            if leadLabels.contains(where: label.contains) { return [image] }
        }
        return []
    }

    private static func isInsideStreamedSegment(_ element: XMLElement) -> Bool {
        sequence(first: element as XMLNode, next: \.parent).contains {
            ($0 as? XMLElement).map(isStreamedSegment) ?? false
        }
    }

    private static func introHeader(before container: XMLElement) -> [XMLNode] {
        guard keepIntroHeader else { return [] }
        return ((container.parent as? XMLElement)?.children ?? [])
            .prefix { $0 !== container }
            .filter {
                ($0 as? XMLElement).map {
                    tag($0) == "header" && isIntroHeader($0)
                } ?? false
            }
    }

    private static let nesting: Set<String> = [
        "div", "span", "section", "article", "main", "aside", "blockquote",
        "ul",
        "ol", "table", "font", "center", "a", "b", "i", "em", "strong", "form",
        "figure", "nav", "header", "footer", "details",
    ]

    static func isTooDeep(_ text: String, limit: Int = 1000) -> Bool {
        let bytes = Array(text.utf8)
        var depth = 0
        var i = 0
        while i + 1 < bytes.count {
            defer { i += 1 }
            guard bytes[i] == UInt8(ascii: "<") else { continue }
            let closing = bytes[i + 1] == UInt8(ascii: "/")
            var j = i + (closing ? 2 : 1)
            let start = j
            while j < bytes.count, (bytes[j] | 0x20) >= 97,
                (bytes[j] | 0x20) <= 122 || bytes[j] >= 48 && bytes[j] <= 57
            {
                j += 1
            }
            guard j > start,
                nesting.contains(
                    String(decoding: bytes[start..<j], as: UTF8.self)
                        .lowercased())
            else { continue }
            depth = max(depth + (closing ? -1 : 1), 0)
            if depth > limit { return true }
        }
        return false
    }

    static func decode(_ data: Data) -> String {
        if let text = String(data: data, encoding: .utf8) { return text }
        let head = String(decoding: data.prefix(2048), as: UTF8.self)
        if let name = head.firstMatch(
            of: #/charset\s*=\s*["']?([\w-]+)/#.ignoresCase())?.output.1
        {
            let encoding = CFStringConvertIANACharSetNameToEncoding(
                String(name) as CFString)
            if encoding != kCFStringEncodingInvalidId,
                let text = String(
                    data: data,
                    encoding: String.Encoding(
                        rawValue: CFStringConvertEncodingToNSStringEncoding(
                            encoding)))
            {
                return text
            }
        }
        return String(data: data, encoding: .windowsCP1252) ?? ""
    }

    private static let codeBlock = try! NSRegularExpression(
        pattern: #"(<pre\b[^>]*>)([\s\S]*?)(</pre>)"#,
        options: [.caseInsensitive])

    private static let numberedCodeTable = try! NSRegularExpression(
        pattern:
            #"(?:<pre\b[^>]*>\s*(?:<code\b[^>]*>)?\s*)?<table\b[^>]*>(?:(?!</table>).)*?<td\b[^>]*>(?:(?!</td>).)*?<pre\b[^>]*>\s*[\d\s]+</pre>(?:(?!</td>).)*?</td>\s*<td\b[^>]*>(?:(?!</td>).)*?<pre\b[^>]*>(.*?)</pre>(?:(?!</td>).)*?</td>(?:(?!</table>).)*?</table>(?:\s*(?:</code>)?\s*</pre>)?"#,
        options: [.caseInsensitive, .dotMatchesLineSeparators])

    static func dropCodeLineNumbers(_ html: String) -> String {
        guard html.localizedCaseInsensitiveContains("<table") else { return html }
        return numberedCodeTable.stringByReplacingMatches(
            in: html, range: NSRange(html.startIndex..., in: html),
            withTemplate: "<pre><code>$1</code></pre>")
    }

    static func flattenCodeLines(_ html: String) -> String {
        guard html.contains("<div") || html.contains("<DIV") else {
            return html
        }
        var result = html
        let range = NSRange(html.startIndex..., in: html)
        for match in codeBlock.matches(in: html, range: range).reversed() {
            guard let body = Range(match.range(at: 2), in: result) else {
                continue
            }
            let inner = String(result[body])
            guard inner.range(of: "<div", options: .caseInsensitive) != nil
            else { continue }
            let flat =
                inner
                .replacingOccurrences(
                    of: #"(?is)<button\b.*?</button>"#, with: "",
                    options: .regularExpression
                )
                .replacingOccurrences(
                    of: #"(?i)<div\b[^>]*>"#, with: "",
                    options: .regularExpression
                )
                .replacingOccurrences(
                    of: #"(?i)</div>"#, with: "\u{1}",
                    options: .regularExpression
                )
                .replacingOccurrences(
                    of: "\u{1}+", with: "\n", options: .regularExpression)
            result.replaceSubrange(body, with: flat)
        }
        return result
    }

    private static let tagNames =
        "article|aside|header|footer|main|nav|section|figure|figcaption|picture|template|dialog|audio"
    private static let normalizeSteps: [(NSRegularExpression, String)] = [
        (
            #"(?is)<\?xml[^>]*\?>|<!DOCTYPE[^>]*>|<head\b.*?</head>|<script\b.*?</script>|<style\b.*?</style>|<noscript\b.*?</noscript>|<!--.*?-->"#,
            ""
        ),
        (#"\sxmlns(:\w+)?\s*=\s*("[^"]*"|'[^']*')"#, ""),
        (#"(?i)<span\b[^>]*\bclass="[^"]*\b(?:br|linebreak|line-break)\b[^"]*"[^>]*>\s*</span>"#, "<br><br>"),
        ("(?i)<(" + tagNames + ")\\b", "<div data-tag=\"$1\""),
        ("(?i)</(" + tagNames + ")\\s*>", "</div>"),
    ].map { (try! NSRegularExpression(pattern: $0.0), $0.1) }

    private static func normalize(_ html: String) -> String {
        normalizeSteps.reduce(flattenCodeLines(dropCodeLineNumbers(html))) { text, step in
            step.0.stringByReplacingMatches(
                in: text, range: NSRange(text.startIndex..., in: text), withTemplate: step.1)
        }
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
