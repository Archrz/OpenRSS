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

    private static func extractOnce(from data: Data, title: String?) -> String? {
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
            (introHeader(before: container) + (container.children ?? []))
                .map { serialize($0, state: &state) }
                .joined())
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
            .filter { ($0 as? XMLElement).map { tag($0) == "header" && isIntroHeader($0) } ?? false }
    }

    private static let nesting: Set<String> = [
        "div", "span", "section", "article", "main", "aside", "blockquote", "ul",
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
            while j < bytes.count, (bytes[j] | 0x20) >= 97, (bytes[j] | 0x20) <= 122 || bytes[j] >= 48 && bytes[j] <= 57 {
                j += 1
            }
            guard j > start,
                nesting.contains(
                    String(decoding: bytes[start..<j], as: UTF8.self).lowercased())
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

    private static func normalize(_ html: String) -> String {
        let tags =
            "article|aside|header|footer|main|nav|section|figure|figcaption|picture|template|dialog|audio"
        return
            html
            .replacingOccurrences(
                of:
                    #"(?is)<\?xml[^>]*\?>|<!DOCTYPE[^>]*>|<head\b.*?</head>|<script\b.*?</script>|<style\b.*?</style>|<noscript\b.*?</noscript>|<!--.*?-->"#,
                with: "", options: .regularExpression
            )
            .replacingOccurrences(
                of: #"\sxmlns(:\w+)?\s*=\s*("[^"]*"|'[^']*')"#, with: "",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: "<(" + tags + ")\\b", with: "<div data-tag=\"$1\"",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: "</(" + tags + ")\\s*>", with: "</div>",
                options: [.regularExpression, .caseInsensitive])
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
