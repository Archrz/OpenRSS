import Foundation

enum ArticleExtractor {
    @TaskLocal static var keepIntroHeader = false

    static func extract(from data: Data, title: String? = nil) -> String? {
        guard let plain = run(data, title: title) else { return nil }
        let rich = $keepIntroHeader.withValue(true) { run(data, title: title) }
        let middle = String(plain.dropFirst(plain.count / 2).prefix(200))
        if let rich, rich.count >= plain.count, rich.contains(middle) {
            return rich
        }
        return plain
    }

    private static func run(_ data: Data, title: String?) -> String? {
        let text = decode(data)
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
