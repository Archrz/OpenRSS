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
        let tags =
            "article|aside|header|footer|main|nav|section|figure|figcaption|picture|template|dialog|audio"
        return
            html
            .replacingOccurrences(
                of:
                    #"(?is)<head\b.*?</head>|<script\b.*?</script>|<style\b.*?</style>|<noscript\b.*?</noscript>|<!--.*?-->"#,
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
