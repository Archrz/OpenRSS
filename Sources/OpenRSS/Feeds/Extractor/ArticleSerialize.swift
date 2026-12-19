import Foundation

extension ArticleExtractor {
    struct SerializeState {
        var seen = Set<String>()
        var cutOff = false
    }

    static func serialize(_ node: XMLNode, state: inout SerializeState)
        -> String
    {
        if state.cutOff { return "" }
        if node.kind == .text { return (node.stringValue ?? "").htmlEscaped }
        guard let element = node as? XMLElement else { return "" }
        let tag = tag(element)

        let text = element.trimmedText
        if blockTags.contains(tag), text.count <= 300, !state.seen.isEmpty,
            text.firstMatch(of: paywallPhrases) != nil
        {
            state.cutOff = true
            return ""
        }
        if tag == "p", text.count > 80, !state.seen.insert(text).inserted {
            return ""
        }

        let inner = (element.children ?? []).reduce(into: "") {
            $0 += serialize($1, state: &state)
        }
        guard allowedTags.contains(tag) else { return inner }

        var attributes = ""
        if tag == "a",
            let href = safeURL(element.attribute(forName: "href")?.stringValue)
        {
            attributes = " href=\"\(href.htmlEscaped)\""
        }
        if tag == "audio" {
            guard
                let source = safeURL(
                    element.attribute(forName: "src")?.stringValue)
            else { return "" }
            return
                "<audio controls preload=\"none\" src=\"\(source.htmlEscaped)\"></audio>"
        }
        if tag == "img" {
            guard let source = imageSource(element) else { return "" }
            attributes =
                " src=\"\(source.htmlEscaped)\" alt=\"\((element.attribute(forName: "alt")?.stringValue ?? "").htmlEscaped)\""
        }
        return voidTags.contains(tag)
            ? "<\(tag)\(attributes)>" : "<\(tag)\(attributes)>\(inner)</\(tag)>"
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
        guard let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
            !value.isEmpty
        else { return nil }
        let lowered = value.lowercased()
        return ["javascript:", "data:", "vbscript:"].contains {
            lowered.hasPrefix($0)
        }
            ? nil : value
    }
}
